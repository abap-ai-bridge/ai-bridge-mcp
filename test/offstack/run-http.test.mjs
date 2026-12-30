// Tests run-http.mjs and the expectations in the .http files against a local server. Needs no SAP system.
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { copyFileSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { createServer } from "node:http";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { after, before, beforeEach, test } from "node:test";
import { fileURLToPath } from "node:url";

const source = join(dirname(fileURLToPath(import.meta.url)), "..");
const orders = [["101", "1000", "2026-11-15", "99.00"], ["102", "1000", "2026-12-05", "10.00"], ["201", "2000", "2026-12-10", "120000.00"]];
let server, folder, calls, leak;

function answer(user, headers, { id, method, params }) {
  const ok = (result) => [200, { jsonrpc: "2.0", id, result }];
  const failed = (text) => ok({ isError: true, content: [{ type: "text", text }] });
  if (headers.origin) return [403, {}];
  if (method === "initialize") return ok({ protocolVersion: params.protocolVersion });
  if (method === "server/discover") return ok({ supportedVersions: ["2026-07-28", "2025-11-25"] });
  if (method === "tools/list") return ok({ tools: user === "UB" ? [] : [{ name: "demo_order_search" }] });
  if (headers["mcp-name"] !== params.name) return [400, { jsonrpc: "2.0", id, error: { code: -32020, message: "Header mismatch" } }];
  if (user === "UB") return [200, { jsonrpc: "2.0", id, error: { code: -32602, message: `Unknown tool: ${params.name}` } }];
  const { soldToParty, salesOrder, orderDateFrom = "", orderDate } = params.arguments;
  if (!soldToParty || orderDate) return failed("wrong input");
  const rows = orders.filter(([number, organization, date]) => soldToParty === "17" && (leak || user !== "UC" || organization === "2000")
    && date >= orderDateFrom && (!salesOrder || salesOrder.includes(number)));
  return ok({ isError: false, structuredContent: { rows: rows.map(([number, , , netAmount]) => ({ salesOrder: number, netAmount })) } });
}

before(async () => {
  folder = mkdtempSync(join(tmpdir(), "run-http-"));
  for (const file of ["mcp.http", "authorizations.http"]) copyFileSync(join(source, file), join(folder, file));
  server = createServer(async (request, response) => {
    let body = "";
    for await (const chunk of request) body += chunk;
    const [user, password] = Buffer.from(request.headers.authorization.slice(6), "base64").toString().split(/:(.*)/s);
    calls.push(JSON.parse(body));
    const [status, json] = password === "se cret#1" ? answer(user, request.headers, JSON.parse(body)) : [401, {}];
    response.writeHead(status).end(JSON.stringify(json));
  });
  await new Promise((resolve) => server.listen(0, "localhost", resolve));
});
after(() => {
  server.close();
  rmSync(folder, { recursive: true });
});
beforeEach(() => {
  calls = [];
  leak = false;
  settings('"se cret#1"');
});

function settings(password) {
  writeFileSync(join(folder, ".env"), [`AIB_URL=http://localhost:${server.address().port}/demo`,
    ...["A", "B", "C"].flatMap((user) => [`AIB_USER_${user}=U${user}`, `AIB_PASS_${user}=${password}`])].join("\n"));
}

function run(...args) {
  return new Promise((resolve) => {
    const child = spawn(process.execPath, [join(source, "run-http.mjs"), ...args], { cwd: folder });
    let output = "";
    child.stdout.on("data", (chunk) => (output += chunk));
    child.stderr.on("data", (chunk) => (output += chunk));
    child.on("close", (status) => {
      assert.ok(!output.includes("se cret") && !output.includes("Basic "), "credentials in the output");
      resolve({ status, output });
    });
  });
}

function own(text) {
  writeFileSync(join(folder, "own.http"), text.replaceAll("SEND", `POST {{$dotenv AIB_URL}}
Authorization: Basic {{$dotenv AIB_USER_A}} {{$dotenv AIB_PASS_A}}

{"id":1,"method":"tools/list"}
`));
}

test("all expectations of the .http files are met", async () => {
  const { status, output } = await run("mcp.http", "authorizations.http");
  assert.match(output, /\n15 passed, 0 failed, 0 skipped/);
  assert.equal(status, 0);
});

test("finds an order that the user must not see", async () => {
  leak = true;
  const { status, output } = await run("authorizations.http");
  assert.match(output, /FAILED {2}4\. User C/);
  assert.equal(status, 1);
});

test("sends a wrong password only once per user", async () => {
  settings("wrong");
  const { status } = await run("authorizations.http");
  assert.equal(calls.length, 2); // users B and C
  assert.equal(status, 1);
});

test("changes data only with --write and only after the needed request", async () => {
  own(`### 1. Fails\n# test write\n# expect result.none = true\nSEND\n### 2. Needs 1\n# test write\n# test needs 1\n# expect status = 200\nSEND
### 3. By hand\n# test manual creates something\nSEND\n### 4. Reads\n# expect status = 200\nSEND`);
  assert.match((await run("own.http")).output, /\n1 passed, 0 failed, 3 skipped/);
  assert.equal(calls.length, 1);
  assert.match((await run("--write", "own.http")).output, /\n1 passed, 1 failed, 2 skipped/);
  assert.equal(calls.length, 3);
});

test("a request without expectation fails and is not sent", async () => {
  own("### 1. Nothing expected\nSEND");
  assert.equal((await run("own.http")).status, 1);
  assert.equal(calls.length, 0);
});
