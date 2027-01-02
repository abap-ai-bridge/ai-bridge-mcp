CLASS ltd_server DEFINITION FOR TESTING.
  PUBLIC SECTION.
    INTERFACES zif_aib_mcp_server.
    DATA args TYPE string.
    DATA instructions TYPE string.
    DATA read_only TYPE abap_bool VALUE abap_true.
    DATA destructive TYPE abap_bool.
    DATA log_edge TYPE zif_aib_mcp_server=>ty_tool-log_edge.
    DATA client TYPE zif_aib_mcp_server=>ty_client.
    DATA answer TYPE zif_aib_mcp_server=>ty_answer.
    DATA page_uri TYPE string.
    DATA task TYPE zif_aib_mcp_server=>ty_task.
    DATA task_kind TYPE c LENGTH 1.
ENDCLASS.
CLASS ltd_server IMPLEMENTATION.
  METHOD zif_aib_mcp_server~get_info.
    result = VALUE #( name = `test` version = `1` ).
  ENDMETHOD.
  METHOD zif_aib_mcp_server~get_instructions.
    result = instructions.
  ENDMETHOD.
  METHOD zif_aib_mcp_server~list_tools.
    result = VALUE #( ( name = `t` description = `d` input_schema = `{"type":"object"}`
                        read_only = read_only destructive = destructive log_edge = log_edge page_uri = page_uri ) ).
  ENDMETHOD.
  METHOD zif_aib_mcp_server~list_skills.
    result = VALUE #( ( name = `check-orders` description = `Find "late" orders` uri = `skill://check-orders/SKILL.md`
                        text = `# Steps` size = 7 digest = `ab12` ) ).
  ENDMETHOD.
  METHOD zif_aib_mcp_server~read_resource.
    result = SWITCH #( uri
      WHEN `skill://check-orders/SKILL.md` THEN VALUE #( mime_type = `text/markdown` text = `# Steps` )
      WHEN `ui://t` THEN VALUE #( mime_type = `text/html;profile=mcp-app` text = `<p>` ) ).
  ENDMETHOD.
  METHOD zif_aib_mcp_server~get_task.
    IF id = task-id.
      result = VALUE #( kind = task_kind json = `{"n":1}` text = `broken` task = task ).
    ENDIF.
  ENDMETHOD.
  METHOD zif_aib_mcp_server~cancel_task.
    result = boolc( id = task-id ).
  ENDMETHOD.
  METHOD zif_aib_mcp_server~call_tool.
    args = args_json.
    me->client = client.
    me->answer = answer.
    result = SWITCH #( name
      WHEN `t` THEN VALUE #( kind = zif_aib_mcp_server=>result_kind-ok json = `{"n":1}` )
      WHEN `q` THEN VALUE #( kind = zif_aib_mcp_server=>result_kind-question text = `Delete "4711"?` question_id = `Q1` )
      WHEN `l` THEN VALUE #( kind = zif_aib_mcp_server=>result_kind-task task = task )
      WHEN `a` THEN VALUE #( kind = zif_aib_mcp_server=>result_kind-approval text = `Delete "4711"?` question_id = `Q1` )
      WHEN `e` THEN VALUE #( kind = zif_aib_mcp_server=>result_kind-error text = `broken` )
      ELSE VALUE #( kind = zif_aib_mcp_server=>result_kind-unknown ) ).
  ENDMETHOD.
ENDCLASS.

