"! Connects protocol core and tool base. The only class that knows both.
CLASS zcl_aib_mcp_adapter DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES zif_aib_mcp_server.
    METHODS constructor
      IMPORTING invoker   TYPE REF TO zif_aib_invoker
                access_id TYPE string.
  PRIVATE SECTION.
    DATA invoker TYPE REF TO zif_aib_invoker.
    DATA access_id TYPE zif_aib_invoker=>ty_context-access_id.
    CONSTANTS table_uri TYPE string VALUE `ui://abap-ai-bridge/table`.
    CONSTANTS page_type TYPE string VALUE `text/html;profile=mcp-app`.
    METHODS to_result
      IMPORTING outcome       TYPE zif_aib_invoker=>ty_outcome
      RETURNING VALUE(result) TYPE zif_aib_mcp_server=>ty_result.
    METHODS to_task
      IMPORTING task          TYPE zif_aib_invoker=>ty_task
      RETURNING VALUE(result) TYPE zif_aib_mcp_server=>ty_task.
    METHODS context
      IMPORTING client        TYPE zif_aib_mcp_server=>ty_client
      RETURNING VALUE(result) TYPE zif_aib_invoker=>ty_context.
ENDCLASS.
CLASS zcl_aib_mcp_adapter IMPLEMENTATION.
  METHOD constructor.
    me->invoker = invoker.
    IF strlen( access_id ) <= 30.
      me->access_id = to_upper( access_id ).
    ENDIF.
  ENDMETHOD.

  METHOD zif_aib_mcp_server~get_info.
    result-name = `abap-ai-bridge`.
    result-version = `0.1.0`.
  ENDMETHOD.

  METHOD zif_aib_mcp_server~get_instructions.
    result = invoker->get_instructions( context( client ) ).
  ENDMETHOD.

  METHOD zif_aib_mcp_server~list_tools.
    " Unknown access point and missing authorization look the same: empty list
    DATA tool TYPE zif_aib_mcp_server=>ty_tool.
    LOOP AT invoker->list( context( client ) ) INTO DATA(entry).
      CLEAR tool.
      MOVE-CORRESPONDING entry TO tool.
      IF entry-result_view = zif_aib_catalog=>result_view-table.
        tool-page_uri = table_uri.
      ENDIF.
      APPEND tool TO result.
    ENDLOOP.
  ENDMETHOD.

  METHOD zif_aib_mcp_server~list_skills.
    DATA skill TYPE zif_aib_mcp_server=>ty_skill.
    DATA skills TYPE REF TO zcl_aib_skills.
    CREATE OBJECT skills EXPORTING invoker = invoker.
    LOOP AT skills->list( context( client ) ) INTO DATA(entry).
      MOVE-CORRESPONDING entry TO skill.
      skill-uri = |skill://{ entry-name }/SKILL.md|.
      APPEND skill TO result.
    ENDLOOP.
  ENDMETHOD.

  METHOD zif_aib_mcp_server~read_resource.
    DATA table TYPE REF TO zcl_aib_result_table.
    IF uri = table_uri.
      " The same for everybody, without any data
      CREATE OBJECT table.
      result-mime_type = page_type.
      result-text = table->get_html( ).
      RETURN.
    ENDIF.
    READ TABLE zif_aib_mcp_server~list_skills( client ) WITH KEY uri = uri INTO DATA(skill).
    IF sy-subrc = 0.
      result-mime_type = `text/markdown`.
      result-text = skill-text.
    ENDIF.
  ENDMETHOD.

  METHOD zif_aib_mcp_server~call_tool.
    DATA invoker_answer TYPE zif_aib_invoker=>ty_answer.
    invoker_answer-question_id = answer-question_id.
    invoker_answer-action      = answer-action.
    DATA(outcome) = invoker->call( context   = context( client )
                                   tool      = name
                                   args_json = args_json
                                   answer    = invoker_answer ).
    result = to_result( outcome ).
    IF outcome-task_id IS NOT INITIAL.
      result-task = to_task( invoker->read_task( context = context( client ) task_id = outcome-task_id ) ).
      result-task-id = outcome-task_id.
    ENDIF.
  ENDMETHOD.

  METHOD zif_aib_mcp_server~get_task.
    DATA(task) = invoker->read_task( context = context( client ) task_id = id ).
    IF task-task_id IS INITIAL.
      RETURN.
    ENDIF.
    IF task-is_finished = abap_true.
      result = to_result( task-outcome ).
    ELSE.
      result-kind = zif_aib_mcp_server=>result_kind-task.
    ENDIF.
    result-task = to_task( task ).
  ENDMETHOD.

  METHOD zif_aib_mcp_server~cancel_task.
    result = invoker->cancel_task( context = context( client ) task_id = id ).
  ENDMETHOD.

  METHOD to_task.
    result-id           = task-task_id.
    result-is_finished  = task-is_finished.
    result-is_cancelled = task-is_cancelled.
    result-created_at   = task-created_at.
    result-changed_at   = task-changed_at.
    result-ttl_seconds  = task-ttl_seconds.
  ENDMETHOD.

  METHOD to_result.
    result-json = outcome-json.
    result-text = outcome-message.
    result-question_id = outcome-question_id.
    CASE outcome-status.
      WHEN zif_aib_invoker=>status-success.
        result-kind = zif_aib_mcp_server=>result_kind-ok.
      WHEN zif_aib_invoker=>status-question.
        result-kind = zif_aib_mcp_server=>result_kind-question.
        IF outcome-is_in_sap = abap_true.
          result-kind = zif_aib_mcp_server=>result_kind-approval.
        ENDIF.
      WHEN zif_aib_invoker=>status-task.
        result-kind = zif_aib_mcp_server=>result_kind-task.
      WHEN zif_aib_invoker=>status-unavail.
        result-kind = zif_aib_mcp_server=>result_kind-unknown.
      WHEN OTHERS.
        result-kind = zif_aib_mcp_server=>result_kind-error.
    ENDCASE.
  ENDMETHOD.

  METHOD context.
    result-direction = 'I'.
    result-access_id = access_id.
    result-caller    = |{ client-name } { client-version }|.
    result-trace_id  = client-trace_id.
    result-can_ask   = client-can_ask.
    result-can_wait  = client-can_wait.
  ENDMETHOD.
ENDCLASS.
