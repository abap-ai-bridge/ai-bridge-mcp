// Sends the requests of .http files to a running system and compares the answers with the expectations in the files.
// Usage: node run-http.mjs [--write] <file.http> ...   reads .env next to each file, see .env.example. No packages needed.
// Lines in the .http file, REST Client ignores them:
//   # expect <path> = <JSON>          path into status, result and error. With [] it collects a field of all entries, in any order
//   # expect <path> within <JSON>     at least one entry, and none that is not in the list
//   # expect <path> contains <text>
//   # test write                      changes data, runs only with --write
//   # test needs <number>             runs only if this request of the same file has passed
//   # test manual <reason>            never runs here
// Never prints user or password. Stops using a user after the first HTTP 401, so that SAP does not lock it.
import { readFileSync } from "node:fs";
import { request as httpRequest } from "node:http";
import { request as httpsRequest } from "node:https";
import { dirname, join } from "node:path";
import { parseEnv } from "node:util";

const args = process.argv.slice(2);
const write = args.includes("--write");
const files = args.filter((arg) => arg !== "--write");
if (!files.length || files.some((file) => file.startsWith("-"))) {
  console.error("Usage: node run-http.mjs [--write] <file.http> ...");
  process.exit(2);
}

function readRequests(text) {
  const variables = Object.fromEntries([...text.matchAll(/^@(\w+)\s*=\s*(.*?)\s*$/gm)].map((match) => [match[1], match[2]]));
  return text.split(/^### /m).slice(1).map((block) => {
    const lines = block.split(/\r?\n/);
    const title = lines.shift().trim();
    const item = { number: title.match(/^\d+/)?.[0], title, expect: [], needs: [], headers: {} };
    while (lines.length && /^(#.*|\s*)$/.test(lines[0])) {
      const [, kind, rest] = lines.shift().match(/^# (expect|test) (.*?)\s*$/) ?? [];
      if (kind === "expect") item.expect.push(rest);
      if (kind !== "test") continue;
      const [word, ...more] = rest.split(" ");
      if (word === "write") item.write = true;
      else if (word === "manual") item.manual = more.join(" ") || "only by hand";
      else if (word === "needs") item.needs.push(more[0]);
      else throw new Error(`${title}: unknown line "# test ${rest}"`);
    }
    [, item.method, item.url] = lines.shift().match(/^(\S+) (.*)$/);
    while (lines.length && lines[0].trim()) {
      const line = lines.shift();
      item.headers[line.slice(0, line.indexOf(":")).toLowerCase()] = line.slice(line.indexOf(":") + 1).trim();
    }
    item.body = lines.join("\n").trim();
    const fill = (value) => value.replace(/\{\{(\w+)\}\}/g, (all, name) => variables[name] ?? all);
    item.url = fill(item.url);
    for (const name in item.headers) item.headers[name] = fill(item.headers[name]);
    return item;
  });
}

function send(url, { method, headers, body }, insecure) {
  const options = { method, headers: { ...headers, "content-length": Buffer.byteLength(body) }, agent: false,
    rejectUnauthorized: !insecure, timeout: 60_000 };
  return new Promise((resolve, reject) => {
    const call = (url.startsWith("https:") ? httpsRequest : httpRequest)(url, options, (response) => {
      const chunks = [];
      response.on("data", (chunk) => chunks.push(chunk));
      response.on("error", reject);
      response.on("end", () => {
        const text = Buffer.concat(chunks).toString("utf8");
        let json = {};
        try {
          json = JSON.parse(text);
        } catch {
          json.noJson = text.slice(0, 200); // SAP answers with HTML if the sign-in or the service fails
        }
        resolve({ ...json, status: response.statusCode });
      });
    });
    call.on("timeout", () => call.destroy(new Error("no answer within 60 seconds")));
    call.on("error", (error) => {
      const untrusted = call.socket?.authorizationError;
      reject(untrusted ? new Error(`${error.message}. For a test system set AIB_INSECURE_TLS=1 in .env`) : error);
    });
    call.end(body);
  });
}

function read(value, path) {
  return path.split(".").reduce((current, part) => {
    const name = part.replace("[]", "");
    const step = (item) => item?.[name];
    const next = current?.many ? { many: current.many.map(step) } : step(current);
    if (!part.endsWith("[]")) return next;
    const list = current?.many ? next.many.flat() : next;
    return Array.isArray(list) ? { many: list } : undefined;
  }, value);
}

function matches(answer, expectation) {
  const [, path, operator, wanted] = expectation.match(/^(\S+) (=|within|contains) (.*)$/) ?? [];
  if (!path) throw new Error(`cannot read "# expect ${expectation}"`);
  const found = read(answer, path);
  const values = found?.many;
  if (operator === "contains") return (values ?? [found]).some((value) => typeof value === "string" && value.includes(wanted));
  const target = JSON.parse(wanted);
  const texts = (list) => list.map((value) => JSON.stringify(value)).sort();
  if (operator === "within") return !!values?.length && texts(values).every((value) => texts(target).includes(value));
  return values ? JSON.stringify(texts(values)) === JSON.stringify(texts(target)) : JSON.stringify(found) === JSON.stringify(target);
}

const count = { passed: 0, failed: 0, skipped: 0 };
function report(kind, title, details = []) {
  count[kind]++;
  console.log(`${{ passed: "ok     ", failed: "FAILED ", skipped: "skipped" }[kind]} ${title}`);
  for (const detail of details) console.log(`          ${detail}`);
}

for (const file of files) {
  console.log(`\n${file}`);
  const requests = readRequests(readFileSync(file, "utf8"));
  let env;
  try {
    env = parseEnv(readFileSync(join(dirname(file), ".env"), "utf8"));
  } catch {
    report("failed", "no .env next to this file, see .env.example");
    continue;
  }
  const passed = new Set();
  const rejected = new Set(); // users with HTTP 401
  for (const item of requests) {
    const missing = item.needs.find((number) => !passed.has(number));
    if (item.manual) { report("skipped", item.title, [item.manual]); continue; }
    if (item.write && !write) { report("skipped", item.title, ["changes data, needs --write"]); continue; }
    if (missing) { report("skipped", item.title, [`request ${missing} has not passed`]); continue; }
    const user = item.headers.authorization?.match(/^Basic \{\{\$dotenv (\w+)\}\} \{\{\$dotenv (\w+)\}\}$/);
    if (!user) { report("failed", item.title, ["Authorization must be Basic with two $dotenv entries"]); continue; }
    if (!env[user[1]] || !env[user[2]]) { report("skipped", item.title, [`${user[1]} or ${user[2]} is empty in .env`]); continue; }
    if (rejected.has(user[1])) { report("skipped", item.title, [`${user[1]} was rejected before`]); continue; }
    const url = item.url.replace(/\{\{\$dotenv (\w+)\}\}/g, (all, name) => env[name] ?? "");
    if (!/^(https:\/\/|http:\/\/localhost[:/])/.test(url) || /[<>]|##/.test(url)) {
      report("failed", item.title, ["AIB_URL in .env must be a complete address with https"]);
      continue;
    }
    const headers = { ...item.headers, authorization: "Basic " + Buffer.from(`${env[user[1]]}:${env[user[2]]}`).toString("base64") };
    try {
      if (!item.expect.length) throw new Error("no # expect line");
      const answer = await send(url, { ...item, headers }, env.AIB_INSECURE_TLS === "1");
      if (answer.status === 401) rejected.add(user[1]);
      const wrong = item.expect.filter((expectation) => !matches(answer, expectation));
      if (!wrong.length) {
        passed.add(item.number);
        report("passed", item.title);
      } else {
        report("failed", item.title, [...wrong.map((text) => `expected ${text}`), `got ${JSON.stringify(answer).slice(0, 600)}`]);
      }
    } catch (error) {
      report("failed", item.title, [error.message || error.code]); // a refused connection has no message
    }
  }
}
console.log(`\n${count.passed} passed, ${count.failed} failed, ${count.skipped} skipped`);
process.exitCode = count.failed || !count.passed ? 1 : 0;
