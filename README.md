# ABAP AI Bridge: MCP Server

MCP server inside the ABAP stack, without a server in between. The tools, their authorization check and the audit come from [ai-bridge-base](https://github.com/abap-ai-bridge/ai-bridge-base). Protocol version is 2026-07-28, older clients connect through `initialize` (2025-11-25, 2025-06-18).

**Status:** in development towards 0.1, not for production. The code comes from the [pilot](https://github.com/abap-ai-bridge/ai-bridge-pilot), where it ran on ABAP Platform 2023. Since December 2026 this repository runs on ABAP Platform 2023 too, checked with HTTP calls and with Claude Code through `test/stdio-bridge.mjs`. Three users with different roles each saw only the tools and data their roles allow. A direct HTTPS connection of a client is not tested yet. All repositories and what comes next: [overview](https://github.com/abap-ai-bridge/ai-bridge-base#repositories).

| Package | Content |
| --- | --- |
| `ZAIB_MCP_PROTOCOL` | protocol, knows neither HTTP classes nor tools |
| `ZAIB_MCP_ADAPTER` | connects the protocol and the tool base |
| `ZAIB_MCP_HTTP` | HTTP entry point `ZCL_AIB_HTTP` for ABAP Cloud |

`PROTOCOL` and `ADAPTER` stay in ABAP 7.40 SP08 syntax as the foundation for a later legacy package.

HTTP calls with a Google ID token work, see [Sign in with Google](docs/oauth-google.md). Open: sign-in with OAuth from an MCP client. Until then use the server only for tests in a development system.

## Installation

Use the [abapgit-installation-kit](https://github.com/brandeis-consulting/abapgit-installation-kit) from version 0.3 with `https://github.com/abap-ai-bridge/ai-bridge-mcp` as entry repository and a root package with language version *ABAP for Cloud Development*, for example `ZAIB`. The kit installs the tool base first. The objects have the same names as in [ai-bridge-pilot](https://github.com/abap-ai-bridge/ai-bridge-pilot). Uninstall the pilot first, its configuration and audit rows are lost with the tables.

The HTTP service `ZAIB_MCP` is part of the repository. Its import into a new system is not tested yet. If it is missing after the installation, create it by hand: in ADT, package `ZAIB_MCP_HTTP`, HTTP service `ZAIB_MCP` with handler class `ZCL_AIB_HTTP`. On-premise also open the service in ADT and press **Publish Locally**. The service has no node in `SICF`. If calls end with `403 Service cannot be reached`, enable it in transaction `UCON_HTTP_SERVICES`.

The address is `https://<host>:<port>/sap/bc/http/sap/zaib_mcp/<access point>`, for example `demo` for the order demo of [ai-bridge-demo](https://github.com/abap-ai-bridge/ai-bridge-demo). The demo is a separate repository, and the calls in `test/` need it.

If ADT generated its own handler class while creating the service, enter `ZCL_AIB_HTTP` instead. The generated class is empty and answers every call with an empty body.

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
npm run unit   # ABAP Unit tests, transpiled to JavaScript, with SQLite, and the test of run-http.mjs
```

GitHub Actions runs both on every push. The checks use `main` of ai-bridge-base. `AIB_BASE=<folder>` runs the unit tests against a local copy.

### Check a running system

`npm run live` sends all requests of `test/mcp.http` and `test/authorizations.http` to the system in `test/.env` and compares the answers with the `# expect` lines in these files. It only reads, and needs no `npm ci`. The three users are described in `test/authorizations.http`, requests of a user without password in `.env` are skipped. Without a trusted certificate set `AIB_INSECURE_TLS=1`, see [Connect an MCP client](#connect-an-mcp-client). Every call leaves a row in `ZAIB_AUDIT`.

`test/run-http.mjs` also runs your own `.http` files, its head describes the lines it understands.

## License

Apache License 2.0
