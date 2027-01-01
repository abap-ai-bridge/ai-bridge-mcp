# A tool with its own code

Most tools only read a CDS view and need no code, see [Your first own tool](first-tool.md). Write code if a tool calculates, compares or changes something. This guide builds a small one: it adds up the open demo orders of a customer and says whether a limit is exceeded.

Replace `##` with your two-digit number, as in the first guide. Package, role, toolset and access point `TRAIN_##` come from there too.

The example has run on ABAP Platform 2023 with the result described below. The call with an own role in step 4 has not been tried there.

## The structure

- **One global class per toolset.** It inherits from `ZCL_AIB_TOOLSET` and only says which tools there are.
- **One local class per tool.** It inherits from `ZCL_AIB_TOOL` and has two methods: `DEFINE` describes the tool, `RUN` does the work.

The superclasses do the rest. They implement the interface `ZIF_AIB_TOOL`, build the JSON schemas from your ABAP structures, fill the input and write the output as JSON.

A call finds its code in this way:

| Step | Where | In the example |
| --- | --- | --- |
| 1. The client calls a tool | `TOOL_NAME` in table `ZAIB_TOOL` | `order_limit_##` |
| 2. The row names the class of the toolset | `CLASS_NAME` in the same row | `ZCL_AIB_TRAIN_##` |
| 3. The row names the tool in this class | `SOURCE` in the same row | `ORDER_LIMIT` |
| 4. `CREATE_TOOL` creates the local class | global class | `WHEN 'ORDER_LIMIT'` |
| 5. The local class does the work | tab *Local Types* in ADT | `lcl_order_limit` |

**Name the local class like `SOURCE`, with `lcl_` in front.** `ORDER_LIMIT` is `lcl_order_limit`. Then you find the code of a tool from its row in `ZAIB_TOOL`. The name of the tool itself may differ, clients see only that one.

## 1. The global class of the toolset

Create the class `ZCL_AIB_TRAIN_##` in the package `ZAIB_TRAIN_##` and paste this. Activate it after step 2.

```abap
"! Tools of toolset TRAIN_##. SOURCE in ZAIB_TOOL = ORDER_LIMIT is local class LCL_ORDER_LIMIT.
CLASS zcl_aib_train_## DEFINITION PUBLIC INHERITING FROM zcl_aib_toolset FINAL CREATE PUBLIC.
  PROTECTED SECTION.
    METHODS create_tool REDEFINITION.
ENDCLASS.
CLASS zcl_aib_train_## IMPLEMENTATION.
  METHOD create_tool.
    CASE source.
      WHEN 'ORDER_LIMIT'.
        result = NEW lcl_order_limit( ).
    ENDCASE.
  ENDMETHOD.
ENDCLASS.
```

## 2. The local class of the tool

Paste this into the tab *Local Types* of the same class, then activate everything together.

```abap
"! SOURCE = ORDER_LIMIT
"! Adds up the open orders of a customer in one currency and compares the sum with a limit.
CLASS lcl_order_limit DEFINITION INHERITING FROM zcl_aib_tool FINAL.
  PROTECTED SECTION.
    METHODS define REDEFINITION.
    METHODS run REDEFINITION.
  PRIVATE SECTION.
    DATA:
      BEGIN OF input,
        sold_to_party TYPE zaib_demo_order-sold_to_party,
        currency      TYPE zaib_demo_order-currency,
        limit         TYPE p LENGTH 12 DECIMALS 3,
      END OF input,
      BEGIN OF output,
        open_amount TYPE p LENGTH 12 DECIMALS 3,
        order_count TYPE i,
        exceeded    TYPE abap_bool,
      END OF output.
ENDCLASS.
CLASS lcl_order_limit IMPLEMENTATION.
  METHOD define.
    result = VALUE #(
      activity = zif_aib_tool=>activity_read
      input    = REF #( input )
      output   = REF #( output )
      fields   = VALUE #(
        ( name = `INPUT-SOLD_TO_PARTY` text = `Number of the sold-to party` )
        ( name = `INPUT-CURRENCY`      text = `Only orders in this currency count` )
        ( name = `INPUT-LIMIT`         text = `Highest allowed total of the open orders` )
        ( name = `OUTPUT-OPEN_AMOUNT`  text = `Total of the open orders` )
        ( name = `OUTPUT-ORDER_COUNT`  text = `Number of open orders` )
        ( name = `OUTPUT-EXCEEDED`     text = `true: the total is higher than the limit` ) ) ).
  ENDMETHOD.

  METHOD run.
    DATA(customer) = |{ input-sold_to_party ALPHA = IN }|.
    " The view has an access control, so the user gets only orders of their sales organizations
    SELECT FROM ZC_AIB_DemoOrder
      FIELDS NetAmount
      WHERE SoldToParty = @customer AND Currency = @input-currency AND ProcessStatus <> 'C'
      INTO TABLE @DATA(orders).
    LOOP AT orders INTO DATA(order).
      output-open_amount = output-open_amount + order-NetAmount.
    ENDLOOP.
    output-order_count = lines( orders ).
    output-exceeded = xsdbool( output-open_amount > input-limit ).
  ENDMETHOD.
ENDCLASS.
```

What you need to know for your own tool:

