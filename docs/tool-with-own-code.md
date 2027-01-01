# A tool with its own code

Most tools only read a CDS view and need no code, see [Your first own tool](first-tool.md). Write code if a tool calculates, compares or changes something. This guide builds a small one: it adds up the open demo orders of a customer and says whether a limit is exceeded.

Replace `##` with your two-digit number, as in the first guide. Package, role and access point `TRAIN_##` come from there too.

The code is checked with abaplint, and the tool and the class that finds it have run outside SAP against a table instead of the view. The guide as a whole has not run in an SAP system yet.

## How a tool finds its code

One global class holds all tools of a package. Each tool is a local class in it. A call takes this way:

| Step | Where | In the example |
| --- | --- | --- |
| 1. The client calls a tool | `TOOL_NAME` in table `ZAIB_TOOL` | `order_limit_##` |
| 2. The row names the global class | `CLASS_NAME` in the same row | `ZCL_AIB_MY_TOOLS_##` |
| 3. The row names the tool in this class | `SOURCE` in the same row | `ORDER_LIMIT` |
| 4. `CONFIGURE` creates the local class for `SOURCE` | global class | `WHEN source_of-order_limit` |
| 5. The local class does the work | tab *Local Types* in ADT | `lcl_order_limit` |

**Name the local class like `SOURCE`, with `lcl_` in front.** `ORDER_LIMIT` is `lcl_order_limit`. Then you find the code of a tool from its row in `ZAIB_TOOL` without looking into `CONFIGURE`. The name of the tool itself may differ, clients see only that one.

## 1. The global class

It only passes calls on and looks the same in every package. Only the names and the lines marked with `one line per tool` are yours. Create the class `ZCL_AIB_MY_TOOLS_##` in the package `ZAIB_TRAIN_##` and paste this. Activate it after step 2.

```abap
"! Tools with their own code. SOURCE in ZAIB_TOOL = ORDER_LIMIT is local class LCL_ORDER_LIMIT.
CLASS zcl_aib_my_tools_## DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES zif_aib_tool.
    INTERFACES zif_aib_tool_config.
    "! Values of SOURCE in ZAIB_TOOL
    CONSTANTS:
      BEGIN OF source_of,
        order_limit TYPE zaib_tool-source VALUE 'ORDER_LIMIT', " one line per tool
      END OF source_of.
  PRIVATE SECTION.
    "! The local class that belongs to SOURCE
    DATA local_tool TYPE REF TO zif_aib_tool.
    METHODS check_configured
      RAISING zcx_aib_tool.
ENDCLASS.
CLASS zcl_aib_my_tools_## IMPLEMENTATION.
  METHOD zif_aib_tool_config~configure.
    CLEAR local_tool.
    CASE source.
      WHEN source_of-order_limit. " one line per tool
        local_tool = NEW lcl_order_limit( ).
    ENDCASE.
  ENDMETHOD.

  METHOD zif_aib_tool~get_definition.
    check_configured( ).
    result = local_tool->get_definition( ).
  ENDMETHOD.

  METHOD zif_aib_tool~execute.
    check_configured( ).
    result = local_tool->execute( request ).
  ENDMETHOD.

  METHOD check_configured.
    IF local_tool IS NOT BOUND.
      RAISE EXCEPTION NEW zcx_aib_tool( message = `SOURCE is empty or has no line in CONFIGURE.` ).
    ENDIF.
  ENDMETHOD.
ENDCLASS.
```

## 2. The local class

This is the tool. It has two methods: `GET_DEFINITION` tells the client what goes in and what comes out, `EXECUTE` does the work. Paste this into the tab *Local Types* of the same class, then activate everything together.

```abap
"! SOURCE = ORDER_LIMIT
"! Adds up the open orders of a customer in one currency and compares the sum with a limit.
CLASS lcl_order_limit DEFINITION FINAL.
  PUBLIC SECTION.
    INTERFACES zif_aib_tool.
  PRIVATE SECTION.
    TYPES ty_amount TYPE p LENGTH 12 DECIMALS 3.
    TYPES:
      BEGIN OF ty_input,
        sold_to_party TYPE zaib_demo_order-sold_to_party,
        currency      TYPE zaib_demo_order-currency,
        limit         TYPE ty_amount,
      END OF ty_input.
    METHODS read_input
      IMPORTING args_json     TYPE string
      RETURNING VALUE(result) TYPE ty_input
      RAISING   zcx_aib_tool.
ENDCLASS.
CLASS lcl_order_limit IMPLEMENTATION.
  METHOD zif_aib_tool~get_definition.
    result-activity = zif_aib_tool=>activity_read.
    result-input_schema =
      `{"type":"object","additionalProperties":false,"required":["soldToParty","currency","limit"],"properties":{` &&
      `"soldToParty":{"type":"string","minLength":1,"maxLength":10,"description":"Number of the sold-to party"},` &&
      `"currency":{"type":"string","minLength":3,"maxLength":3,"description":"Only orders in this currency count"},` &&
      `"limit":{"type":"number","description":"Highest allowed total of the open orders"}}}`.
    result-output_schema =
      `{"type":"object","required":["openAmount","orderCount","exceeded"],"properties":{` &&
      `"openAmount":{"type":"number","description":"Total of the open orders"},` &&
      `"orderCount":{"type":"integer","description":"Number of open orders"},` &&
      `"exceeded":{"type":"boolean","description":"true: the total is higher than the limit"}}}`.
  ENDMETHOD.

  METHOD zif_aib_tool~execute.
    DATA open_amount TYPE ty_amount.
    DATA(input) = read_input( request-args_json ).
    " The view has an access control, so the user gets only orders of their sales organizations
    SELECT FROM ZC_AIB_DemoOrder
      FIELDS NetAmount
      WHERE SoldToParty = @input-sold_to_party AND Currency = @input-currency AND ProcessStatus <> 'C'
      INTO TABLE @DATA(orders).
    LOOP AT orders INTO DATA(order).
      open_amount = open_amount + order-NetAmount.
    ENDLOOP.
    DATA(exceeded) = COND string( WHEN open_amount > input-limit THEN `true` ELSE `false` ).
    result-json = |\{"openAmount":{ open_amount NUMBER = RAW },"orderCount":{ lines( orders ) },"exceeded":{ exceeded }\}|.
    result-row_count = 1.
  ENDMETHOD.

  METHOD read_input.
    DATA customer TYPE string.
    TRY.
        DATA(args) = zcl_aib_json=>parse_string( args_json ).
        customer = args->child( name = `soldToParty` )-value.
        result-currency = args->child( name = `currency` )-value.
        result-limit = args->child( name = `limit` )-value.
      CATCH zcx_aib_json cx_sy_conversion_error INTO DATA(error).
        RAISE EXCEPTION NEW zcx_aib_tool( message = `The input is not valid.` previous = error ).
    ENDTRY.
    IF customer CO `0123456789` AND strlen( customer ) < 10.
      customer = repeat( val = `0` occ = 10 - strlen( customer ) ) && customer.
    ENDIF.
    result-sold_to_party = customer.
  ENDMETHOD.
ENDCLASS.
```

