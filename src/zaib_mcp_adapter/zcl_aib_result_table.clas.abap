"! Page that shows the result of a tool as a table in the chat (MCP Apps). It loads nothing and only talks to the
"! program it runs in. Generated from apps/table.html with apps/to-abap.mjs, so change it there.
CLASS zcl_aib_result_table DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    METHODS get_html
      RETURNING VALUE(result) TYPE string.
  PRIVATE SECTION.
    DATA html TYPE string.
    METHODS part
      IMPORTING text TYPE string.
    "! Ends the line
    METHODS line
      IMPORTING text TYPE string.
    METHODS fill.
ENDCLASS.
CLASS zcl_aib_result_table IMPLEMENTATION.
  METHOD get_html.
    IF html IS INITIAL.
      fill( ).
    ENDIF.
    result = html.
  ENDMETHOD.

  METHOD part.
    html = html && text.
  ENDMETHOD.

  METHOD line.
    html = html && text && cl_abap_char_utilities=>newline.
  ENDMETHOD.

  METHOD fill.
    line( `<!DOCTYPE html>` ).
    line( `<html lang="en">` ).
    line( `<head>` ).
    line( `<meta charset="utf-8">` ).
    line( `<title>Result</title>` ).
    line( `<style>` ).
    line( `:root { color-scheme: light dark;` ).
    line( `--bg: var(--color-background-primary, light-dark(#fff, #1d2228));` ).
    line( `--head: var(--color-background-secondary, light-dark(#f4f6f8, #28303a));` ).
    line( `--text: var(--color-text-primary, light-dark(#1c2228, #eef1f4));` ).
    line( `--soft: var(--color-text-secondary, light-dark(#5a6570, #a9b4be));` ).
    line( `--line: var(--color-border-primary, light-dark(#d9dfe5, #3a444f)); }` ).
    line( `* { box-sizing: border-box; }` ).
    line( `body { margin: 0; padding: 12px; background: var(--bg); color: var(--text);` ).
    line( `font: 14px/1.4 var(--font-sans, system-ui, sans-serif); }` ).
    line( `.bar { display: flex; gap: 12px; align-items: center; flex-wrap: wrap; margin-bottom: 8px; }` ).
    part( `input { font: inherit; color: inherit; background: var(--bg); border: 1px solid var(--line); border-` ).
    line( `radius: 6px;` ).
    line( `padding: 6px 10px; flex: 1 1 180px; max-width: 320px; }` ).
    line( `.soft { color: var(--soft); }` ).
    line( `.box { overflow: auto; max-height: 420px; border: 1px solid var(--line); border-radius: 6px; }` ).
    line( `table { border-collapse: collapse; width: 100%; }` ).
    part( `th, td { padding: 6px 10px; text-align: left; border-bottom: 1px solid var(--line); vertical-align: ` ).
    line( `top; }` ).
    line( `td { white-space: pre-wrap; overflow-wrap: break-word; max-width: 360px; }` ).
    line( `thead th { position: sticky; top: 0; background: var(--head); padding: 0; white-space: nowrap; }` ).
    part( `thead button { all: unset; display: block; width: 100%; box-sizing: border-box; padding: 6px 10px; c` ).
    line( `ursor: pointer; font-weight: 600; }` ).
    part( `button:focus-visible, input:focus-visible { outline: 2px solid var(--color-ring-primary, #0064d9); o` ).
    line( `utline-offset: -2px; }` ).
    line( `.num { text-align: right; font-variant-numeric: tabular-nums; }` ).
    line( `thead .num button { text-align: right; }` ).
    line( `tr:last-child td { border-bottom: 0; }` ).
    line( `[hidden] { display: none; }` ).
    line( `</style>` ).
    line( `</head>` ).
    line( `<body>` ).
    part( `<div class="bar" id="bar" hidden><input id="search" type="search"><span class="soft" id="count" role` ).
    line( `="status"></span></div>` ).
    line( `<div class="soft" id="note" role="status"></div>` ).
    line( `<div class="box" id="box" tabindex="0" hidden></div>` ).
    line( `<script>` ).
    line( `"use strict";` ).
    line( `const el = (id) => document.getElementById(id);` ).
    line( `const words = {` ).
    part( `en: { search: "Search", wait: "Loading the result", none: "No hits", of: "of", rows: "rows", yes: "y` ).
    line( `es", no: "no",` ).
    line( `more: "There are more hits. Ask with narrower filters to see them.", cancelled: "Cancelled" },` ).
    part( `de: { search: "Suchen", wait: "Ergebnis wird geladen", none: "Keine Treffer", of: "von", rows: "Zeil` ).
    line( `en", yes: "ja", no: "nein",` ).
    line( `more: "Es gibt weitere Treffer. Frage mit engeren Filtern danach.", cancelled: "Abgebrochen" },` ).
    line( `};` ).
    line( `let t = words.en;` ).
    line( `let locale = "en";` ).
    line( `let labels = {};` ).
    line( `let rows = [];` ).
    line( `let columns = [];` ).
    line( `let sorted = { key: "", down: false };` ).
    line( `let message = () => t.wait;` ).
    line( `let result;` ).
    line( `// Messages to and from the chat program: JSON-RPC over postMessage, version 2026-01-26 of MCP Apps` ).
    line( `const send = (data) => window.parent.postMessage({ jsonrpc: "2.0", ...data }, "*");` ).
    line( `window.addEventListener("message", (event) => {` ).
    line( `const data = event.data;` ).
    line( `if (event.source !== window.parent || !data || data.jsonrpc !== "2.0") return;` ).
    line( `if (data.id === 1 && data.result) {` ).
    line( `applyContext(data.result.hostContext || {});` ).
    line( `send({ method: "ui/notifications/initialized" });` ).
    line( `new ResizeObserver(reportSize).observe(document.body);` ).
    line( `return;` ).
    line( `}` ).
    line( `const params = data.params || {};` ).
    line( `if (data.method === "ui/notifications/tool-result") { result = params; showResult(); }` ).
    line( `else if (data.method === "ui/notifications/tool-cancelled") { message = () => t.cancelled; draw(); }` ).
    line( `else if (data.method === "ui/notifications/host-context-changed") applyContext(params);` ).
    part( `else if (data.method === "ping" || data.method === "ui/resource-teardown") send({ id: data.id, resul` ).
    line( `t: {} });` ).
    part( `else if (data.method && data.id !== undefined) send({ id: data.id, error: { code: -32601, message: "` ).
    line( `Method not found" } });` ).
    line( `});` ).
    line( `function reportSize() {` ).
    line( `send({ method: "ui/notifications/size-changed",` ).
    part( `params: { width: document.documentElement.scrollWidth, height: Math.ceil(document.body.getBoundingCl` ).
    line( `ientRect().height) } });` ).
    line( `}` ).
    line( `function applyContext(context) {` ).
    part( `if (context.theme === "dark" || context.theme === "light") document.documentElement.style.colorSchem` ).
    line( `e = context.theme;` ).
    line( `for (const [name, value] of Object.entries(context.styles?.variables || {})) {` ).
    part( `if (/^--[a-z0-9-]+$/.test(name) && typeof value === "string") document.documentElement.style.setProp` ).
    line( `erty(name, value);` ).
    line( `}` ).
    line( `if (typeof context.locale === "string") {` ).
    line( `try { locale = Intl.getCanonicalLocales(context.locale)[0]; } catch { locale = "en"; }` ).
    line( `t = locale.startsWith("de") ? words.de : words.en;` ).
    line( `document.documentElement.lang = t === words.de ? "de" : "en";` ).
    line( `}` ).
    line( `const schema = context.toolInfo?.tool?.outputSchema;` ).
    line( `if (schema) labels = schema.properties?.rows?.items?.properties || schema.properties || {};` ).
    line( `draw();` ).
    line( `}` ).
    line( `const isObject = (value) => value !== null && typeof value === "object" && !Array.isArray(value);` ).
    line( `function showResult() {` ).
    line( `let data = result.structuredContent;` ).
    part( `const text = (result.content || []).filter((part) => part.type === "text").map((part) => part.text).` ).
    line( `join("\n");` ).
    part( `if (!isObject(data) && !result.isError) { try { data = JSON.parse(text); } catch { data = undefined;` ).
    line( ` } }` ).
    line( `rows = [];` ).
    line( `columns = [];` ).
    line( `el("search").value = "";` ).
    line( `if (result.isError || !isObject(data)) { message = () => text; return draw(); }` ).
    line( `// The list of a tool on a view is "rows". Tools with their own code may call it differently` ).
    part( `const list = Array.isArray(data.rows) ? data.rows : Object.values(data).find((value) => Array.isArra` ).
    line( `y(value) && value.some(isObject));` ).
    line( `rows = (list || [data]).filter(isObject);` ).
    line( `columns = [...new Set(rows.flatMap(Object.keys))];` ).
    line( `message = () => rows.length === 0 ? t.none : data.truncated === true ? t.more : "";` ).
    line( `draw();` ).
    line( `}` ).
    line( `function shown(value) {` ).
    line( `if (value === null || value === undefined) return "";` ).
    line( `if (typeof value === "boolean") return value ? t.yes : t.no;` ).
    line( `if (typeof value === "number") return value.toLocaleString(locale, { maximumFractionDigits: 20 });` ).
    line( `return typeof value === "object" ? JSON.stringify(value) : String(value);` ).
    line( `}` ).
    line( `function compare(a, b) {` ).
    line( `if (typeof a === "number" && typeof b === "number") return a - b;` ).
    line( `return shown(a).localeCompare(shown(b), locale, { numeric: true });` ).
    line( `}` ).
    line( `function label(key) {` ).
    line( `const { title } = labels[key] || {};` ).
    line( `if (typeof title === "string" && title) return title;` ).
    line( `const words = key.replace(/_/g, " ").replace(/([a-z\d])([A-Z])/g, "$1 $2").trim();` ).
    line( `return words ? words[0].toLocaleUpperCase(locale) + words.slice(1) : key;` ).
    line( `}` ).
    line( `function draw() {` ).
    line( `el("search").placeholder = t.search;` ).
    line( `el("search").setAttribute("aria-label", t.search);` ).
    line( `const note = message();` ).
    line( `el("note").textContent = note;` ).
    line( `el("note").hidden = !note;` ).
    line( `el("bar").hidden = rows.length < 2;` ).
    line( `el("box").hidden = rows.length === 0;` ).
    line( `el("box").replaceChildren();` ).
    line( `if (rows.length === 0) return;` ).
    line( `const search = el("search").value.trim().toLocaleLowerCase(locale);` ).
    part( `const visible = rows.filter((row) => !search || columns.some((key) => shown(row[key]).toLocaleLowerC` ).
    line( `ase(locale).includes(search)));` ).
    part( `if (sorted.key) visible.sort((a, b) => compare(a[sorted.key], b[sorted.key]) * (sorted.down ? -1 : 1` ).
    line( `));` ).
    line( `el("count").textContent = visible.length === rows.length ? ``${rows.length} ${t.rows}``` ).
    line( `: ``${visible.length} ${t.of} ${rows.length} ${t.rows}``;` ).
    part( `const numeric = new Set(columns.filter((key) => rows.every((row) => row[key] == null || typeof row[k` ).
    line( `ey] === "number")));` ).
    line( `const table = document.createElement("table");` ).
    line( `const head = table.createTHead().insertRow();` ).
    line( `for (const key of columns) {` ).
    line( `const cell = document.createElement("th");` ).
    line( `cell.scope = "col";` ).
    line( `cell.className = numeric.has(key) ? "num" : "";` ).
    line( `const active = sorted.key === key;` ).
    line( `cell.setAttribute("aria-sort", active ? (sorted.down ? "descending" : "ascending") : "none");` ).
    line( `const button = document.createElement("button");` ).
    line( `button.textContent = label(key) + (active ? (sorted.down ? " \u25BC" : " \u25B2") : "");` ).
    part( `if (typeof labels[key]?.description === "string") button.title = labels[key].description; // written` ).
    line( ` for the model` ).
    line( `button.addEventListener("click", () => {` ).
    line( `sorted = { key, down: active && !sorted.down };` ).
    line( `draw();` ).
    line( `el("box").querySelectorAll("thead button")[columns.indexOf(key)].focus();` ).
    line( `});` ).
    line( `cell.append(button);` ).
    line( `head.append(cell);` ).
    line( `}` ).
    line( `const body = table.createTBody();` ).
    line( `for (const row of visible) {` ).
    line( `const line = body.insertRow();` ).
    line( `for (const key of columns) {` ).
    line( `const cell = line.insertCell();` ).
    line( `cell.className = numeric.has(key) ? "num" : "";` ).
    line( `cell.textContent = shown(row[key]); // never as HTML: the data may contain anything` ).
    line( `}` ).
    line( `}` ).
    line( `el("box").append(table);` ).
    line( `}` ).
    line( `el("search").addEventListener("input", draw);` ).
    line( `draw();` ).
    line( `send({ id: 1, method: "ui/initialize", params: { protocolVersion: "2026-01-26",` ).
    part( `appInfo: { name: "abap-ai-bridge-table", version: "1.0.0" }, appCapabilities: { availableDisplayMode` ).
    line( `s: ["inline"] } } });` ).
    line( `</script>` ).
    line( `</body>` ).
    line( `</html>` ).
  ENDMETHOD.
ENDCLASS.
