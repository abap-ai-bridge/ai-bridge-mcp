# ABAP AI Bridge: MCP Server

MCP server inside the ABAP stack, without a server in between. The tools, their authorization check and the audit come from [ai-bridge-base](https://github.com/abap-ai-bridge/ai-bridge-base). Protocol version is 2026-07-28, older clients connect through `initialize` (2025-11-25, 2025-06-18).

**Status:** in development towards 0.1, not for production. The code comes from the [pilot](https://github.com/abap-ai-bridge/ai-bridge-pilot), where it ran on ABAP Platform 2023. Since December 2026 this repository runs on ABAP Platform 2023 too, checked with HTTP calls and with Claude Code through `test/stdio-bridge.mjs`. Three users with different roles each saw only the tools and data their roles allow. A direct HTTPS connection of a client is not tested yet. All repositories and what comes next: [overview](https://github.com/abap-ai-bridge/ai-bridge#all-repositories).

| Package | Content |
| --- | --- |
| `ZAIB_MCP_PROTOCOL` | protocol, knows neither HTTP classes nor tools |
| `ZAIB_MCP_ADAPTER` | connects the protocol and the tool base |

**Questions to the person:** before a writing tool runs, the server can ask the person in front of the client, in MCP this is elicitation in form mode. It works with clients that use version 2026-07-28 and announce `elicitation`. The server stays stateless towards the client: the client repeats the call with the answer, and SAP remembers the open question for ten minutes. Which tools ask is a setting of the [tool base](https://github.com/abap-ai-bridge/ai-bridge-base#confirmation-before-a-change). Not tested with a real client yet.

**Long calls:** a tool can run [in the background](https://github.com/abap-ai-bridge/ai-bridge-base#long-calls-in-the-background) for clients that announce the extension `io.modelcontextprotocol/tasks`. They get a number and ask with `tasks/get` until the result is there. `tasks/cancel` stops a call only before it begins. Not tested with a real client yet.

**Approval in SAP:** for tools that demand it, the client gets a link to a page of the SAP system, `.../zaib_mcp/<access point>/approve/<number>`, where the person agrees or declines. Clients that announce `elicitation` in URL mode open it, all others show the link in the chat. The link is made from the header `Host`, so that the person gets the address that the client uses. Not tested with a real client yet.

Both stay in ABAP 7.40 SP08 syntax, so that older releases can use them later. The HTTP entry point depends on the release: for S/4HANA 2023 and ABAP Cloud it is in [ai-bridge-fiori](https://github.com/abap-ai-bridge/ai-bridge-fiori#http-entry-point), one for older releases from 7.50 on is in [ai-bridge-legacy](https://github.com/abap-ai-bridge/ai-bridge-legacy#http-entry-point) and has never run on such a system yet.

HTTP calls with a Google ID token work, see [Sign in with Google](docs/oauth-google.md). For Microsoft Entra ID there is an [untested guide](docs/oauth-entra.md). Open: sign-in with OAuth from an MCP client. Until then use the server only for tests in a development system.

**Skills:** instructions for the model that belong to a [toolset](https://github.com/abap-ai-bridge/ai-bridge-base#skills). Clients with version 2026-07-28 get them through the extension `io.modelcontextprotocol/skills`. Older clients get them as prompts that the person chooses. Not tested with a real client yet.

**Results as a table in the chat:** for tools with this [setting](https://github.com/abap-ai-bridge/ai-bridge-base#results-as-a-table-in-the-chat) the server names a page that shows the result as a table to sort and search, with the extension MCP Apps. Clients without it, such as Claude Code, show the answer of the model as before. The page comes from `apps/table.html`, loads nothing from elsewhere and shows all data as plain text. Tested in a browser with a simulated client, not in a real one yet.

## Installation

Start with the installation repository for your system, for S/4HANA from 2023 on [ai-bridge-s4-install](https://github.com/abap-ai-bridge/ai-bridge-s4-install). It brings this repository, the tool base and the HTTP entry point with it. All of them: [overview](https://github.com/abap-ai-bridge/ai-bridge#all-repositories). This repository alone has no HTTP entry point, so no client can call it.

**Update from a version before this change:** package `ZAIB_MCP_HTTP` is in ai-bridge-fiori now. [Move it](https://github.com/abap-ai-bridge/ai-bridge-fiori#move-from-the-older-repositories) before the next pull, otherwise abapGit offers to delete the HTTP service.

The address is `https://<host>:<port>/sap/bc/http/sap/zaib_mcp/<access point>`, for example `demo` for the order demo of [ai-bridge-demo](https://github.com/abap-ai-bridge/ai-bridge-demo). The demo is a separate repository, and the calls in `test/` need it.

The body of a first call is in `test/first-call.json`. Send it with `Content-Type: application/json` and `MCP-Protocol-Version: 2025-11-25`.

`test/mcp.http` has more calls for the VS Code extension REST Client. It reads address, user and password from `test/.env`, see `test/.env.example`. `test/authorizations.http` checks with two more users that everyone only sees what the roles allow.

## Connect an MCP client

If the certificate of the system is trusted and the client can send an own `Authorization` header, enter the address above directly.

For test systems without a trusted certificate `test/stdio-bridge.mjs` connects a local client. It needs Node.js 24 and no packages, and reads address, user and password from `test/.env`. Example for Claude Code with user C:

```
claude mcp add abap-demo -- node <folder>/ai-bridge-mcp/test/stdio-bridge.mjs C
```

`AIB_INSECURE_TLS=1` in `test/.env` accepts any certificate, so somebody in the network could read the password. Use it only with test users in a test system. It does not affect other connections of the client.

## Create your own tool

[Your first own tool in under one hour](docs/first-tool.md) goes from a CDS view to a call from Claude Code. Several people can work through it in the same system, for example in a training.

[A tool with its own code](docs/tool-with-own-code.md) is for tools that calculate, compare or change something. It shows how a row in `ZAIB_TOOL` leads to the code.

## Conventions

- Tables, authorization objects and packages start with `ZAIB_`, CDS views with `ZI_AIB_`, `ZR_AIB_` or `ZC_AIB_`, classes with `ZCL_AIB_`, interfaces with `ZIF_AIB_`, exceptions with `ZCX_AIB_`.
- Variables, parameters and attributes have no prefixes. Everything is in English. abapGit folder logic is `FULL`.

## Development

Needs Node.js 24, no SAP system:

```
npm ci
npm run lint   # package dependencies, ABAP Cloud, then the shared packages against 7.40 SP08
npm run apps   # is the class with the page for results up to date? After a change: node apps/to-abap.mjs
npm run unit   # ABAP Unit tests, transpiled to JavaScript, with SQLite, and the test of run-http.mjs
```

GitHub Actions runs both on every push. The checks use `main` of ai-bridge-base. `AIB_BASE=<folder>` runs the unit tests against a local copy.

### Check a running system

`npm run live` sends all requests of `test/mcp.http` and `test/authorizations.http` to the system in `test/.env` and compares the answers with the `# expect` lines in these files. It only reads, and needs no `npm ci`. The three users are described in `test/authorizations.http`, requests of a user without password in `.env` are skipped. Without a trusted certificate set `AIB_INSECURE_TLS=1`, see [Connect an MCP client](#connect-an-mcp-client). Every call leaves a row in `ZAIB_AUDIT`.

`test/run-http.mjs` also runs your own `.http` files, its head describes the lines it understands.

## License

Apache License 2.0
