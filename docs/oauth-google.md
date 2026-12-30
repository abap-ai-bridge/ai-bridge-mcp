# Sign in with Google (OAuth, OpenID Connect)

You let the ABAP system accept an ID token from Google. A call with such a token runs as the SAP user it is mapped to, so roles and access control work as with user and password. The server needs no code for this: the logon of the ABAP system checks the token before the handler class is called.

**Status, December 2026:** work in progress on ABAP Platform 2023. Confirmed there: a call with a Google ID token returns 200 and the list of tools, and a damaged token is rejected with 401 (calls 3 and 5 in step 7). **Not confirmed yet:** that the data is limited to what the mapped user may see (call 4).

## What this is good for

| | |
| --- | --- |
| Good for | testing the token logon of the HTTP service, roles and access control, without an own identity provider |
| Not possible | signing in from an MCP client such as Claude Code. Clients send the *access token*, and for users Google issues it in a format that SAP cannot check. That needs an identity provider with access tokens in JWT format, for example Microsoft Entra ID |

**The token is a full logon.** It is valid for the whole client of the SAP system, not only for the MCP server, until it expires after about one hour. Never post it, and map it only to a test user with few roles. Use a test system.

## Before you start

- `SAP_BASIS` 7.56 SP01 or higher, according to third-party sources. Transaction `SOIDC` must open.
- Authorization for `STRUST`, `SOIDC`, `SMICM` and `SU01`. These settings affect the whole system or client. Talk to the others who use it first.
- The system reaches `accounts.google.com` and `www.googleapis.com` over HTTPS.
- A running demo tool and the test user `ZAIB_C`, see `test/authorizations.http`.
- VS Code with the extension REST Client, and Node.js.

The names of SAP fields and buttons below are translated from a German system. They can differ slightly in yours.

## 1. Check the starting point

Open `test/oauth.http` and send calls 0a and 0b. Both must return 401. The header `WWW-Authenticate` does not tell you whether the token logon is available: on our system it said `Basic`, and the logon with a token worked later all the same.

## 2. Create the client at Google

