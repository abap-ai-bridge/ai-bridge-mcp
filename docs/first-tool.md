# Your first own tool in under one hour

You create a CDS view, protect it, register it as a tool and call it from Claude Code. The example adds up the open orders of a customer. It uses the demo orders of [ai-bridge-demo](https://github.com/abap-ai-bridge/ai-bridge-demo), which you install once in the development or training system.

**`##` is your number.** Several people can work through this guide in the same system at the same time. Everybody gets a two-digit number, for example `07`. Replace every `##` with it, in names, sources and addresses. If you work alone, take `00`. Placeholders in angle brackets such as `<SYSTEM_URL>` are different: they are the same for all participants, and you need them only in step 4.

The view, the access control and the registration have run on ABAP Platform 2023 under other names. The times are estimates, nobody has measured the whole guide yet.

| Step | Minutes |
| --- | --- |
| 1. View and access control | 15 |
| 2. Register the tool | 10 |
| 3. Role for the test user | 15 |
| 4. Connect Claude Code and call the tool | 15 |

## Your objects

| What | Name |
| --- | --- |
| Package | `ZAIB_TRAIN_##` |
| View and access control | `ZC_AIB_OPENORDERS_##` |
| Setup class, one for all your tools | `ZCL_AIB_SETUP_##` |
| Tool | `open_orders_##` |
| Toolset and access point | `TRAIN_##` |
| Role | `ZAIB_GEN_ORDERS_##` |
| Test user | `ZAIB_T##` |
| MCP server in Claude Code | `abap-##` |

## Before you start

- The trainer, or you yourself, has done [Preparing the system](#preparing-the-system).
- You have a developer user in ADT, your number, the system URL, the client, and the password of the test user `ZAIB_T##`.
- [Claude Code](https://code.claude.com/docs/en/setup) and [Node.js 24](https://nodejs.org/en/download) are installed on your Windows or Linux computer. Linux distributions often come with an older Node.js.

## 1. View and access control

In ADT create the package `ZAIB_TRAIN_##` below `ZAIB` with language version *ABAP for Cloud Development*.

In this package create the data definition `ZC_AIB_OPENORDERS_##`, paste this, replace `##` and activate it:

```
@AccessControl.authorizationCheck: #MANDATORY
@EndUserText.label: 'Open Orders per Customer'
define view entity ZC_AIB_OpenOrders_##
  as select from ZC_AIB_DemoOrder
{
  key SoldToParty,
  key SalesOrganization,
  key Currency,
      count( * )       as OrderCount,
      sum( NetAmount ) as OpenAmount
}
where
  ProcessStatus <> 'C'
group by
  SoldToParty,
  SalesOrganization,
  Currency
```

`#MANDATORY` makes the system refuse to read the view as long as it has no access control. The maintenance app only releases tools on such views.

Then create the access control `ZC_AIB_OPENORDERS_##`, paste this, replace `##` and activate it:

```
@EndUserText.label: 'Open Orders per Customer'
@MappingRole: true
define role ZC_AIB_OPENORDERS_## {
  grant select on ZC_AIB_OpenOrders_##
    where ( SalesOrganization ) = aspect pfcg_auth( ZAIB_DEMO, ZAIB_VKORG, ACTVT = '03' );
}
```

**Do not skip the access control.** `ZC_AIB_DemoOrder` has one, but it does not apply when another view reads from it. Without your own the tool shows the orders of all sales organizations.

## 2. Register the tool

The tool itself needs no class. This setup class only writes the registration, and you need it once for all your tools. Create the class `ZCL_AIB_SETUP_##`, paste this, replace `##`, activate it and run it with F9:

```abap
CLASS zcl_aib_setup_## DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES if_oo_adt_classrun.
ENDCLASS.
CLASS zcl_aib_setup_## IMPLEMENTATION.
  METHOD if_oo_adt_classrun~main.
    out->write( NEW zcl_aib_view_setup( )->write( VALUE #(
      access_id   = 'TRAIN_##'
      toolset     = 'TRAIN_##'
      tool_name   = 'open_orders_##'
      view        = 'ZC_AIB_OPENORDERS_##'
      description = 'Returns number and total amount of the open orders of a sold-to party per sales organization and currency.'
      fields      = VALUE #(
        ( field_name = 'SoldToParty'       json_name = 'soldToParty'       role = 'R' is_alpha = 'X'
          text = 'Number of the sold-to party' )
        ( field_name = 'SalesOrganization' json_name = 'salesOrganization' role = 'O'
          text = 'Sales organization' )
        ( field_name = 'Currency'          json_name = 'currency'
          text = 'Currency' )
        ( field_name = 'OrderCount'        json_name = 'orderCount'
          text = 'Number of open orders' )
        ( field_name = 'OpenAmount'        json_name = 'openAmount'
          text = 'Total net amount of the open orders as a decimal number, see currency' ) ) ) ) ).
  ENDMETHOD.
ENDCLASS.
```

The console must show `open_orders_## is registered at access point TRAIN_##.` with your number, and the authorization that other users need. After a line with `ERROR` fix the class and run it again. A broken tool stays a draft that no client sees. A tool that already belongs to another view or toolset is not overwritten.

For every further tool copy the `out->write( ... )` statement in the same class and change its values. Do not create another class. Running the class again just writes all its tools again.

The model chooses the tool by `description` and fills the inputs by `text`. Write both for somebody who does not know your system.

## 3. Role for the test user

`ZAIB_T##` has no role and sees no tool yet. In transaction `PFCG`:

1. Create the single role `ZAIB_GEN_ORDERS_##` and save it.
2. On the tab *Authorizations* change the authorization data. Choose no template.
3. Add three authorization objects manually and fill them:

   | Object | Values |
   | --- | --- |
   | `S_START` | program ID `R3TR`, object type `HTTP`, object name `ZAIB_MCP`. PFCG has its own dialog for these values |
   | `ZAIB_TOOL` | activity `03`, toolset `TRAIN_##`, tool `OPEN_ORDERS_##` in upper case |
   | `ZAIB_DEMO` | activity `03`, sales organization `2000` |

4. Save and generate the profile.
5. On the tab *User* enter `ZAIB_T##` and run the user comparison.

The first object lets the user reach the MCP server, the second lets the user call the tool, the third decides which orders it returns.

## 4. Connect Claude Code and call the tool

Claude Code runs in a terminal. A small script, the bridge, connects it with the SAP system. Commands that differ are given for Windows and for Linux, all others are the same.

### Open a terminal

- **Windows:** press the Windows key, type `powershell` and press Enter. The line starts with `PS C:\Users\...>`. Do not use the old command prompt (`cmd`), some commands do not work there.
- **Linux:** press `Ctrl+Alt+T`, or search for *Terminal* in the applications. On a server the SSH session is your terminal.

Check the two programs:

```
claude --version
node --version
```

Node.js must show `v24` or higher. If one of them is not found, install it, see [Before you start](#before-you-start), and open a **new** terminal.

### Get the bridge

This creates the folder `ai-bridge` in your home directory and loads this repository into it:

```
mkdir ~/ai-bridge
cd ~/ai-bridge
git clone https://github.com/abap-ai-bridge/ai-bridge-mcp
```

Without Git, download the [ZIP file](https://github.com/abap-ai-bridge/ai-bridge-mcp/archive/refs/heads/main.zip), unpack it into `ai-bridge` and rename the folder `ai-bridge-mcp-main` to `ai-bridge-mcp`.

### Enter the system and the test user

Copy the template and open the copy in an editor.

Windows:

```powershell
Copy-Item ai-bridge-mcp/test/.env.example ai-bridge-mcp/test/.env
notepad ai-bridge-mcp/test/.env
```

Linux:

```bash
cp ai-bridge-mcp/test/.env.example ai-bridge-mcp/test/.env
chmod 600 ai-bridge-mcp/test/.env
nano ai-bridge-mcp/test/.env
```

Fill these lines, leave the others as they are:

```
AIB_URL=<SYSTEM_URL>/sap/bc/http/sap/zaib_mcp/train_##?sap-client=<CLIENT>
AIB_USER_T=ZAIB_T##
AIB_PASS_T="<PASSWORD>"
AIB_INSECURE_TLS=1
```

Replace `##` and the placeholders, including the angle brackets:

| Placeholder | Meaning | Example |
| --- | --- | --- |
| `<SYSTEM_URL>` | protocol, host and port of the SAP system, without `/` at the end | `https://sap.example.com:44300` |
| `<CLIENT>` | SAP client with three digits | `001` |
| `<PASSWORD>` | password of `ZAIB_T##` | |

`AIB_INSECURE_TLS=1` is only for test systems without a trusted certificate, see [Connect an MCP client](../README.md#connect-an-mcp-client).

Save and close the editor, in `nano` with `Ctrl+O`, Enter, `Ctrl+X`.

### Register the bridge and start Claude Code

Stay in the folder `ai-bridge`. Both commands are the same on Windows and Linux:

```
claude mcp add abap-## -- node "$PWD/ai-bridge-mcp/test/stdio-bridge.mjs" T
claude
```

At the first start Claude Code asks you to sign in and whether you trust the folder. The registration belongs to this folder. To come back later, open a terminal and enter `cd ~/ai-bridge`, then `claude`. `/exit` ends Claude Code.

### Call the tool

1. Enter `/mcp` in Claude Code. It must show `abap-##` as connected.
2. Ask: "Call open_orders_## for customer 17 and show me the result from the system."
3. Claude Code asks whether it may use the tool. Allow it.

Expected is exactly one row: sales organization 2000, one open order, 120000.00 JPY. The customer also has an open order over 99.00 EUR in sales organization 1000. If it appears, the access control from step 1 is missing or the user has more authorizations than planned.

After a change to the tool, reconnect the server with `/mcp`, so that Claude Code reads the tool list again.

## If something does not work

| What you see | Cause |
| --- | --- |
| Error at activation, or `only ... are allowed` in the console | A `##` was not replaced |
| `... already exists in toolset ...` | Somebody else has your number, or one `##` got a different number |
| `abap-##` failed in `/mcp` | Run `node ai-bridge-mcp/test/stdio-bridge.mjs T` in the folder `ai-bridge`. It names what is wrong in `.env`. If it just waits, `.env` is complete, end it with `Ctrl+C` |
| `Replace ... in AIB_URL` | A `##` or a placeholder such as `<SYSTEM_URL>` was not replaced in `.env` |
| `/mcp` does not know `abap-##` | Claude Code was started in another folder than the registration |
| `claude` or `node` is not found | Not installed, or the terminal was open before the installation |
| `Bridge: HTTP 401 ...` | User or password in `.env` is wrong, or `##` was not replaced in the user |
| `Bridge: HTTP 403 ...` | `S_START` is missing in the role, or the service is not enabled in `UCON_HTTP_SERVICES` |
| Connected, but no tool | Wrong number in the address, role from step 3 missing, or the class was not run with F9 |
| `Unknown tool` | Same causes. The server never tells a caller that a tool exists but is not allowed |
| The tool returns no rows | `ZAIB_DEMO` is missing in the role |
| `Internal error, reference ...` | Look up the reference in table `ZAIB_AUDIT`, field `MESSAGE` has the real text |

`ZAIB_AUDIT` has a row for every call, also for rejected ones.

## Your own data

Take the example and replace the source of the view. Which sources exist depends on the system.

### ABAP trial: flight reference scenario

An ABAP trial has no applications such as sales or finance, so `I_SalesOrder` does not exist there. It has the flight reference scenario `/DMO/` with travels, agencies and bookings. This view and access control have run on ABAP Platform 2023:

```
@AccessControl.authorizationCheck: #MANDATORY
@EndUserText.label: 'Travels per Agency'
@Metadata.ignorePropagatedAnnotations: true
define view entity ZC_AIB_Travel_##
  as select from /DMO/I_Travel_U
{
  key TravelID,
      AgencyID,
      _Agency.CountryCode as AgencyCountry,
      BeginDate,
      cast( curr_to_decfloat_amount( TotalPrice ) as abap.dec( 23, 3 ) ) as TotalPrice,
      CurrencyCode,
      Status
}
```

```
@EndUserText.label: 'Travels per Agency'
@MappingRole: true
define role ZC_AIB_TRAVEL_## {
  grant select on ZC_AIB_Travel_##
    where ( AgencyCountry ) = aspect pfcg_auth( /DMO/TRVL, /DMO/CNTRY, ACTVT = '03' );
}
```

In your setup class from step 2 add a second `out->write( ... )` with this view, a new `tool_name` and these fields. `AgencyID` is the mandatory filter with `role = 'R'` and `is_alpha = 'X'`. The role of the user needs `/DMO/TRVL` instead of `ZAIB_DEMO`. If the tool returns no rows although the role is right, the travels are missing: run `/DMO/CL_FLIGHT_DATA_GENERATOR` with F9, but not during a training, it replaces the data for everybody.

### S/4HANA: application data

Only on S/4HANA there are views such as `I_SalesOrder` and authorization objects such as `V_VBAK_VKO`. [`examples/sales-order`](https://github.com/abap-ai-bridge/ai-bridge-demo/tree/main/examples/sales-order) in ai-bridge-demo is a template for such a tool. It has not run in an S/4HANA system yet, and on an ABAP trial it cannot be activated.

### What to watch

- **Access control:** use the authorization object of the application, not `ZAIB_DEMO`.
- **Fields:** list only what the model needs. Everything you list leaves the system.
- **`role`:** `R` is a mandatory filter, `O` an optional one, empty is output only. At least one field needs `R`, so nobody reads the whole table. Numbers and amounts cannot be filters.
- **`filter_kind`:** empty for one value, `R` for a range with `<name>From` and `<name>To`, `L` for a list.
- **`is_alpha`:** `X` for numbers with leading zeros, such as customers and documents.
- **Amounts:** convert them in the view with `curr_to_decfloat_amount`, as `ZC_AIB_DemoOrder` does. Otherwise currencies without decimals are wrong by a factor of 100.
- **Access point and toolset:** `zcl_aib_view_setup` creates missing ones and leaves existing ones as they are. The access point is the last part of the address, so a new one needs its own entry in the client.

## When a view is not enough

If a tool has to calculate, compare or change something, continue with [A tool with its own code](tool-with-own-code.md).

## Preparing the system

Once for the system, by the trainer or by you if you work alone. Use a development or training system, never a productive one.

1. Install the bridge with [ai-bridge-s4-install](https://github.com/abap-ai-bridge/ai-bridge-s4-install), then the demos with [ai-bridge-demo-install](https://github.com/abap-ai-bridge/ai-bridge-demo-install). Then run `ZCL_AIB_DEMO_SETUP` once with F9. All participants read the same demo orders, nobody changes them.
2. Give every participant a number and a developer user who may work in ADT below `ZAIB`.
3. In `SU01` create a test user `ZAIB_T##` per participant: user type *System*, a password of its own, no roles. The password ends up in a local file, so use it nowhere else. Set an end date for the validity.
4. The participants need `PFCG` for step 3, including the assignment of the role to their test user. If they must not have that, create the roles beforehand. The values can name a tool that does not exist yet.
5. Hand out system URL, client, number and the password of the test user.
6. Work through the guide once with number `00`.

After the training delete or lock the test users, and delete the roles and the packages `ZAIB_TRAIN_##`. The rows with `TRAIN_##` in the `ZAIB_` tables stay behind. Without their view the tools cannot be called.
