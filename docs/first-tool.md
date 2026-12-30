# Your first own tool in under one hour

You create a CDS view, protect it, register it as a tool and call it from Claude Code. The example adds up the open orders of a customer. It uses the demo orders of [ai-bridge-base](https://github.com/abap-ai-bridge/ai-bridge-base), so it runs in every installation.

The view, the access control and the registration below have run on ABAP Platform 2023 under other names. The times are estimates, nobody has measured the whole guide yet.

| Step | Minutes |
| --- | --- |
| 1. View and access control | 15 |
| 2. Register the tool | 10 |
| 3. Role for the test user | 15 |
| 4. Call it from Claude Code | 10 |

## Before you start

- ai-bridge-base and ai-bridge-mcp are installed, and `ZCL_AIB_DEMO_SETUP` has run once with F9. See the [README](../README.md#installation).
- You have a test user who may call `demo_order_search` for sales organization 2000 only, and its data is in `test/.env` as `AIB_USER_C` and `AIB_PASS_C`.
- Claude Code is connected with this user, see [Connect an MCP client](../README.md#connect-an-mcp-client). The question "Which orders does customer 17 have?" returns only order 201.
- You have a package of your own with language version *ABAP for Cloud Development*, for example `ZAIB_MY_TOOLS` below `ZAIB`.

## 1. View and access control

In ADT create the data definition `ZC_MY_OPENORDERS`, paste this and activate it:

```
@AccessControl.authorizationCheck: #CHECK
@EndUserText.label: 'Open Orders per Customer'
define view entity ZC_MY_OpenOrders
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

Then create the access control `ZC_MY_OPENORDERS`, paste this and activate it:

```
@EndUserText.label: 'Open Orders per Customer'
@MappingRole: true
define role ZC_MY_OPENORDERS {
  grant select on ZC_MY_OpenOrders
    where ( SalesOrganization ) = aspect pfcg_auth( ZAIB_DEMO, ZAIB_VKORG, ACTVT = '03' );
}
```

**Do not skip the access control.** `ZC_AIB_DemoOrder` has one, but it does not apply when another view reads from it. Without your own the tool shows the orders of all sales organizations.

## 2. Register the tool

Create the class `ZCL_MY_OPEN_ORDERS_SETUP`, paste this, activate it and run it with F9:

```abap
CLASS zcl_my_open_orders_setup DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES if_oo_adt_classrun.
ENDCLASS.
CLASS zcl_my_open_orders_setup IMPLEMENTATION.
  METHOD if_oo_adt_classrun~main.
    out->write( NEW zcl_aib_view_setup( )->write( VALUE #(
      access_id   = 'DEMO'
      toolset     = 'DEMO'
      tool_name   = 'my_open_orders'
      view        = 'ZC_MY_OPENORDERS'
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

The console must show `my_open_orders is registered at access point DEMO.` and the authorization that other users need. After a line with `ERROR` fix the class and run it again. A broken tool stays a draft that no client sees.

The model chooses the tool by `description` and fills the inputs by `text`. Write both for somebody who does not know your system.

## 3. Role for the test user

The test user does not see the tool yet, because its role names only `demo_order_search`. In transaction `PFCG`:

1. Create the single role `ZAIB_MY_OPEN_ORDERS` and save it.
2. On the tab *Authorizations* change the authorization data. Choose no template.
3. Add the authorization object `ZAIB_TOOL` manually with activity `03`, toolset `DEMO` and tool `MY_OPEN_ORDERS`, in upper case.
4. Save and generate the profile.
5. On the tab *User* enter the test user and run the user comparison.

The test user already has `ZAIB_DEMO` for sales organization 2000 from its first role. A new user needs that object too.

## 4. Call it from Claude Code

1. Enter `/mcp` in Claude Code and reconnect `abap-demo`, so that it reads the tool list again.
2. Ask: "Call my_open_orders for customer 17 and show me the result from the system."

Expected is exactly one row: sales organization 2000, one open order, 120000.00 JPY. The customer also has an open order over 99.00 EUR in sales organization 1000. If it appears, the access control from step 1 is missing or the user has more authorizations than planned.

## If something does not work

| What you see | Cause |
| --- | --- |
| The tool is missing in Claude Code | Client not reconnected, role from step 3 missing, or the class was not run with F9 |
| `Unknown tool` | Same causes. The server never tells a caller that a tool exists but is not allowed |
| The tool returns no rows | The user has no `ZAIB_DEMO` for the sales organization, or the customer has no open orders |
| `Internal error, reference ...` | Look up the reference in table `ZAIB_AUDIT`, field `MESSAGE` has the real text |
| `Bridge: ...` | The connection failed before the server answered, see the README |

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
