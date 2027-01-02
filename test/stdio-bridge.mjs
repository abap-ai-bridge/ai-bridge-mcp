// Connects a local MCP client (stdio) with the ABAP system, for test systems without a trusted certificate.
// Usage: node stdio-bridge.mjs [A|B|C|T]  user and address come from .env in this folder, see .env.example
// With a trusted certificate a client can call the address directly and does not need this file.
// Never prints the password. AIB_INSECURE_TLS=1 accepts any certificate, only for the calls of this process.
import { readFileSync } from "node:fs";
import { request } from "node:https";
import { createInterface } from "node:readline";
import { parseEnv } from "node:util";

const text = readFileSync(new URL(".env", import.meta.url), "utf8");
const placeholder = text.match(/^AIB_URL=.*?(##|<[^>\r\n]*>)/m)?.[1];
if (placeholder) {
  console.error(`Replace ${placeholder} in AIB_URL in .env`);
  process.exit(1);
}
const env = parseEnv(text);
const user = (process.argv[2] ?? "A").toUpperCase();
const { AIB_URL: url, [`AIB_USER_${user}`]: name, [`AIB_PASS_${user}`]: password } = env;
if (!url?.startsWith("https://") || !name || !password) {
  console.error(`.env needs AIB_URL with https, AIB_USER_${user} and AIB_PASS_${user}`);
  process.exit(1);
}
const authorization = "Basic " + Buffer.from(`${name}:${password}`).toString("base64");
let negotiated; // version from initialize, newer clients send it in every message

function headersFor(message) {
  const version = message.params?._meta?.["io.modelcontextprotocol/protocolVersion"] ?? negotiated;
  const headers = { authorization, "content-type": "application/json", accept: "application/json, text/event-stream" };
  if (version && message.method !== "initialize") headers["mcp-protocol-version"] = version;
  if (message.method) headers["mcp-method"] = message.method;
  if (["tools/call", "resources/read", "prompts/get", "tasks/get", "tasks/update", "tasks/cancel"].includes(message.method)) {
    const name = String(message.params?.name ?? message.params?.uri ?? message.params?.taskId ?? "");
    headers["mcp-name"] = /^[\x21-\x7e]+$/.test(name) ? name : `=?base64?${Buffer.from(name).toString("base64")}?=`;
  }
  return headers;
}

function post(message) {
  const body = Buffer.from(JSON.stringify(message));
  const options = {
    method: "POST",
    headers: { ...headersFor(message), "content-length": body.length },
    rejectUnauthorized: env.AIB_INSECURE_TLS !== "1",
    timeout: 60_000,
  };
  return new Promise((resolve, reject) => {
    const call = request(url, options, (response) => {
      const chunks = [];
      response.on("data", (chunk) => chunks.push(chunk));
      response.on("error", reject);
      response.on("end", () => resolve({ status: response.statusCode, text: Buffer.concat(chunks).toString("utf8") }));
    });
    call.on("timeout", () => call.destroy(new Error("no answer within 60 seconds")));
    call.on("error", (error) => {
      const untrusted = call.socket?.authorizationError;
      reject(untrusted ? new Error(`${error.message}. For a test system set AIB_INSECURE_TLS=1 in test/.env`) : error);
    });
    call.end(body);
  });
}

async function forward(line) {
  let message;
  try {
    message = JSON.parse(line);
  } catch {
    return console.error("Ignored a line that is not JSON");
  }
  let answer;
  try {
    const { status, text } = await post(message);
    try {
      answer = text && JSON.parse(text);
    } catch {
      // SAP answers with HTML if the sign-in or the service fails
    }
    if (!answer?.jsonrpc) answer = undefined;
    if (!answer && message.id !== undefined) throw new Error(`HTTP ${status} without an MCP answer`);
  } catch (error) {
    const reason = error.message || error.code; // a refused connection has no message
    console.error(`${message.method ?? "message"}: ${reason}`);
    if (message.id === undefined) return;
    answer = { jsonrpc: "2.0", id: message.id, error: { code: -32603, message: `Bridge: ${reason}` } };
  }
  if (message.id === undefined) return; // notifications have no answer
  if (message.method === "initialize") negotiated = answer.result?.protocolVersion;
  process.stdout.write(JSON.stringify(answer) + "\n");
}

// One after the other: the version from initialize must be known before the next message
let queue = Promise.resolve();
createInterface({ input: process.stdin }).on("line", (line) => {
  if (line.trim()) queue = queue.then(() => forward(line));
});