CLASS ltcl_protocol DEFINITION FOR TESTING RISK LEVEL HARMLESS DURATION SHORT FINAL.
  PRIVATE SECTION.
    DATA server TYPE REF TO ltd_server.
    DATA request TYPE zcl_aib_mcp_protocol=>ty_request.
    METHODS setup.
    "! Valid request of version 2026-07-28
    METHODS modern
      IMPORTING rpc_method TYPE string params TYPE string DEFAULT `` capabilities TYPE string DEFAULT `{}`.
    METHODS body IMPORTING json TYPE string.
    METHODS send
      RETURNING VALUE(result) TYPE zcl_aib_mcp_protocol=>ty_response.
    METHODS assert
      IMPORTING status TYPE i expected_part TYPE string DEFAULT ``.
    METHODS discover FOR TESTING.
    METHODS instructions FOR TESTING.
    METHODS list_is_private FOR TESTING.
    METHODS annotations FOR TESTING.
    METHODS log_level_for_edge FOR TESTING.
    METHODS page_of_tool FOR TESTING.
    METHODS skills FOR TESTING.
    METHODS unknown_skill FOR TESTING.
    METHODS resources FOR TESTING.
    METHODS prompts_for_old_clients FOR TESTING.
    METHODS call_ok FOR TESTING.
    METHODS call_tool_error FOR TESTING.
    METHODS question FOR TESTING.
    METHODS answer FOR TESTING.
    METHODS who_can_ask FOR TESTING.
    METHODS approval_by_link FOR TESTING.
    METHODS approval_as_text FOR TESTING.
    METHODS who_can_wait FOR TESTING.
    METHODS task FOR TESTING.
    METHODS task_methods FOR TESTING.
    METHODS poll RETURNING VALUE(result) TYPE string.
    METHODS call_unknown FOR TESTING.
    METHODS call_bad_arguments FOR TESTING.
    METHODS header_missing FOR TESTING.
    METHODS header_method_differs FOR TESTING.
    METHODS header_name_differs FOR TESTING.
    METHODS version_differs FOR TESTING.
    METHODS version_unsupported FOR TESTING.
    METHODS meta_missing FOR TESTING.
    METHODS unknown_method FOR TESTING.
    METHODS http_rules FOR TESTING.
    METHODS bad_json FOR TESTING.
    METHODS bad_id FOR TESTING.
    METHODS notification FOR TESTING.
    METHODS legacy_client FOR TESTING.
    METHODS legacy_header_modern_body FOR TESTING.
