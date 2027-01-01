"! What the protocol core needs from a server. It knows neither tools nor authorizations.
INTERFACE zif_aib_mcp_server PUBLIC.
  CONSTANTS:
    BEGIN OF result_kind,
      ok      TYPE c LENGTH 1 VALUE 'S',
      error   TYPE c LENGTH 1 VALUE 'E', " tool error, returned to the model as isError
      unknown TYPE c LENGTH 1 VALUE 'U', " tool does not exist for this user
      question TYPE c LENGTH 1 VALUE 'Q', " nothing happened yet, a person must answer TEXT first
      approval TYPE c LENGTH 1 VALUE 'A', " the same, but the person answers on a page of this system
      task     TYPE c LENGTH 1 VALUE 'T', " goes on in the background, see TASK
    END OF result_kind.
  "! The page for an approval: <address of the server>/approve/<QUESTION_ID>
  CONSTANTS approval_segment TYPE string VALUE `approve`.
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
      can_wait TYPE abap_bool, " can ask for a result later
    END OF ty_client,
    BEGIN OF ty_tool,
      name          TYPE string,
      description   TYPE string,
      input_schema  TYPE string,
      output_schema TYPE string,
      read_only     TYPE abap_bool,
      destructive   TYPE abap_bool, " may delete or change existing data
      log_edge      TYPE c LENGTH 1, " F full, S short, N none, initial: not set
      page_uri      TYPE string, " page for READ_RESOURCE that shows the result in the chat (MCP Apps), may be initial
    END OF ty_tool,
    tt_tool TYPE STANDARD TABLE OF ty_tool WITH DEFAULT KEY,
    "! A call in the background
    BEGIN OF ty_task,
      id           TYPE string, " initial: does not exist for this user
      is_finished  TYPE abap_bool,
      is_cancelled TYPE abap_bool,
      created_at   TYPE timestamp,
      changed_at   TYPE timestamp,
      ttl_seconds  TYPE i,
    END OF ty_task,
    BEGIN OF ty_result,
      kind TYPE c LENGTH 1,
      json TYPE string, " if ok: JSON object
      text TYPE string, " if error, question or approval
      question_id TYPE string, " if question or approval, comes back with the answer
      task TYPE ty_task,
    END OF ty_result,
    BEGIN OF ty_answer,
      question_id TYPE string,
      action      TYPE string, " accept, decline or cancel. Initial: no answer
    END OF ty_answer,
    "! Instruction for the model with a single file
    BEGIN OF ty_skill,
      name        TYPE string,
      description TYPE string,
      uri         TYPE string, " of the file, for READ_RESOURCE
      text        TYPE string, " the file
      size        TYPE i,      " in bytes
      digest      TYPE string, " SHA-256, lower case
    END OF ty_skill,
    tt_skill TYPE STANDARD TABLE OF ty_skill WITH DEFAULT KEY,
    BEGIN OF ty_resource,
      mime_type TYPE string, " initial: does not exist for this user
      text      TYPE string,
    END OF ty_resource.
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
  "! @parameter result | kind TASK as long as it is not finished, otherwise as CALL_TOOL. TASK is filled in both cases.
  METHODS get_task DEFAULT IGNORE
    IMPORTING client        TYPE ty_client
              id            TYPE string
    RETURNING VALUE(result) TYPE ty_result.
  "! @parameter result | the task exists. It may go on nevertheless.
  METHODS cancel_task DEFAULT IGNORE
    IMPORTING client        TYPE ty_client
              id            TYPE string
    RETURNING VALUE(result) TYPE abap_bool.
  "! For clients that do not know skills they are offered as prompts
  METHODS list_skills DEFAULT IGNORE
    IMPORTING client        TYPE ty_client
    RETURNING VALUE(result) TYPE tt_skill.
  METHODS read_resource DEFAULT IGNORE
    IMPORTING client        TYPE ty_client
              uri           TYPE string
    RETURNING VALUE(result) TYPE ty_resource.
ENDINTERFACE.
