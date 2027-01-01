// Writes apps/table.html into the class that delivers it, because abapGit transports classes more easily than files.
// Usage: node apps/to-abap.mjs [--check]   --check only compares
import { readFileSync, writeFileSync } from "node:fs";

const target = new URL("../src/zaib_mcp_adapter/zcl_aib_result_table.clas.abap", import.meta.url);
const html = readFileSync(new URL("table.html", import.meta.url), "utf8");
if (/[^\n\x20-\x7e]/.test(html)) throw new Error("table.html must be plain ASCII without tabs");

const lines = html.trimEnd().split("\n").map((line) => line.trimStart()).filter(Boolean);
const parts = lines.flatMap((line) => {
  const chunks = line.match(/.{1,100}/g);
  return chunks.map((chunk, index) => ({ chunk: chunk.replaceAll("`", "``"), last: index === chunks.length - 1 }));
});
const code = parts.map(({ chunk, last }) => `    ${last ? "line" : "part"}( \`${chunk}\` ).`).join("\n");
const source = `"! Page that shows the result of a tool as a table in the chat (MCP Apps). It loads nothing and only talks to the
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
${code}
  ENDMETHOD.
ENDCLASS.
`;
if (process.argv[2] === "--check") {
  const current = readFileSync(target, "utf8").replaceAll("\r\n", "\n");
  console.log(`apps: ${current === source ? 0 : 1} issue(s) found`);
  if (current !== source) {
    console.error("Run node apps/to-abap.mjs");
    process.exit(1);
  }
} else {
  writeFileSync(target, source);
}
