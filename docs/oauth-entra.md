# Sign in with Microsoft Entra ID (OAuth, OpenID Connect)

You let the ABAP system accept tokens from Microsoft Entra ID. A call with such a token runs as the SAP user it is mapped to, so roles and access control work as with user and password. The server needs no code for this.

**Status, January 2027: not tested.** We have no Entra ID tenant. The guide combines three sources: our working setup [with Google](oauth-google.md), the documentation of Microsoft, and a [published example of AWS](https://github.com/aws-samples/sample-agentic-ai-process-automation-for-sap/blob/main/docs/sap/runbooks/m2m-oauth2-sap.md) that logs on at an S/4HANA 2023 with a token from Entra ID and maps it by `oid`. Please report what is different for you.

## Which way

| | Through the edge | Directly at SAP |
| --- | --- | --- |
| Guide | [ai-bridge-edge](https://github.com/abap-ai-bridge/ai-bridge-edge/blob/main/docs/entra-id.md), and steps 2 to 4 here | this page |
| Client ID and redirect address | one app registration for the edge | one app registration for the API |
| Token on the computer of the person | only one of the edge | the token for SAP |
| Sign-in from Claude Code | `/mcp`, in the browser | through the Azure CLI, see step 6 |

**The token is a full logon.** It is valid for the whole client of the SAP system, not only for the MCP server, until it expires, usually after about one hour. Never post it, and start with test users that have few roles in a test system.

`SOIDC` holds only one configuration per issuer and client, and each tenant is one issuer. Both ways at the same time in one SAP client would need the same app registration. Do not do that: people could then bypass the edge and its rules.

## Before you start

- `SAP_BASIS` 7.56 SP01 or higher, according to third-party sources. Transaction `SOIDC` must open. Another claim than `sub` may need a higher feature pack, AWS names Feature Pack 2.
- Authorization for `STRUST`, `SOIDC`, `SMICM` and `SU01`. These settings affect the whole system or client. Talk to the others who use it first.
- The system reaches `login.microsoftonline.com` over HTTPS.
- In Entra ID a role that may register apps and give admin consent.

The names of SAP fields and buttons below are translated from a German system. They can differ slightly in yours.

## 1. Register the API in Entra ID

Only for the direct way. For the edge use its own guide instead.

1. In the [Microsoft Entra admin center](https://entra.microsoft.com) open **App registrations > New registration**. Choose accounts **in this organizational directory only** (single tenant), without a redirect URI.
2. From **Overview** note the **Application (client) ID** and the **Directory (tenant) ID**.
3. **Manifest**: set `requestedAccessTokenVersion` in the section `api` to `2`. [Without it](https://learn.microsoft.com/en-us/entra/identity-platform/reference-microsoft-graph-app-manifest) access tokens have version 1, with another issuer (`https://sts.windows.net/...`) that SAP would not accept here.
4. **Expose an API**: add the proposed *Application ID URI* `api://<client ID>`, then a scope `access`.
5. Open the app under **Enterprise applications > Properties**, set [**Assignment required?**](https://learn.microsoft.com/en-us/entra/identity-platform/howto-restrict-your-app-to-a-set-of-users) to **Yes** and add the people under **Users and groups**.
6. **API permissions**: add the delegated permissions `openid` and `profile` of Microsoft Graph, then **Grant admin consent**. People cannot consent themselves if assignment is required.

## 2. Trust the certificates

Like [step 3 for Google](oauth-google.md#3-trust-the-certificates-of-google), with these two addresses. Both are on the same host:

- `https://login.microsoftonline.com/<tenant ID>/v2.0/.well-known/openid-configuration`
- `https://login.microsoftonline.com/<tenant ID>/discovery/v2.0/keys`

Import the upper certificates of the chain that your browser shows into **SSL client (Anonymous)** in `STRUST`. In 2025 Microsoft [moved this host](https://mc.merill.net/message/MC1193408) to the root `DigiCert Global Root G2`. If something is missing, the trace in `SMICM` names it, see [If something fails](oauth-google.md#if-something-fails).

## 3. Create the configuration in `SOIDC`

| Field | Value |
| --- | --- |
| Issuer | `https://login.microsoftonline.com/<tenant ID>/v2.0`, without a slash at the end |
| Client ID | the application (client) ID |
| User mapping claim | `oid` |
| User mapping mechanism | alias |
| Token forwarding mode (OIDC Bearer) | on |
| Interactive mode (OIDC Logon) | off |

- Use the issuer of your tenant, never `common` or `organizations`. Only then SAP refuses accounts of other companies.
- **Why `oid` and not `sub`:** Entra's `sub` is [different in every app](https://learn.microsoft.com/en-us/entra/identity-platform/id-token-claims-reference), nobody can look it up before the first sign-in, and with 43 characters in the examples of Microsoft it is longer than the alias in `SU01` with 40. `oid` is the *object ID* of the person, with 36 characters.
- **Why not the e-mail address or the user name:** both can change, and Microsoft says [not to use them for authorizations](https://learn.microsoft.com/en-us/entra/identity-platform/claims-validation).

Then import the metadata and the keys like in steps [4](oauth-google.md#4-create-the-configuration-in-soidc) and [5](oauth-google.md#5-import-the-keys) for Google. The JWKS download URL must be the second address from above. Unlike with Google it has the same host name as the issuer. Microsoft [changes its keys](https://learn.microsoft.com/en-us/entra/identity-platform/signing-key-rollover) from time to time without notice. Whether SAP loads new ones by itself is not tested: if all sign-ins fail at once, import the keys again.

## 4. Map the person to the SAP user

1. In Entra ID open **Users**, choose the person and copy the **Object ID**. For guests it is the one in your tenant.
2. In `SU01` enter it as *Alias* on the tab *Logon Data*, with hyphens and exactly as shown.

A user has only one alias. If yours already have one for another purpose, for example for the sign-in with Google, clarify this first.

## 5. Test without an MCP client

`test/oauth-entra.http` gets an ID token and calls the server with it. Its audience and issuer are the same as in the access token of step 6.

1. In the app registration under **Authentication** allow **public client flows**. It is only needed for this test, switch it off again afterwards.
2. Enter tenant ID and client ID as `AIB_ENTRA_TENANT` and `AIB_ENTRA_CLIENT` in `test/.env`.
3. Send call 1, open `verification_uri` in the browser, enter `user_code` and sign in. Then send call 2 and after it calls 3 to 5.

Many companies block this kind of sign-in (*device code flow*), and Microsoft [recommends it](https://learn.microsoft.com/en-us/entra/identity/conditional-access/concept-authentication-flows). Then skip this step and test with step 6.

To look at a token, decode it on your own computer as [described for Google](oauth-google.md#6-map-your-google-account-to-the-sap-user). `iss` must be the issuer, `aud` the client ID and `oid` the alias in `SU01`.

## 6. Connect Claude Code

Claude Code can get a token from a command each time it connects ([`headersHelper`](https://code.claude.com/docs/en/mcp#use-dynamic-headers-for-custom-authentication)). The Azure CLI delivers one for the signed-in person.

1. In the app registration under **Expose an API > Authorized client applications** add the Azure CLI with the client ID `04b07795-8ddb-461a-bbee-02f9e1bf7b46` and the scope `access`. Every assigned person can then get a token for SAP with the Azure CLI.
2. On the computer of the person:

```
az login --tenant <tenant ID> --allow-no-subscriptions
```

3. Add the server to `.mcp.json` of a project. The file contains no secret:

```json
{
  "mcpServers": {
    "abap": {
      "type": "http",
      "url": "https://<host>:<port>/sap/bc/http/sap/zaib_mcp/demo?sap-client=001",
      "headersHelper": "az account get-access-token --tenant <tenant ID> --scope api://<client ID>/access --query \"{Authorization: join(' ', ['Bearer', accessToken])}\" -o json"
    }
  }
}
```

If a call gets 401 because the token has expired, Claude Code runs the command again. The certificate of the SAP system must be trusted on this computer.

**The sign-in built into Claude Code** (`/mcp`, settings in `oauth`) probably does not work directly. Claude Code can name the address of the server as `resource`, and Entra ID refuses this with `AADSTS9010010` if it does not match the scope, as [users report](https://github.com/anthropics/claude-code/issues/76096). The HTTP service of SAP also does not tell clients where to sign in. With the edge neither matters, because Claude Code signs in at the edge.

## If something fails

SAP gives the same answer for every refused token. Change one thing at a time.

| Symptom | Cause |
| --- | --- |
| `SSSLERR_PEER_CERT_UNTRUSTED` during an import | A certificate is missing or in the wrong folder of `STRUST` |
| 401 | Compare the token with step 5: `iss` begins with `https://sts.windows.net` if step 1.3 is missing. Then check alias, claim, mechanism and keys |
| 403 | SAP knows the user, but a role is missing |
| `AADSTS50105` | The person is not assigned to the app, step 1.5 |
| `AADSTS65001` | The consent is missing: the Azure CLI is not entered under *Authorized client applications*, or the scope is another one |

## Undo everything

Delete the configuration in `SOIDC`, clear the aliases, remove the certificates you added in `STRUST` if nothing else uses them, and delete the app registration.
