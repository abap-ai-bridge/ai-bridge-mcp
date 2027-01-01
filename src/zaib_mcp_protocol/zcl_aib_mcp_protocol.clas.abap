"! MCP protocol core: one HTTP request in, one HTTP response out. Stateless.
"! Version 2026-07-28, plus the minimum for clients using initialize (2025-11-25, 2025-06-18).
CLASS zcl_aib_mcp_protocol DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    CONSTANTS max_body_size TYPE i VALUE 262144.
    TYPES:
      BEGIN OF ty_request,
        http_method  TYPE string,
        origin       TYPE string,
        host         TYPE string,
        path         TYPE string, " of this server on the host, such as /sap/bc/http/sap/zaib_mcp/demo
        content_type TYPE string,
        version      TYPE string, " MCP-Protocol-Version
        mcp_method   TYPE string, " Mcp-Method
        mcp_name     TYPE string, " Mcp-Name, Base64 form already decoded
        body         TYPE xstring,
      END OF ty_request,
      BEGIN OF ty_response,
        status TYPE i,
        body   TYPE string, " initial = response without content
      END OF ty_response.
    METHODS constructor
      IMPORTING server TYPE REF TO zif_aib_mcp_server.
    METHODS handle
      IMPORTING request       TYPE ty_request
      RETURNING VALUE(result) TYPE ty_response.
  PRIVATE SECTION.
    CONSTANTS:
      version_modern          TYPE string VALUE `2026-07-28`,
      version_legacy_new      TYPE string VALUE `2025-11-25`,
      version_legacy_old      TYPE string VALUE `2025-06-18`,
      supported_versions_json TYPE string VALUE `["2026-07-28","2025-11-25","2025-06-18"]`,
      meta_prefix             TYPE string VALUE `io.modelcontextprotocol/`,
      "! Key of the only question in a result, the answer comes back under the same key
      question_key            TYPE string VALUE `confirm`,
      "! How often a client asks for a call in the background
      poll_ms                 TYPE string VALUE `5000`,
      ttl_list_ms             TYPE string VALUE `60000`,
      ttl_info_ms             TYPE string VALUE `3600000`.
    CONSTANTS:
      BEGIN OF error_code,
        parse       TYPE i VALUE -32700,
        request     TYPE i VALUE -32600,
        method      TYPE i VALUE -32601,
        params      TYPE i VALUE -32602,
        header      TYPE i VALUE -32020,
        unsupported TYPE i VALUE -32022,
      END OF error_code.
    DATA server TYPE REF TO zif_aib_mcp_server.
    " Set per request
    DATA json TYPE REF TO zcl_aib_json.
    DATA request_id TYPE string.
    DATA is_modern TYPE abap_bool.
    DATA params_id TYPE i.
    DATA client TYPE zif_aib_mcp_server=>ty_client.
    DATA can_open_links TYPE abap_bool.
    DATA address TYPE string.

    METHODS dispatch
      IMPORTING request       TYPE ty_request
                rpc_method    TYPE string
      RETURNING VALUE(result) TYPE ty_response.
    "! Mandatory data of version 2026-07-28. An initial response means: valid.
    METHODS check_modern
      IMPORTING request       TYPE ty_request
                rpc_method    TYPE string
      RETURNING VALUE(result) TYPE ty_response.
    METHODS initialize
      RETURNING VALUE(result) TYPE ty_response.
    METHODS discover
      RETURNING VALUE(result) TYPE ty_response.
    METHODS tools_list
      RETURNING VALUE(result) TYPE ty_response.
    METHODS tools_call
      RETURNING VALUE(result) TYPE ty_response.
    METHODS tasks_get
      RETURNING VALUE(result) TYPE ty_response.
    METHODS tasks_cancel
      RETURNING VALUE(result) TYPE ty_response.
    "! The client answers a question of a running call. Ours are all asked before the call goes into the background.
    METHODS tasks_update
      RETURNING VALUE(result) TYPE ty_response.
    METHODS task_members
      IMPORTING task          TYPE zif_aib_mcp_server=>ty_task
      RETURNING VALUE(result) TYPE string.
    "! Result of a tool, as an answer to the call or inside of a task
    METHODS content_members
      IMPORTING tool_result   TYPE zif_aib_mcp_server=>ty_result
      RETURNING VALUE(result) TYPE string.
    METHODS iso_time
      IMPORTING timestamp     TYPE timestamp
      RETURNING VALUE(result) TYPE string.
    METHODS skills_list
      RETURNING VALUE(result) TYPE ty_response.
    METHODS skills_get
      RETURNING VALUE(result) TYPE ty_response.
    METHODS resources_read
      RETURNING VALUE(result) TYPE ty_response.
    "! Skills for clients that do not know them: the person chooses one, the client sends its text to the model
    METHODS prompts_list
      RETURNING VALUE(result) TYPE ty_response.
    METHODS prompts_get
      RETURNING VALUE(result) TYPE ty_response.
    "! Member of a skill in a list, for SKILLS_LIST and SKILLS_GET
    METHODS skill_json
      IMPORTING skill         TYPE zif_aib_mcp_server=>ty_skill
      RETURNING VALUE(result) TYPE string.
    "! Value of a parameter if it is a text, otherwise initial
    METHODS text_param
      IMPORTING name          TYPE string
      RETURNING VALUE(result) TYPE string.
    METHODS has_extension
      IMPORTING name          TYPE string
      RETURNING VALUE(result) TYPE abap_bool.
    "! Old clients do not say what they can do in every call. They ignore what they do not know.
    METHODS can_show_pages
      RETURNING VALUE(result) TYPE abap_bool.
    "! Members for caching, only in the version that knows them
    METHODS cache_members
      IMPORTING ttl_ms        TYPE string
      RETURNING VALUE(result) TYPE string.
    "! The client shows a question in a form. A client that names no mode knows forms.
    METHODS can_ask
      IMPORTING meta_id       TYPE i
      RETURNING VALUE(result) TYPE abap_bool.
    "! Clients that open a link for the person announce it
    METHODS can_open
      IMPORTING meta_id       TYPE i
      RETURNING VALUE(result) TYPE abap_bool.
    "! The answer of the person, if this call repeats an earlier one
    METHODS read_answer
      RETURNING VALUE(result) TYPE zif_aib_mcp_server=>ty_answer.
    "! The form has no fields, the person only agrees or not
    METHODS question_response
      IMPORTING question      TYPE zif_aib_mcp_server=>ty_result
      RETURNING VALUE(result) TYPE ty_response.
    "! The person answers on a page. Until then the call can be repeated, every client can do that.
    METHODS approval_response
      IMPORTING approval      TYPE zif_aib_mcp_server=>ty_result
                answer        TYPE zif_aib_mcp_server=>ty_answer
      RETURNING VALUE(result) TYPE ty_response.
    METHODS success_response
      IMPORTING members       TYPE string
                result_type   TYPE string DEFAULT `complete`
      RETURNING VALUE(result) TYPE ty_response.
    METHODS error_response
      IMPORTING status        TYPE i DEFAULT 400
                code          TYPE i
                message       TYPE string
                details       TYPE string OPTIONAL
      RETURNING VALUE(result) TYPE ty_response.
    METHODS server_info
      RETURNING VALUE(result) TYPE string.
    "! Member with leading comma, initial without a text
    METHODS instructions_member
      RETURNING VALUE(result) TYPE string.
    METHODS origin_ok
      IMPORTING request       TYPE ty_request
      RETURNING VALUE(result) TYPE abap_bool.
