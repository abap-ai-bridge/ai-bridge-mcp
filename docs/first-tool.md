# Your first own tool in under one hour

You create a CDS view, protect it, register it as a tool and call it from Claude Code. The example adds up the open orders of a customer. It uses the demo orders of [ai-bridge-base](https://github.com/abap-ai-bridge/ai-bridge-base), so it runs in every installation.

**`##` is your number.** Several people can work through this guide in the same system at the same time. Everybody gets a two-digit number, for example `07`. Replace every `##` with it, in names, sources and addresses. If you work alone, take `00`.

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
| Class | `ZCL_AIB_OPENORDERS_##` |
| Tool | `open_orders_##` |
| Toolset and access point | `TRAIN_##` |
| Role | `ZAIB_GEN_ORDERS_##` |
| Test user | `ZAIB_T##` |
| MCP server in Claude Code | `abap-##` |

## Before you start

- The trainer, or you yourself, has done [Preparing the system](#preparing-the-system).
- You have a developer user in ADT, your number, and the password of the test user `ZAIB_T##`.
- Claude Code and Node.js 24 are installed, and you have a local copy of this repository.

## 1. View and access control

In ADT create the package `ZAIB_TRAIN_##` below `ZAIB` with language version *ABAP for Cloud Development*.

In this package create the data definition `ZC_AIB_OPENORDERS_##`, paste this, replace `##` and activate it:

```
@AccessControl.authorizationCheck: #CHECK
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

Create the class `ZCL_AIB_OPENORDERS_##`, paste this, replace `##`, activate it and run it with F9:

```abap
CLASS zcl_aib_openorders_## DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES if_oo_adt_classrun.
ENDCLASS.
CLASS zcl_aib_openorders_## IMPLEMENTATION.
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

1. In the folder `test` of your local copy, copy `.env.example` to `.env` and set these lines. Take host, port and client from the trainer:

   ```
   AIB_URL=https://<host>:<port>/sap/bc/http/sap/zaib_mcp/train_##?sap-client=<client>
   AIB_USER_T=ZAIB_T##
   AIB_PASS_T="<password>"
   AIB_INSECURE_TLS=1
   ```

   The last line is only for test systems without a trusted certificate, see [Connect an MCP client](../README.md#connect-an-mcp-client).
2. In a terminal register the server:

   ```
   claude mcp add abap-## -- node <folder>/ai-bridge-mcp/test/stdio-bridge.mjs T
   ```

3. Start `claude` in the same folder. `/mcp` must show `abap-##` as connected.
4. Ask: "Call open_orders_## for customer 17 and show me the result from the system."

Expected is exactly one row: sales organization 2000, one open order, 120000.00 JPY. The customer also has an open order over 99.00 EUR in sales organization 1000. If it appears, the access control from step 1 is missing or the user has more authorizations than planned.

After a change to the tool, reconnect the server with `/mcp`, so that Claude Code reads the tool list again.

## If something does not work

| What you see | Cause |
| --- | --- |
| Error at activation, or `only ... are allowed` in the console | A `##` was not replaced |
| `... already exists in toolset ...` | Somebody else has your number, or one `##` got a different number |
| `Replace ## in AIB_URL` | A `##` was not replaced in `.env` |
| `Bridge: HTTP 401 ...` | User or password in `.env` is wrong, or `##` was not replaced in the user |
| `Bridge: HTTP 403 ...` | `S_START` is missing in the role, or the service is not enabled in `UCON_HTTP_SERVICES` |
| Connected, but no tool | Wrong number in the address, role from step 3 missing, or the class was not run with F9 |
| `Unknown tool` | Same causes. The server never tells a caller that a tool exists but is not allowed |
| The tool returns no rows | `ZAIB_DEMO` is missing in the role |
| `Internal error, reference ...` | Look up the reference in table `ZAIB_AUDIT`, field `MESSAGE` has the real text |

`ZAIB_AUDIT` has a row for every call, also for rejected ones.

## Your own data

Take the example and replace the source of the view.

- **Access control:** use the authorization object of the application, for sales orders `V_VBAK_VKO`. `examples/sales-order` in ai-bridge-base shows a complete tool on `I_SalesOrder`.
- **Fields:** list only what the model needs. Everything you list leaves the system.
- **`role`:** `R` is a mandatory filter, `O` an optional one, empty is output only. At least one field needs `R`, so nobody reads the whole table. Numbers and amounts cannot be filters.
- **`filter_kind`:** empty for one value, `R` for a range with `<name>From` and `<name>To`, `L` for a list.
- **`is_alpha`:** `X` for numbers with leading zeros, such as customers and documents.
- **Amounts:** convert them in the view with `curr_to_decfloat_amount`, as `ZC_AIB_DemoOrder` does. Otherwise currencies without decimals are wrong by a factor of 100.
- **Access point and toolset:** `zcl_aib_view_setup` creates missing ones and leaves existing ones as they are. The access point is the last part of the address, so a new one needs its own entry in the client.

## Preparing the system

Once for the system, by the trainer or by you if you work alone. Use a development or training system, never a productive one.

1. Install ai-bridge-base and ai-bridge-mcp, see the [README](../README.md#installation), and run `ZCL_AIB_DEMO_SETUP` once with F9. All participants read the same demo orders, nobody changes them.
2. Give every participant a number and a developer user who may work in ADT below `ZAIB`.
3. In `SU01` create a test user `ZAIB_T##` per participant: user type *System*, a password of its own, no roles. The password ends up in a local file, so use it nowhere else. Set an end date for the validity.
4. The participants need `PFCG` for step 3, including the assignment of the role to their test user. If they must not have that, create the roles beforehand. The values can name a tool that does not exist yet.
5. Hand out host, port, client, number and the password of the test user.
6. Work through the guide once with number `00`.

After the training delete or lock the test users, and delete the roles and the packages `ZAIB_TRAIN_##`. The rows with `TRAIN_##` in the `ZAIB_` tables stay behind. Without their view the tools cannot be called.
