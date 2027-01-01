"! What the protocol core needs from a server. It knows neither tools nor authorizations.
INTERFACE zif_aib_mcp_server PUBLIC.
  CONSTANTS:
    BEGIN OF result_kind,
      ok      TYPE c LENGTH 1 VALUE 'S',
      error   TYPE c LENGTH 1 VALUE 'E', " tool error, returned to the model as isError
      unknown TYPE c LENGTH 1 VALUE 'U', " tool does not exist for this user
      question TYPE c LENGTH 1 VALUE 'Q', " nothing happened yet, a person must answer TEXT first
    END OF result_kind.
  TYPES:
    BEGIN OF ty_info,
      name    TYPE string,
      version TYPE string,
    END OF ty_info,
    BEGIN OF ty_client,
      name     TYPE string,
      version  TYPE string,
      trace_id TYPE string,
      can_ask  TYPE abap_bool, " can show a question to a person
    END OF ty_client,
    BEGIN OF ty_tool,
      name          TYPE string,
      description   TYPE string,
      input_schema  TYPE string,
      output_schema TYPE string,
      read_only     TYPE abap_bool,
      destructive   TYPE abap_bool, " may delete or change existing data
      log_edge      TYPE c LENGTH 1, " F full, S short, N none, initial: not set
    END OF ty_tool,
    tt_tool TYPE STANDARD TABLE OF ty_tool WITH DEFAULT KEY,
    BEGIN OF ty_result,
      kind TYPE c LENGTH 1,
      json TYPE string, " if ok: JSON object
      text TYPE string, " if error or question
      question_id TYPE string, " if question, comes back with the answer
    END OF ty_result,
    BEGIN OF ty_answer,
      question_id TYPE string,
      action      TYPE string, " accept, decline or cancel. Initial: no answer
    END OF ty_answer.
  METHODS get_info
    RETURNING VALUE(result) TYPE ty_info.
  "! Text for the model about the whole server, may be initial
  METHODS get_instructions
    IMPORTING client        TYPE ty_client
    RETURNING VALUE(result) TYPE string.
  METHODS list_tools
    IMPORTING client        TYPE ty_client
    RETURNING VALUE(result) TYPE tt_tool.
  METHODS call_tool
    IMPORTING client        TYPE ty_client
              name          TYPE string
              args_json     TYPE string
              answer        TYPE ty_answer OPTIONAL
    RETURNING VALUE(result) TYPE ty_result.
ENDINTERFACE.