ENDCLASS.
CLASS zcl_aib_mcp_protocol IMPLEMENTATION.
  METHOD constructor.
    me->server = server.
  ENDMETHOD.

  METHOD handle.
    DATA json_error TYPE REF TO zcx_aib_json.
    CLEAR: json, request_id, is_modern, params_id, client, can_open_links, address.
    IF request-host IS NOT INITIAL AND request-path IS NOT INITIAL.
      address = |https://{ request-host }{ request-path }|.
    ENDIF.

    IF origin_ok( request ) = abap_false.
      result-status = 403.
      RETURN.
    ENDIF.
    IF request-http_method <> `POST`.
      result-status = 405.
      RETURN.
    ENDIF.
    IF to_lower( request-content_type ) NP `application/json*`.
      result-status = 415. " blocks simple form requests from other sites
      RETURN.
    ENDIF.
    IF xstrlen( request-body ) > max_body_size.
      result-status = 413.
      RETURN.
    ENDIF.

    TRY.
        json = zcl_aib_json=>parse( request-body ).
      CATCH zcx_aib_json INTO json_error.
        result = error_response( code = error_code-parse message = |Parse error: { json_error->get_text( ) }| ).
        RETURN.
    ENDTRY.

    DATA(id_node) = json->child( name = `id` ).
    IF id_node-kind = zcl_aib_json=>node_kind-str
        OR ( id_node-kind = zcl_aib_json=>node_kind-num AND id_node-value CO `-0123456789` ).
      request_id = json->to_json( id_node-id ).
    ELSEIF id_node-id <> 0.
      result = error_response( code = error_code-request message = `Invalid request: id must be a string or an integer` ).
      RETURN.
    ENDIF.
    DATA(method_node) = json->child( name = `method` ).
    DATA(jsonrpc_node) = json->child( name = `jsonrpc` ).
    IF jsonrpc_node-value <> `2.0` OR method_node-kind <> zcl_aib_json=>node_kind-str OR method_node-value IS INITIAL.
      result = error_response( code = error_code-request message = `Invalid request` ).
      RETURN.
    ENDIF.
    IF id_node-id = 0.
      result-status = 202. " notification: accept, do nothing
      RETURN.
    ENDIF.
    DATA(params_node) = json->child( name = `params` ).
    IF params_node-id <> 0 AND params_node-kind <> zcl_aib_json=>node_kind-object.
      result = error_response( code = error_code-params message = `Invalid params: object expected` ).
      RETURN.
    ENDIF.
    params_id = params_node-id.
    result = dispatch( request = request rpc_method = method_node-value ).
  ENDMETHOD.

  METHOD dispatch.
    DATA meta_node TYPE zcl_aib_json=>ty_node.
    DATA client_node TYPE zcl_aib_json=>ty_node.
    IF params_id <> 0.
      meta_node = json->child( parent_id = params_id name = `_meta` ).
    ENDIF.

    " Old clients: initialize, then only the version header and no modern _meta
    IF rpc_method = `initialize`.
      result = initialize( ).
      RETURN.
    ENDIF.
    IF ( request-version = version_legacy_new OR request-version = version_legacy_old )
        AND ( meta_node-id = 0
           OR json->child( parent_id = meta_node-id name = meta_prefix && `protocolVersion` )-id = 0 ).
      is_modern = abap_false.
    ELSE.
      is_modern = abap_true.
      result = check_modern( request = request rpc_method = rpc_method ).
      IF result IS NOT INITIAL.
        RETURN.
      ENDIF.
    ENDIF.

    IF meta_node-id <> 0.
      client_node = json->child( parent_id = meta_node-id name = meta_prefix && `clientInfo` ).
      IF client_node-id <> 0.
        client-name    = json->child( parent_id = client_node-id name = `name` )-value.
        client-version = json->child( parent_id = client_node-id name = `version` )-value.
      ENDIF.
      client-trace_id = json->child( parent_id = meta_node-id name = `traceparent` )-value.
    ENDIF.

    IF is_modern = abap_true.
      client-can_ask = can_ask( meta_node-id ). " the minimum for old clients has no questions
      can_open_links = can_open( meta_node-id ).
      client-can_wait = has_extension( `tasks` ).
    ENDIF.

    CASE rpc_method.
      WHEN `tools/list`.
        result = tools_list( ).
      WHEN `tools/call`.
        result = tools_call( ).
      WHEN `server/discover`.
        result = discover( ).
      WHEN `tasks/get`.
        result = tasks_get( ).
      WHEN `tasks/cancel`.
        result = tasks_cancel( ).
      WHEN `tasks/update`.
        result = tasks_update( ).
      WHEN `skills/list`.
        result = skills_list( ).
      WHEN `skills/get`.
        result = skills_get( ).
      WHEN `resources/read`.
        result = resources_read( ).
      WHEN `resources/list`.
        " Skills have their own list, and pages are named at the tools
        result = success_response( `"resources":[]` && cache_members( ttl_info_ms ) ).
      WHEN `resources/templates/list`.
        result = success_response( `"resourceTemplates":[]` && cache_members( ttl_info_ms ) ).
      WHEN `prompts/list`.
        IF is_modern = abap_false.
          result = prompts_list( ).
        ENDIF.
      WHEN `prompts/get`.
        IF is_modern = abap_false.
          result = prompts_get( ).
        ENDIF.
      WHEN `ping`.
        IF is_modern = abap_false.
          result = success_response( `` ).
        ENDIF.
    ENDCASE.
    IF result IS INITIAL.
      result = error_response( status = 404 code = error_code-method message = `Method not found` ).
    ENDIF.
  ENDMETHOD.

  METHOD check_modern.
    DATA name_member TYPE string.
    DATA name TYPE string.
    DATA meta_node TYPE zcl_aib_json=>ty_node.
    DATA version_node TYPE zcl_aib_json=>ty_node.
    DATA capabilities_node TYPE zcl_aib_json=>ty_node.

    IF request-version IS INITIAL.
      result = error_response( code    = error_code-header
                               message = `Header mismatch: MCP-Protocol-Version is missing, supported: `
                                    && supported_versions_json ).
      RETURN.
    ENDIF.
    IF params_id <> 0.
      meta_node = json->child( parent_id = params_id name = `_meta` ).
    ENDIF.
    IF meta_node-id <> 0.
      version_node = json->child( parent_id = meta_node-id name = meta_prefix && `protocolVersion` ).
      capabilities_node = json->child( parent_id = meta_node-id name = meta_prefix && `clientCapabilities` ).
    ENDIF.
    " Unknown version first: its _meta may look different
    IF request-version <> version_modern
        AND ( version_node-id = 0 OR version_node-value = request-version ).
      result = error_response( code    = error_code-unsupported
                               message = `Unsupported protocol version`
                               details = |\{"supported":{ supported_versions_json },"requested":|
                                     && zcl_aib_json=>quote( request-version ) && `}` ).
      RETURN.
    ENDIF.
    IF version_node-kind <> zcl_aib_json=>node_kind-str OR capabilities_node-kind <> zcl_aib_json=>node_kind-object.
      result = error_response( code    = error_code-params
                               message = `Invalid params: _meta needs protocolVersion and clientCapabilities` ).
      RETURN.
    ENDIF.
    IF version_node-value <> request-version.
      result = error_response( code    = error_code-header
                               message = `Header mismatch: MCP-Protocol-Version does not match the body` ).
      RETURN.
    ENDIF.
    IF request-mcp_method <> rpc_method.
      result = error_response( code    = error_code-header
                               message = `Header mismatch: Mcp-Method is missing or does not match the body` ).
      RETURN.
    ENDIF.
    CASE rpc_method.
      WHEN `tools/call`.
        name_member = `name`.
      WHEN `resources/read`.
        name_member = `uri`.
      WHEN `tasks/get` OR `tasks/update` OR `tasks/cancel`.
        name_member = `taskId`.
    ENDCASE.
    IF name_member IS NOT INITIAL.
      name = json->child( parent_id = params_id name = name_member )-value.
      IF request-mcp_name IS INITIAL OR request-mcp_name <> name.
        result = error_response( code    = error_code-header
                                 message = `Header mismatch: Mcp-Name is missing or does not match the body` ).
      ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD initialize.
    DATA version TYPE string.
    is_modern = abap_false.
    version = version_legacy_new.
    IF params_id <> 0
        AND json->child( parent_id = params_id name = `protocolVersion` )-value = version_legacy_old.
      version = version_legacy_old.
    ENDIF.
    result = success_response( |"protocolVersion":"{ version }","capabilities":|
                       && |\{"tools":\{\},"prompts":\{\},"resources":\{\}\},|
                       && |"serverInfo":{ server_info( ) }| && instructions_member( ) ).
  ENDMETHOD.

  METHOD discover.
    result = success_response( |"supportedVersions":{ supported_versions_json },"capabilities":\{"tools":\{\},|
                       && |"resources":\{\},"extensions":\{"{ meta_prefix }skills":\{\},"{ meta_prefix }tasks":\{\}\}\},|
                       && |"ttlMs":{ ttl_info_ms },"cacheScope":"private"| && instructions_member( ) ).
  ENDMETHOD.

  METHOD tools_list.
    DATA parts TYPE STANDARD TABLE OF string WITH DEFAULT KEY.
    DATA tool_json TYPE string.
    DATA meta TYPE string.
    IF params_id <> 0 AND json->child( parent_id = params_id name = `cursor` )-id <> 0.
      result = error_response( status = 200 code = error_code-params message = `Invalid cursor` ).
      RETURN. " there is only one page
    ENDIF.
    LOOP AT server->list_tools( client ) INTO DATA(tool).
      tool_json = `{"name":` && zcl_aib_json=>quote( tool-name )
             && `,"description":` && zcl_aib_json=>quote( tool-description )
             && `,"inputSchema":` && tool-input_schema.
      IF tool-output_schema IS NOT INITIAL.
        tool_json = tool_json && `,"outputSchema":` && tool-output_schema.
      ENDIF.
      IF tool-read_only = abap_true.
        tool_json = tool_json && `,"annotations":{"readOnlyHint":true}`.
      ELSEIF tool-destructive = abap_true.
        tool_json = tool_json && `,"annotations":{"readOnlyHint":false,"destructiveHint":true}`.
      ELSE.
        " Without the hint a client has to assume the worst
        tool_json = tool_json && `,"annotations":{"readOnlyHint":false,"destructiveHint":false}`.
      ENDIF.
      " For an MCP server in front of SAP: how much it writes into its own log. Other clients ignore it.
      CLEAR meta.
      CASE tool-log_edge.
        WHEN 'F'.
          meta = `"io.github.abap-ai-bridge/log":"full"`.
        WHEN 'S'.
          meta = `"io.github.abap-ai-bridge/log":"short"`.
        WHEN 'N'.
          meta = `"io.github.abap-ai-bridge/log":"none"`.
      ENDCASE.
      IF tool-page_uri IS NOT INITIAL AND can_show_pages( ) = abap_true.
        IF meta IS NOT INITIAL.
          meta = meta && `,`.
        ENDIF.
        meta = meta && `"ui":{"resourceUri":` && zcl_aib_json=>quote( tool-page_uri ) && `}`.
      ENDIF.
      IF meta IS NOT INITIAL.
        tool_json = tool_json && `,"_meta":{` && meta && `}`.
      ENDIF.
      tool_json = tool_json && `}`.
      APPEND tool_json TO parts.
    ENDLOOP.
    " private: the list depends on the user and must not be shared
    result = success_response( `"tools":[` && concat_lines_of( table = parts sep = `,` )
                       && |],"ttlMs":{ ttl_list_ms },"cacheScope":"private"| ).
  ENDMETHOD.

  METHOD tools_call.
    DATA name_node TYPE zcl_aib_json=>ty_node.
    DATA args_node TYPE zcl_aib_json=>ty_node.
    DATA tool_result TYPE zif_aib_mcp_server=>ty_result.
    DATA answer TYPE zif_aib_mcp_server=>ty_answer.
    DATA args_json TYPE string.
    IF params_id <> 0.
      name_node = json->child( parent_id = params_id name = `name` ).
      args_node = json->child( parent_id = params_id name = `arguments` ).
    ENDIF.
    IF name_node-kind <> zcl_aib_json=>node_kind-str OR name_node-value IS INITIAL.
      result = error_response( status = 200 code = error_code-params
                               message = `Invalid params for tools/call: 'name' is missing` ).
      RETURN.
    ENDIF.
    IF args_node-id = 0.
      args_json = `{}`.
    ELSEIF args_node-kind <> zcl_aib_json=>node_kind-object.
      result = error_response( status = 200 code = error_code-params
                               message = `Invalid params for tools/call: 'arguments' must be an object` ).
      RETURN.
    ELSE.
      args_json = json->to_json( args_node-id ).
    ENDIF.
    answer = read_answer( ).
    tool_result = server->call_tool( client    = client
                                     name      = name_node-value
                                     args_json = args_json
                                     answer    = answer ).
    CASE tool_result-kind.
      WHEN zif_aib_mcp_server=>result_kind-task.
        result = success_response( result_type = `task` members = task_members( tool_result-task ) ).
      WHEN zif_aib_mcp_server=>result_kind-question.
        result = question_response( tool_result ).
      WHEN zif_aib_mcp_server=>result_kind-approval.
        result = approval_response( approval = tool_result answer = answer ).
      WHEN zif_aib_mcp_server=>result_kind-unknown.
        result = error_response( status = 200 code = error_code-params
                                 message = `Unknown tool: ` && name_node-value ).
      WHEN OTHERS.
        result = success_response( content_members( tool_result ) ).
    ENDCASE.
  ENDMETHOD.

  METHOD content_members.
    IF tool_result-kind = zif_aib_mcp_server=>result_kind-ok.
      result = `"content":[{"type":"text","text":` && zcl_aib_json=>quote( tool_result-json )
            && `}],"structuredContent":` && tool_result-json && `,"isError":false`.
    ELSE.
      result = `"content":[{"type":"text","text":` && zcl_aib_json=>quote( tool_result-text ) && `}],"isError":true`.
    ENDIF.
  ENDMETHOD.

  METHOD tasks_get.
    DATA(found) = server->get_task( client = client id = text_param( `taskId` ) ).
    IF found-task-id IS INITIAL.
      result = error_response( status = 200 code = error_code-params message = `Unknown task` ).
      RETURN.
    ENDIF.
    DATA(members) = task_members( found-task ).
    IF found-task-is_finished = abap_true.
      IF found-kind = zif_aib_mcp_server=>result_kind-unknown.
        " Locked or not allowed any more when the call began
        found-text = `The tool was not available any more, nothing was done.`.
      ENDIF.
      members = members && `,"result":{` && content_members( found ) && `}`.
    ENDIF.
    result = success_response( members ).
  ENDMETHOD.

  METHOD tasks_cancel.
    IF server->cancel_task( client = client id = text_param( `taskId` ) ) = abap_true.
      result = success_response( `` ).
    ELSE.
      result = error_response( status = 200 code = error_code-params message = `Unknown task` ).
    ENDIF.
  ENDMETHOD.

  METHOD tasks_update.
    DATA(found) = server->get_task( client = client id = text_param( `taskId` ) ).
    IF found-task-id IS NOT INITIAL.
      result = success_response( `` ).
    ELSE.
      result = error_response( status = 200 code = error_code-params message = `Unknown task` ).
    ENDIF.
  ENDMETHOD.

  METHOD task_members.
    DATA status TYPE string.
    IF task-is_finished = abap_true.
      status = `completed`.
    ELSEIF task-is_cancelled = abap_true.
      status = `cancelled`.
    ELSE.
      status = `working`.
    ENDIF.
    result = `"taskId":` && zcl_aib_json=>quote( task-id )
          && |,"status":"{ status }","createdAt":"{ iso_time( task-created_at ) }",|
          && |"lastUpdatedAt":"{ iso_time( task-changed_at ) }","ttlMs":{ task-ttl_seconds }000,"pollIntervalMs":{ poll_ms }|.
  ENDMETHOD.

  METHOD iso_time.
    DATA digits TYPE c LENGTH 14.
    digits = |{ timestamp }|.
    result = |{ digits(4) }-{ digits+4(2) }-{ digits+6(2) }T{ digits+8(2) }:{ digits+10(2) }:{ digits+12(2) }Z|.
  ENDMETHOD.

  METHOD skills_list.
    DATA parts TYPE STANDARD TABLE OF string WITH DEFAULT KEY.
    DATA part TYPE string.
    LOOP AT server->list_skills( client ) INTO DATA(skill).
      part = skill_json( skill ).
      APPEND part TO parts.
    ENDLOOP.
    result = success_response( `"skills":[` && concat_lines_of( table = parts sep = `,` ) && `]`
                            && cache_members( ttl_list_ms ) ).
  ENDMETHOD.

  METHOD skills_get.
    READ TABLE server->list_skills( client ) WITH KEY uri = text_param( `uri` ) INTO DATA(skill).
    IF sy-subrc <> 0.
      result = error_response( status = 200 code = error_code-params message = `Unknown skill` ).
      RETURN.
    ENDIF.
    result = success_response( `"skill":` && skill_json( skill ) && cache_members( ttl_list_ms ) ).
  ENDMETHOD.

  METHOD skill_json.
    DATA uri_json TYPE string.
    uri_json = zcl_aib_json=>quote( skill-uri ).
    result = |\{"uri":{ uri_json },"frontmatter":\{"name":| && zcl_aib_json=>quote( skill-name )
          && `,"description":` && zcl_aib_json=>quote( skill-description )
          && |\},"resources":[\{"uri":{ uri_json },"digest":"sha256:{ skill-digest }","size":{ skill-size }\}]\}|.
  ENDMETHOD.

  METHOD resources_read.
    DATA uri TYPE string.
    DATA meta TYPE string.
    uri = text_param( `uri` ).
    DATA(resource) = server->read_resource( client = client uri = uri ).
    IF uri IS INITIAL OR resource-mime_type IS INITIAL.
      result = error_response( status = 200 code = error_code-params message = `Unknown resource` ).
      RETURN.
    ENDIF.
    IF resource-mime_type CP `*;profile=mcp-app`.
      meta = `,"_meta":{"ui":{"prefersBorder":true}}`.
    ENDIF.
    result = success_response( `"contents":[{"uri":` && zcl_aib_json=>quote( uri )
                            && `,"mimeType":` && zcl_aib_json=>quote( resource-mime_type )
                            && `,"text":` && zcl_aib_json=>quote( resource-text ) && meta && `}]`
                            && cache_members( ttl_list_ms ) ).
  ENDMETHOD.

  METHOD prompts_list.
    DATA parts TYPE STANDARD TABLE OF string WITH DEFAULT KEY.
    DATA part TYPE string.
    LOOP AT server->list_skills( client ) INTO DATA(skill).
      part = `{"name":` && zcl_aib_json=>quote( skill-name )
          && `,"description":` && zcl_aib_json=>quote( skill-description ) && `}`.
      APPEND part TO parts.
    ENDLOOP.
    result = success_response( `"prompts":[` && concat_lines_of( table = parts sep = `,` ) && `]` ).
  ENDMETHOD.

  METHOD prompts_get.
    READ TABLE server->list_skills( client ) WITH KEY name = text_param( `name` ) INTO DATA(skill).
    IF sy-subrc <> 0.
      result = error_response( status = 200 code = error_code-params message = `Unknown prompt` ).
      RETURN.
    ENDIF.
    result = success_response( `"description":` && zcl_aib_json=>quote( skill-description )
                            && `,"messages":[{"role":"user","content":{"type":"text","text":`
                            && zcl_aib_json=>quote( skill-text ) && `}}]` ).
  ENDMETHOD.

  METHOD text_param.
    DATA node TYPE zcl_aib_json=>ty_node.
    IF params_id = 0.
      RETURN.
    ENDIF.
    node = json->child( parent_id = params_id name = name ).
    IF node-kind = zcl_aib_json=>node_kind-str.
      result = node-value.
    ENDIF.
  ENDMETHOD.

  METHOD has_extension.
    DATA node TYPE zcl_aib_json=>ty_node.
    node = json->child( parent_id = params_id name = `_meta` ).
    node = json->child( parent_id = node-id name = meta_prefix && `clientCapabilities` ).
    node = json->child( parent_id = node-id name = `extensions` ).
    IF node-id = 0.
      RETURN. " a search below 0 would start at the top
    ENDIF.
    result = boolc( json->child( parent_id = node-id name = meta_prefix && name )-id <> 0 ).
  ENDMETHOD.

  METHOD can_show_pages.
    IF is_modern = abap_false.
      result = abap_true.
      RETURN.
    ENDIF.
    result = has_extension( `ui` ).
  ENDMETHOD.

  METHOD cache_members.
    " private: what a user gets depends on their authorizations
    IF is_modern = abap_true.
      result = |,"ttlMs":{ ttl_ms },"cacheScope":"private"|.
    ENDIF.
  ENDMETHOD.

  METHOD can_ask.
    DATA node TYPE zcl_aib_json=>ty_node.
    node = json->child( parent_id = meta_id name = meta_prefix && `clientCapabilities` ).
    IF node-kind <> zcl_aib_json=>node_kind-object.
      RETURN.
    ENDIF.
    node = json->child( parent_id = node-id name = `elicitation` ).
    IF node-kind <> zcl_aib_json=>node_kind-object.
      RETURN.
    ENDIF.
    result = boolc( json->child( parent_id = node-id name = `form` )-id <> 0
                 OR json->child( parent_id = node-id name = `url` )-id = 0 ).
  ENDMETHOD.

  METHOD can_open.
    DATA node TYPE zcl_aib_json=>ty_node.
    node = json->child( parent_id = meta_id name = meta_prefix && `clientCapabilities` ).
    IF node-kind = zcl_aib_json=>node_kind-object.
      node = json->child( parent_id = node-id name = `elicitation` ).
    ENDIF.
    IF node-kind = zcl_aib_json=>node_kind-object.
      result = boolc( json->child( parent_id = node-id name = `url` )-id <> 0 ).
    ENDIF.
  ENDMETHOD.

  METHOD read_answer.
    DATA state_node TYPE zcl_aib_json=>ty_node.
    DATA node TYPE zcl_aib_json=>ty_node.
    IF client-can_ask = abap_false AND can_open_links = abap_false.
      RETURN.
    ENDIF.
    state_node = json->child( parent_id = params_id name = `requestState` ).
    node = json->child( parent_id = params_id name = `inputResponses` ).
    IF state_node-kind <> zcl_aib_json=>node_kind-str OR node-kind <> zcl_aib_json=>node_kind-object.
      RETURN.
    ENDIF.
    node = json->child( parent_id = node-id name = question_key ).
    IF node-kind <> zcl_aib_json=>node_kind-object.
      RETURN.
    ENDIF.
    result-question_id = state_node-value.
    result-action      = json->child( parent_id = node-id name = `action` )-value.
  ENDMETHOD.

  METHOD question_response.
    result = success_response(
      result_type = `input_required`
      members     = |"inputRequests":\{"{ question_key }":\{"method":"elicitation/create","params":\{"mode":"form","message":|
                 && zcl_aib_json=>quote( question-text )
                 && `,"requestedSchema":{"type":"object","properties":{}}}}},"requestState":`
                 && zcl_aib_json=>quote( question-question_id ) ).
  ENDMETHOD.

  METHOD approval_response.
    DATA url TYPE string.
    DATA text TYPE string.
    IF address IS INITIAL.
      text = `Nothing was changed. A person must approve this in SAP, but the HTTP service does not offer the page for it.`.
    ELSE.
      url = |{ address }/{ zif_aib_mcp_server=>approval_segment }/{ approval-question_id }|.
      " ACCEPT only says that the person has opened the page. If they have not answered yet, another link would be a loop.
      IF can_open_links = abap_true AND answer-action <> `accept`.
        result = success_response(
          result_type = `input_required`
          members     = |"inputRequests":\{"{ question_key }":\{"method":"elicitation/create","params":\{"mode":"url","message":|
                     && zcl_aib_json=>quote( approval-text ) && `,"url":` && zcl_aib_json=>quote( url )
                     && `}}},"requestState":` && zcl_aib_json=>quote( approval-question_id ) ).
        RETURN.
      ENDIF.
      text = |Nothing was changed yet, the person must approve it in SAP first. Show them this link: { url } |
          && |When they say that they have approved it, call the tool again with exactly the same input. |
          && |It is about: { approval-text }|.
    ENDIF.
    result = success_response( `"content":[{"type":"text","text":` && zcl_aib_json=>quote( text ) && `}],"isError":true` ).
  ENDMETHOD.

  METHOD success_response.
    DATA all_members TYPE string.
    all_members = members.
    IF is_modern = abap_true.
      IF members IS NOT INITIAL.
        all_members = `,` && members.
      ENDIF.
      all_members = |"resultType":"{ result_type }"{ all_members },"_meta":\{"{ meta_prefix }serverInfo":{ server_info( ) }\}|.
    ENDIF.
    result-status = 200.
    result-body = |\{"jsonrpc":"2.0","id":{ request_id },"result":\{{ all_members }\}\}|.
  ENDMETHOD.

  METHOD error_response.
    DATA id_member TYPE string.
    DATA data_member TYPE string.
    IF request_id IS NOT INITIAL.
      id_member = |"id":{ request_id },|.
    ENDIF.
    IF details IS NOT INITIAL.
      data_member = `,"data":` && details.
    ENDIF.
    result-status = status.
    result-body = |\{"jsonrpc":"2.0",{ id_member }"error":\{"code":{ code },"message":|
                    && zcl_aib_json=>quote( message ) && data_member && `}}`.
  ENDMETHOD.

  METHOD server_info.
    DATA(info) = server->get_info( ).
    result = `{"name":` && zcl_aib_json=>quote( info-name )
           && `,"version":` && zcl_aib_json=>quote( info-version ) && `}`.
  ENDMETHOD.

  METHOD instructions_member.
    DATA(instructions) = server->get_instructions( client ).
    IF instructions IS NOT INITIAL.
      result = `,"instructions":` && zcl_aib_json=>quote( instructions ).
    ENDIF.
  ENDMETHOD.

  METHOD origin_ok.
    " No origin: not a browser. Otherwise only the same address.
    IF request-origin IS INITIAL.
      result = abap_true.
      RETURN.
    ENDIF.
    DATA(origin) = to_lower( request-origin ).
    DATA(host) = to_lower( request-host ).
    IF host IS NOT INITIAL
        AND ( origin = `https://` && host OR origin = `http://` && host ).
      result = abap_true.
    ENDIF.
  ENDMETHOD.
ENDCLASS.