What you need to know for your own tool:

- **Input schema:** before `EXECUTE` the tool base checks type, mandatory fields, unknown fields, `enum`, lengths and number of entries. Everything else, such as value ranges, you check yourself.
- **Texts in the schema:** the model reads them to fill the input and to understand the answer. Write them for somebody who does not know your system.
- **Texts in the answer:** put every text through `zcl_aib_json=>quote( )`, it adds the quotation marks and escapes the content.
- **Errors:** raise `ZCX_AIB_TOOL` with a text that the model may see. The text of every other exception goes only into `ZAIB_AUDIT`.
- **Authorizations:** the tool base checks whether the user may call the tool, not which data it returns. Read from views with access control, or check yourself.
- **Changing data:** return `activity_create` or `activity_delete` instead of `activity_read`. Never use `COMMIT` or `ROLLBACK`, the tool base commits after success. The access point must allow writing tools, field `MAY_WRITE` in `ZAIB_ACCESS`.

## 3. Register the tool

The maintenance app creates only view tools, so a class writes the row in `ZAIB_TOOL`. Here you see the assignment from above again. Create the class `ZCL_AIB_MY_SETUP_##`, paste this, activate it and run it with F9:

```abap
CLASS zcl_aib_my_setup_## DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES if_oo_adt_classrun.
ENDCLASS.
CLASS zcl_aib_my_setup_## IMPLEMENTATION.
  METHOD if_oo_adt_classrun~main.
    DATA(tool) = VALUE zaib_tool(
      tool_name   = 'order_limit_##'
      toolset     = 'TRAIN_##'
      class_name  = 'ZCL_AIB_MY_TOOLS_##'
      source      = zcl_aib_my_tools_##=>source_of-order_limit
      status      = zif_aib_catalog=>status-released
      description = 'Adds up the open orders of a sold-to party in one currency and says whether a limit is exceeded.' ).
    TRY.
        NEW zcl_aib_tool_check( )->check( tool = tool fields = VALUE #( ) ).
        MODIFY zaib_tool FROM @tool.
        out->write( |{ tool-tool_name } is registered with { tool-class_name }, SOURCE { tool-source }.| ).
      CATCH zcx_aib_tool INTO DATA(error).
        out->write( |ERROR, nothing written: { error->get_text( ) }| ).
    ENDTRY.
  ENDMETHOD.
ENDCLASS.
```

The check creates the tool in the same way as a call. A wrong class name, or a `SOURCE` without a line in `CONFIGURE`, shows up here.

## 4. Call it

Add `ORDER_LIMIT_##` to the tools of object `ZAIB_TOOL` in your role and generate the profile. Reconnect with `/mcp` in Claude Code and ask: "Are the open orders of customer 17 in JPY above 100000? Use order_limit_##."

Expected with sales organization 2000: one open order, 120000 JPY, limit exceeded.

## One more tool

1. Write a local class `lcl_<name>` in the tab *Local Types*.
2. Add `<name>` to `source_of` and a `WHEN` to `CONFIGURE`.
3. Register a row with the same `CLASS_NAME` and the new `SOURCE`.

Do not create another global class. A larger example with five tools and tests is [ai-bridge-user-admin](https://github.com/abap-ai-bridge/ai-bridge-user-admin).

## If something does not work

| What you see | Cause |
| --- | --- |
| `SOURCE is empty or has no line in CONFIGURE.` | `SOURCE` in `ZAIB_TOOL` and the constant differ, or the `WHEN` is missing |
| `SOURCE is set, but the class does not use it.` | The global class does not implement `ZIF_AIB_TOOL_CONFIG` |
| `Class ... is missing or not a tool.` | `CLASS_NAME` is wrong, or the class is not active or does not implement `ZIF_AIB_TOOL` |
| `Unknown tool` | The role does not contain the tool, or toolset or access point is not released |
| `Internal error, reference ...` | The tool raised another exception. Look up the reference in `ZAIB_AUDIT`, field `MESSAGE` has the real text |