1. In the [Google Cloud Console](https://console.cloud.google.com/auth/clients) create a project of its own and set up the consent screen. While it is in testing, add your account as a test user.
2. Create an OAuth client of type **TVs and Limited Input devices**.
3. Enter client ID and secret as `AIB_GOOGLE_CLIENT` and `AIB_GOOGLE_SECRET` in `test/.env`. Git ignores this file.

## 3. Trust the certificates of Google

1. Open these two addresses in the browser: [metadata](https://accounts.google.com/.well-known/openid-configuration) and [keys](https://www.googleapis.com/oauth2/v3/certs). `www.googleapis.com` without a path only shows an error.
2. In the certificate viewer first **click the upper entry in the hierarchy**, then export it. Otherwise you export the certificate of the website. You need `GTS Root R1` and `WR2`. If the second address shows another chain, export its upper certificates too.
3. In `STRUST` open the folder **SSL client (Anonymous)**, not *Standard*, and switch to change mode. In display mode *Add to Certificate List* is greyed out.
4. Import each certificate, choose *Add to Certificate List*, then **save**.

## 4. Create the configuration in `SOIDC`

1. Create a configuration with these values:

| Field | Value |
| --- | --- |
| Issuer | `https://accounts.google.com`, without a slash at the end |
| Client ID | your client ID from step 2 |
| User mapping claim | `sub` |
| User mapping mechanism | alias, the initial value is e-mail |
| Token forwarding mode (OIDC Bearer) | on |
| Interactive mode (OIDC Logon) | off |

2. Choose *Import metadata from provider*. The dialog compares your configuration with the metadata from Google. Select the rows with `≠` that you want to take over, except the last one:

| Property | Value from Google |
| --- | --- |
| JWKS download URL | `https://www.googleapis.com/oauth2/v3/certs` |
| Authorization endpoint URL | `https://accounts.google.com/o/oauth2/v2/auth` |
| Token endpoint URL | `https://oauth2.googleapis.com/token` |
| mTLS token endpoint alias | empty |
| End session endpoint URL | empty. SAP shows `https://`, therefore `≠`. It is only about signing out in the browser and should not matter here |

3. SAP warns that the **host name of the JWKS download URL does not match the host name of the issuer** and refers to SAP Note 3111813, which we have not read. With Google this is expected: the metadata of `accounts.google.com` names `www.googleapis.com` for the keys. With any other provider check it carefully, because whoever delivers the keys decides which tokens SAP accepts.

Only ever enter your own client ID. The issuer is the same for all Google accounts, so the client ID is what separates your tokens from those of other applications.

## 5. Import the keys

Import the keys in `SOIDC` from the JWKS download URL. SAP checks the signature of every token with them.

## 6. Map your Google account to the SAP user

`sub` ("subject") is the fixed number of your Google account, a long row of digits. It is part of every ID token. You enter the same number as alias of the SAP user. That is how SAP knows that a token with this number means `ZAIB_C`.

**Get the token**

1. Send call 1 in `test/oauth.http`. Open `verification_url` from the answer in the browser, enter `user_code` and sign in.
2. Send call 2. **Only this call fetches the token**, call 1 just starts the sign-in. `authorization_pending` means that you have not signed in yet, send it again.

**Read `sub` from the token**

3. In the answer of call 2 copy the value of `id_token`. It starts with `eyJ`, leave out the quotation marks. Decode it on your own computer, never on a website. In PowerShell:

```powershell
Get-Clipboard | node -e "let s='';process.stdin.on('data',d=>s+=d).on('end',()=>console.log(Buffer.from(s.trim().split('.')[1],'base64url').toString()))"
```

4. `iss` must be `https://accounts.google.com` and `aud` your client ID. Note the digits after `"sub":`, without quotation marks.

**Enter it in SAP**

5. In `SU01` open `ZAIB_C` in change mode. Enter the digits in the field *Alias* on the tab *Logon Data* and save. We have not checked these two names on the screen, they can differ.

## 7. Call the server with the token

Send calls 3 to 5. They take the token from call 2, so send call 2 first and use the same file. After one hour repeat calls 1 and 2.

| Call | Expected | Confirmed |
| --- | --- | --- |
| 3. List of tools | 200 with `demo_order_search` | yes |
| 4. Orders of customer 17 | 200 with order 201 only. This shows that the authorizations of `ZAIB_C` apply, the status 200 alone does not | status 200 yes, content not yet |
| 5. Damaged token | 401 | yes |

## If something fails

| Symptom | Cause |
| --- | --- |
| `SSSLERR_PEER_CERT_UNTRUSTED` during an import | A certificate is missing or in the wrong folder of `STRUST`, see below |
| 401 in call 3, also with `www-authenticate: Basic` and an HTML page | Check in this order: call 2 was sent and the token is less than one hour old, the alias in `SU01` is the value of `sub`, then user mapping, issuer, client ID and keys in `SOIDC` |
| 403 in call 3 | SAP knows the user, but a role is missing |

For `SSSLERR_PEER_CERT_UNTRUSTED` repeat the import and look at the trace in `SMICM`:

- **Which folder?** `AnonClient` above the connection stands for *SSL client (Anonymous)*.
- **Which certificate?** The trace names it after `missing certificate of`. Google sends `GTS Root R1` in a version that `GlobalSign Root CA` has issued. If `GTS Root R1` and `WR2` are not enough, add [GlobalSign Root CA](https://support.globalsign.com/ca-certificates/root-certificates/globalsign-root-certificates) in the same folder. We do not know yet whether it is always needed.
- Restart the ICM only if the trace no longer names a missing certificate. A restart cuts running connections.

## Undo everything

Delete the configuration in `SOIDC`, clear the alias of `ZAIB_C`, remove the certificates you added in `STRUST` if nothing else uses them, and delete the client at Google.