ENDCLASS.
CLASS ltcl_protocol IMPLEMENTATION.
  METHOD setup.
    server = NEW #( ).
    request = VALUE #( http_method = `POST` content_type = `application/json` host = `sap.example:443` ).
  ENDMETHOD.
  METHOD body.
    request-body = cl_abap_conv_codepage=>create_out( )->convert( json ).
  ENDMETHOD.
  METHOD modern.
    request-version = `2026-07-28`.
    request-mcp_method = rpc_method.
    body( `{"jsonrpc":"2.0","id":7,"method":"` && rpc_method && `","params":{` && params
       && `"_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28",`
       && `"io.modelcontextprotocol/clientInfo":{"name":"c","version":"9"},`
       && `"io.modelcontextprotocol/clientCapabilities":` && capabilities && `}}}` ).
  ENDMETHOD.
  METHOD send.
    result = NEW zcl_aib_mcp_protocol( server )->handle( request ).
  ENDMETHOD.
  METHOD assert.
    DATA(response) = send( ).
    cl_abap_unit_assert=>assert_equals( act = response-status exp = status msg = response-body ).
    IF expected_part IS NOT INITIAL AND find( val = response-body sub = expected_part ) < 0.
      cl_abap_unit_assert=>fail( |{ expected_part } missing in { response-body }| ).
    ENDIF.
  ENDMETHOD.
  METHOD approval_by_link.
    request-mcp_name = `a`.
    request-path = `/sap/zaib_mcp/demo`.
    modern( rpc_method = `tools/call` params = `"name":"a",` capabilities = `{"elicitation":{"url":{}}}` ).
    assert( status = 200 expected_part = `"resultType":"input_required","inputRequests":{"confirm":`
         && `{"method":"elicitation/create","params":{"mode":"url",`
         && `"message":"Delete \"4711\"?","url":"https://sap.example:443/sap/zaib_mcp/demo/approve/Q1"}}},`
         && `"requestState":"Q1"` ).
    " The page was opened, but not answered yet
    modern( rpc_method = `tools/call` capabilities = `{"elicitation":{"url":{}}}`
            params = `"name":"a","requestState":"Q1","inputResponses":{"confirm":{"action":"accept"}},` ).
    assert( status = 200 expected_part = `Nothing was changed yet` ).
    cl_abap_unit_assert=>assert_equals( act = server->answer-action exp = `accept` ).
  ENDMETHOD.
  METHOD approval_as_text.
    request-mcp_name = `a`.
    request-path = `/sap/zaib_mcp/demo`.
    modern( rpc_method = `tools/call` params = `"name":"a",` capabilities = `{"elicitation":{}}` ).
    assert( status = 200 expected_part = `link: https://sap.example:443/sap/zaib_mcp/demo/approve/Q1 When` ).
    assert( status = 200 expected_part = `"isError":true` ).
    CLEAR request-path.
    assert( status = 200 expected_part = `does not offer the page` ).
  ENDMETHOD.
  METHOD who_can_wait.
    request-mcp_name = `t`.
    modern( rpc_method = `tools/call` params = `"name":"t",` ).
    send( ).
    cl_abap_unit_assert=>assert_false( server->client-can_wait ).
    modern( rpc_method = `tools/call` params = `"name":"t",`
            capabilities = `{"extensions":{"io.modelcontextprotocol/tasks":{}}}` ).
    send( ).
    cl_abap_unit_assert=>assert_true( server->client-can_wait ).
  ENDMETHOD.
  METHOD poll.
    request-mcp_name = `T1`.
    modern( rpc_method = `tasks/get` params = `"taskId":"T1",` ).
    result = send( )-body.
  ENDMETHOD.
  METHOD task.
    server->task = VALUE #( id = `T1` created_at = 20270102080910 changed_at = 20270102080911 ttl_seconds = 60 ).
    DATA(members) = `"taskId":"T1","status":"working","createdAt":"2027-01-02T08:09:10Z",`
                 && `"lastUpdatedAt":"2027-01-02T08:09:11Z","ttlMs":60000,"pollIntervalMs":5000,"_meta"`.
    request-mcp_name = `l`.
    modern( rpc_method = `tools/call` params = `"name":"l",` ).
    assert( status = 200 expected_part = `"result":{"resultType":"task",` && members ).
    cl_abap_unit_assert=>assert_char_cp( act = poll( ) exp = `*"resultType":"complete",` && members && `*` ).
    server->task-is_finished = abap_true.
    server->task_kind = zif_aib_mcp_server=>result_kind-ok.
    cl_abap_unit_assert=>assert_char_cp( act = poll( ) exp = `*"status":"completed"*"result":{"content":[*"isError":false}*` ).
    server->task_kind = zif_aib_mcp_server=>result_kind-error.
    cl_abap_unit_assert=>assert_char_cp( act = poll( ) exp = `*"status":"completed"*"text":"broken"}],"isError":true}*` ).
    server->task_kind = zif_aib_mcp_server=>result_kind-unknown.
    cl_abap_unit_assert=>assert_char_cp( act = poll( ) exp = `*not available any more*"isError":true}*` ).
    server->task-is_finished = abap_false.
    server->task-is_cancelled = abap_true.
    cl_abap_unit_assert=>assert_char_cp( act = poll( ) exp = `*"status":"cancelled"*` ).
  ENDMETHOD.
  METHOD task_methods.
    server->task-id = `T1`.
    LOOP AT VALUE string_table( ( `tasks/cancel` ) ( `tasks/update` ) ) INTO DATA(rpc_method).
      request-mcp_name = `T1`.
      modern( rpc_method = rpc_method params = `"taskId":"T1",` ).
      assert( status = 200 expected_part = `"result":{"resultType":"complete","_meta"` ).
      modern( rpc_method = rpc_method params = `"taskId":"T2",` ).
      assert( status = 400 expected_part = `Mcp-Name` ).
      request-mcp_name = `T2`.
      assert( status = 200 expected_part = `Unknown task` ).
    ENDLOOP.
    modern( rpc_method = `tasks/get` params = `"taskId":"T2",` ).
    assert( status = 200 expected_part = `Unknown task` ).
  ENDMETHOD.
  METHOD discover.
    modern( `server/discover` ).
    assert( status = 200 expected_part = `"id":7,"result":{"resultType":"complete","supportedVersions":["2026-07-28"` ).
  ENDMETHOD.
  METHOD instructions.
    modern( `server/discover` ).
    cl_abap_unit_assert=>assert_equals( act = find( val = send( )-body sub = `instructions` ) exp = -1 ).
    server->instructions = `Say "please"`.
    assert( status = 200 expected_part = `"cacheScope":"private","instructions":"Say \"please\""` ).
    CLEAR request-version.
    body( `{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}` ).
    assert( status = 200 expected_part = `,"instructions":"Say \"please\""` ).
  ENDMETHOD.
  METHOD list_is_private.
    modern( `tools/list` ).
    assert( status = 200 expected_part = `"cacheScope":"private"` ).
    assert( status = 200 expected_part = `{"name":"t","description":"d","inputSchema":{"type":"object"}` ).
  ENDMETHOD.
  METHOD annotations.
    modern( `tools/list` ).
    assert( status = 200 expected_part = `"annotations":{"readOnlyHint":true}` ).
    server->read_only = abap_false.
    assert( status = 200 expected_part = `"annotations":{"readOnlyHint":false,"destructiveHint":false}` ).
    server->destructive = abap_true.
    assert( status = 200 expected_part = `"annotations":{"readOnlyHint":false,"destructiveHint":true}` ).
  ENDMETHOD.
  METHOD log_level_for_edge.
    modern( `tools/list` ).
    assert( status = 200 expected_part = `"readOnlyHint":true}}]` ). " not set: nothing extra
    server->log_edge = 'F'.
    assert( status = 200 expected_part = `"_meta":{"io.github.abap-ai-bridge/log":"full"}}]` ).
    server->log_edge = 'S'.
    assert( status = 200 expected_part = `"_meta":{"io.github.abap-ai-bridge/log":"short"}}]` ).
    server->log_edge = 'N'.
    assert( status = 200 expected_part = `"_meta":{"io.github.abap-ai-bridge/log":"none"}}]` ).
  ENDMETHOD.
  METHOD page_of_tool.
    server->page_uri = `ui://t`.
    modern( `tools/list` ).
    assert( status = 200 expected_part = `"readOnlyHint":true}}]` ). " the client cannot show pages
    modern( rpc_method = `tools/list`
            capabilities = `{"extensions":{"io.modelcontextprotocol/ui":{"mimeTypes":["text/html;profile=mcp-app"]}}}` ).
    assert( status = 200 expected_part = `"_meta":{"ui":{"resourceUri":"ui://t"}}}]` ).
    server->log_edge = 'F'.
    assert( status = 200
            expected_part = `"_meta":{"io.github.abap-ai-bridge/log":"full","ui":{"resourceUri":"ui://t"}}}]` ).
  ENDMETHOD.
  METHOD skills.
    DATA(entry) = `{"uri":"skill://check-orders/SKILL.md","frontmatter":{"name":"check-orders",`
               && `"description":"Find \"late\" orders"},"resources":[{"uri":"skill://check-orders/SKILL.md",`
               && `"digest":"sha256:ab12","size":7}]}`.
    modern( `server/discover` ).
    assert( status = 200 expected_part = `"resources":{},"extensions":{"io.modelcontextprotocol/skills":{},` ).
    modern( `skills/list` ).
    assert( status = 200 expected_part = `"resultType":"complete","skills":[` && entry
                                      && `],"ttlMs":60000,"cacheScope":"private"` ).
    modern( rpc_method = `skills/get` params = `"uri":"skill://check-orders/SKILL.md",` ).
    assert( status = 200 expected_part = `"skill":` && entry && `,"ttlMs":60000,"cacheScope":"private"` ).
  ENDMETHOD.
  METHOD unknown_skill.
    modern( rpc_method = `skills/get` params = `"uri":"skill://other/SKILL.md",` ).
    assert( status = 200 expected_part = `"error":{"code":-32602` ).
    modern( `skills/get` ).
    assert( status = 200 expected_part = `"error":{"code":-32602` ).
  ENDMETHOD.
  METHOD resources.
    modern( `resources/list` ).
    assert( status = 200 expected_part = `"resources":[],"ttlMs":` ).
    modern( rpc_method = `resources/read` params = `"uri":"skill://check-orders/SKILL.md",` ).
    assert( status = 400 expected_part = `-32020` ). " the header is missing
    request-mcp_name = `skill://check-orders/SKILL.md`.
    assert( status = 200 expected_part = `"contents":[{"uri":"skill://check-orders/SKILL.md","mimeType":"text/markdown",`
                                      && `"text":"# Steps"}],"ttlMs":` ).
    modern( rpc_method = `resources/read` params = `"uri":"ui://t",` ).
    request-mcp_name = `ui://t`.
    assert( status = 200 expected_part = `"text":"<p>","_meta":{"ui":{"prefersBorder":true}}}]` ).
    modern( rpc_method = `resources/read` params = `"uri":"ui://other",` ).
    request-mcp_name = `ui://other`.
    assert( status = 200 expected_part = `"error":{"code":-32602` ).
  ENDMETHOD.
  METHOD prompts_for_old_clients.
    modern( `prompts/list` ).
    assert( status = 404 expected_part = `-32601` ). " they get skills
    request-version = `2025-11-25`.
    body( `{"jsonrpc":"2.0","id":1,"method":"prompts/list"}` ).
    assert( status = 200
            expected_part = `"result":{"prompts":[{"name":"check-orders","description":"Find \"late\" orders"}]}` ).
    body( `{"jsonrpc":"2.0","id":1,"method":"prompts/get","params":{"name":"check-orders"}}` ).
    assert( status = 200 expected_part = `"messages":[{"role":"user","content":{"type":"text","text":"# Steps"}}]}` ).
    body( `{"jsonrpc":"2.0","id":1,"method":"prompts/get","params":{"name":1}}` ).
    assert( status = 200 expected_part = `"error":{"code":-32602` ).
  ENDMETHOD.
  METHOD call_ok.
    modern( rpc_method = `tools/call` params = `"name":"t","arguments":{"a":"ü"},` ).
    request-mcp_name = `t`.
    assert( status = 200 expected_part = `"structuredContent":{"n":1},"isError":false` ).
    cl_abap_unit_assert=>assert_equals( act = server->args exp = `{"a":"ü"}` ).
    cl_abap_unit_assert=>assert_equals( act = server->client-name exp = `c` ).
  ENDMETHOD.
  METHOD call_tool_error.
    modern( rpc_method = `tools/call` params = `"name":"e",` ).
    request-mcp_name = `e`.
    assert( status = 200 expected_part = `"text":"broken"}],"isError":true` ).
    cl_abap_unit_assert=>assert_equals( act = server->args exp = `{}` ).
  ENDMETHOD.
  METHOD question.
    modern( rpc_method = `tools/call` params = `"name":"q",` capabilities = `{"elicitation":{}}` ).
    request-mcp_name = `q`.
    assert( status = 200 expected_part = `"result":{"resultType":"input_required","inputRequests":{"confirm":{`
      && `"method":"elicitation/create","params":{"mode":"form","message":"Delete \"4711\"?",`
      && `"requestedSchema":{"type":"object","properties":{}}}}},"requestState":"Q1","_meta":{` ).
    cl_abap_unit_assert=>assert_initial( server->answer ).
  ENDMETHOD.
  METHOD answer.
    DATA(params) = `"name":"t","requestState":"Q1","inputResponses":{"confirm":{"action":"accept","content":{}}},`.
    request-mcp_name = `t`.
    modern( rpc_method = `tools/call` params = params capabilities = `{"elicitation":{}}` ).
    assert( status = 200 expected_part = `"resultType":"complete"` ).
    cl_abap_unit_assert=>assert_equals( act = server->answer exp = VALUE zif_aib_mcp_server=>ty_answer(
      question_id = `Q1` action = `accept` ) ).
    " A client that cannot ask cannot bring an answer
    modern( rpc_method = `tools/call` params = params ).
    assert( 200 ).
    cl_abap_unit_assert=>assert_initial( server->answer ).
    " Other types are no answer
    modern( rpc_method = `tools/call` params = `"name":"t","requestState":1,"inputResponses":[],`
            capabilities = `{"elicitation":{}}` ).
    assert( 200 ).
    cl_abap_unit_assert=>assert_initial( server->answer ).
  ENDMETHOD.
  METHOD who_can_ask.
    request-mcp_name = `t`.
    DATA(params) = `"name":"t",`.
    modern( rpc_method = `tools/call` params = params ).
    assert( 200 ).
    cl_abap_unit_assert=>assert_false( server->client-can_ask ).
    modern( rpc_method = `tools/call` params = params capabilities = `{"elicitation":{"url":{}}}` ).
    assert( 200 ).
    cl_abap_unit_assert=>assert_false( server->client-can_ask ).
    modern( rpc_method = `tools/call` params = params capabilities = `{"elicitation":{"form":{},"url":{}}}` ).
    assert( 200 ).
    cl_abap_unit_assert=>assert_true( server->client-can_ask ).
    " Old clients
    CLEAR request-mcp_method.
    request-version = `2025-11-25`.
    body( `{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"t"}}` ).
    assert( 200 ).
    cl_abap_unit_assert=>assert_false( server->client-can_ask ).
  ENDMETHOD.
  METHOD call_unknown.
    modern( rpc_method = `tools/call` params = `"name":"u",` ).
    request-mcp_name = `u`.
    assert( status = 200 expected_part = `"code":-32602,"message":"Unknown tool: u"` ).
  ENDMETHOD.
  METHOD call_bad_arguments.
    modern( rpc_method = `tools/call` params = `"name":"t","arguments":[],` ).
    request-mcp_name = `t`.
    assert( status = 200 expected_part = `-32602` ).
  ENDMETHOD.
  METHOD header_missing.
    modern( `tools/list` ).
    CLEAR request-version.
    assert( status = 400 expected_part = `-32020` ).
  ENDMETHOD.
  METHOD header_method_differs.
    modern( `tools/list` ).
    request-mcp_method = `tools/call`.
    assert( status = 400 expected_part = `-32020` ).
  ENDMETHOD.
  METHOD header_name_differs.
    modern( rpc_method = `tools/call` params = `"name":"t",` ).
    request-mcp_name = `T`.
    assert( status = 400 expected_part = `-32020` ).
    cl_abap_unit_assert=>assert_initial( server->args ).
  ENDMETHOD.
  METHOD version_differs.
    modern( `tools/list` ).
    request-version = `2027-01-01`.
    assert( status = 400 expected_part = `-32020` ).
  ENDMETHOD.
  METHOD version_unsupported.
    request-version = `1900-01-01`.
    body( `{"jsonrpc":"2.0","id":"x","method":"tools/list"}` ).
    assert( status = 400 expected_part = `"id":"x","error":{"code":-32022` ).
    assert( status = 400 expected_part = `"requested":"1900-01-01"` ).
  ENDMETHOD.
  METHOD meta_missing.
    request-version = `2026-07-28`.
    request-mcp_method = `tools/list`.
    body( `{"jsonrpc":"2.0","id":1,"method":"tools/list","params":{}}` ).
    assert( status = 400 expected_part = `-32602` ).
  ENDMETHOD.
  METHOD unknown_method.
    modern( `prompts/list` ).
    assert( status = 404 expected_part = `-32601` ).
  ENDMETHOD.
  METHOD http_rules.
    modern( `tools/list` ).
    request-origin = `https://evil.example`.
    assert( 403 ).
    request-origin = `https://sap.example:443`.
    assert( 200 ).
    request-content_type = `text/plain`.
    assert( 415 ).
    request-http_method = `GET`.
    assert( 405 ).
  ENDMETHOD.
  METHOD bad_json.
    modern( `tools/list` ).
    body( `{"jsonrpc":` ).
    assert( status = 400 expected_part = `{"jsonrpc":"2.0","error":{"code":-32700` ).
  ENDMETHOD.
  METHOD bad_id.
    body( `{"jsonrpc":"2.0","id":null,"method":"tools/list"}` ).
    assert( status = 400 expected_part = `-32600` ).
  ENDMETHOD.
  METHOD notification.
    body( `{"jsonrpc":"2.0","method":"notifications/initialized"}` ).
    assert( 202 ).
    cl_abap_unit_assert=>assert_initial( send( )-body ).
  ENDMETHOD.
  METHOD legacy_client.
    body( `{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}` ).
    assert( status = 200 expected_part = `"protocolVersion":"2025-06-18"` ).
    assert( status = 200 expected_part = `"capabilities":{"tools":{},"prompts":{},"resources":{}}` ).
    request-version = `2025-06-18`.
    body( `{"jsonrpc":"2.0","id":2,"method":"tools/list"}` ).
    assert( status = 200 expected_part = `"result":{"tools":[{"name":"t"` ).
    body( `{"jsonrpc":"2.0","id":3,"method":"ping"}` ).
    assert( status = 200 expected_part = `"result":{}` ).
  ENDMETHOD.
  METHOD legacy_header_modern_body.
    " Otherwise an old version header would bypass the check of header against body
    modern( `tools/list` ).
    request-version = `2025-11-25`.
    assert( status = 400 expected_part = `-32020` ).
  ENDMETHOD.
ENDCLASS.