- **Names:** the client sees `soldToParty` for `SOLD_TO_PARTY`.
- **Types:** text, `n`, `d`, integers, packed and decimal floating point numbers, `abap_bool`, and structures and standard tables of them. Lengths are checked before `RUN` is called. A date is `YYYY-MM-DD` for the client. Fields such as `EXCEEDED` must have the type `abap_bool`, otherwise the client gets a text. A text with a fixed length must not end with a space, use `string` for free text.
- **Input fields:** every field needs a text and is mandatory. With `optional = abap_true` it may be missing and is then initial. ``allowed = VALUE #( ( `A` ) ( `B` ) )`` restricts a text to these values. ``default = `30` `` fills a missing field, name the value in the text too. `min_length` is for texts, `min_entries` and `max_entries` are for tables. Everything else, such as value ranges, you check in `RUN`.
- **Output fields:** the client always gets all of them. With `optional = abap_true` a field is left out when it is initial, also a `0` or `abap_false`.
- **Fields in tables and structures:** write the path, for example `OUTPUT-ITEMS-PRICE`.
- **Texts:** the model reads them to fill the input and to understand the output. Write them for somebody who does not know your system.
- **Errors:** raise `ZCX_AIB_TOOL` with a text that the model may see. The text of every other exception goes only into `ZAIB_AUDIT`.
- **Authorizations:** the tool base checks whether the user may call the tool, not which data it returns. Read from views with access control, or check yourself.
- **Changing data:** set `activity_create`, `activity_change`, `activity_execute` (a business step such as a release) or `activity_delete` instead of `activity_read`. Never use `COMMIT` or `ROLLBACK`: the tool base saves after `RUN`, and only then the client hears of a success. If something exists only after the save, redefine `AFTER_SAVE` and fill the output there. The access point must allow writing tools, field `MAY_WRITE` in `ZAIB_ACCESS`.
- **Asking the person:** before a writing tool runs, the person in front of the client is asked if the client can do that. Without your help the question only shows the tool and its input. Redefine `DESCRIBE` to ask a better one, for example ``result = |Release order { input-order } over { amount } { currency }?|``. Only read there. The client shows the text as one plain paragraph, so name the one fact that matters first. `CONFIRMATION = 'M'` in `ZAIB_TOOL` makes the answer mandatory: recommended for deleting and for business steps such as a release. See [Confirmation before a change](https://github.com/abap-ai-bridge/ai-bridge-base#confirmation-before-a-change).
- **RAP business objects:** use the superclass `ZCL_AIB_RAP_TOOL` of ai-bridge-fiori, see [Writing tools on RAP business objects](https://github.com/abap-ai-bridge/ai-bridge-fiori#writing-tools-on-rap-business-objects). It turns the messages of the object into the answer for the client.

## 3. Register the tool

The maintenance app creates only view tools, so a class writes the row in `ZAIB_TOOL`. Here you see the assignment from above again. Create the class `ZCL_AIB_TRAIN_SETUP_##`, paste this, activate it and run it with F9:

```abap
CLASS zcl_aib_train_setup_## DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES if_oo_adt_classrun.
ENDCLASS.
CLASS zcl_aib_train_setup_## IMPLEMENTATION.
  METHOD if_oo_adt_classrun~main.
    DATA(tool) = VALUE zaib_tool(
      tool_name   = 'order_limit_##'
      toolset     = 'TRAIN_##'
      class_name  = 'ZCL_AIB_TRAIN_##'
      source      = 'ORDER_LIMIT'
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

The check creates the tool in the same way as a call. A wrong class name, an unknown `SOURCE`, a missing text or a typing error in `DEFINE` shows up here.

## 4. Call it

Add `ORDER_LIMIT_##` to the tools of object `ZAIB_TOOL` in your role and generate the profile. Reconnect with `/mcp` in Claude Code and ask: "Are the open orders of customer 17 in JPY above 100000? Use order_limit_##."

Expected with sales organization 2000: one open order, 120000 JPY, limit exceeded.

## One more tool

1. Write a local class `lcl_<name>` in the tab *Local Types*.
2. Add a `WHEN` to `CREATE_TOOL`.
3. Register a row with the same `CLASS_NAME` and the new `SOURCE`.

If the tools of a toolset share something, for example an API object, pass it to their constructors in `CREATE_TOOL`.

## If something does not work

| What you see | Cause |
| --- | --- |
| `SOURCE "..." has no line in CREATE_TOOL of the class.` | `SOURCE` in `ZAIB_TOOL` and the `WHEN` differ, or the `WHEN` is missing |
| `DEFINE has no text for ...` | An input field has no text |
| `DEFINE names ..., but this field does not exist.` | Typing error in the name of a field |
| `SOURCE is set, but the class does not use it.` | The global class does not inherit from `ZCL_AIB_TOOLSET` |
| `Class ... is missing or not a tool.` | `CLASS_NAME` is wrong, the class is not active, or it lies in another software component than the tool base, for example in `$TMP` |
| `Unknown tool` | The role does not contain the tool, or toolset or access point is not released |
| `Internal error, reference ...` | The tool raised another exception. Look up the reference in `ZAIB_AUDIT`, field `MESSAGE` has the real text |
