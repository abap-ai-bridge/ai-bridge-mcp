"! Page of the SAP system on which a person agrees to a change or declines it.
"! Address: .../zaib_mcp/<access point>/approve/<question>, the AI client gets it as a link.
"! The person is logged on as the same SAP user as the client, questions of other users do not exist for them.
CLASS zcl_aib_approval_page DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    TYPES:
      BEGIN OF ty_request,
        http_method   TYPE string,
        origin        TYPE string,
        host          TYPE string,
        authorization TYPE string,
        body          TYPE xstring,
      END OF ty_request,
      BEGIN OF ty_header,
        name  TYPE string,
        value TYPE string,
      END OF ty_header,
      tt_header TYPE STANDARD TABLE OF ty_header WITH DEFAULT KEY,
      BEGIN OF ty_response,
        status  TYPE i,
        html    TYPE string,
        headers TYPE tt_header,
      END OF ty_response.
    "! @parameter path   | behind the service node
    "! @parameter result | initial: the request is not for this page
    CLASS-METHODS question_id
      IMPORTING path          TYPE string
      RETURNING VALUE(result) TYPE string.
    METHODS constructor
      IMPORTING tx TYPE REF TO zif_aib_tx.
    METHODS handle
      IMPORTING request       TYPE ty_request
                question_id   TYPE string
      RETURNING VALUE(result) TYPE ty_response.
  PRIVATE SECTION.
    DATA tx TYPE REF TO zif_aib_tx.
    DATA confirmer TYPE REF TO zcl_aib_confirmer.
    METHODS answer
      IMPORTING request       TYPE ty_request
                question_id   TYPE string
      RETURNING VALUE(result) TYPE ty_response.
    METHODS question_page
      IMPORTING question      TYPE zaib_question
      RETURNING VALUE(result) TYPE string.
    "! A page with only a message
    METHODS message
      IMPORTING status        TYPE i
                title_en      TYPE string
                title_de      TYPE string
                text_en       TYPE string OPTIONAL
                text_de       TYPE string OPTIONAL
      RETURNING VALUE(result) TYPE ty_response.
    METHODS frame
      IMPORTING title         TYPE string
                content       TYPE string
      RETURNING VALUE(result) TYPE string.
    "! In the language of the logon. Special characters are entities, they do not depend on any code page.
    METHODS text
      IMPORTING en            TYPE string
                de            TYPE string
      RETURNING VALUE(result) TYPE string.
    METHODS escaped
      IMPORTING value         TYPE csequence
      RETURNING VALUE(result) TYPE string.
ENDCLASS.
CLASS zcl_aib_approval_page IMPLEMENTATION.
  METHOD constructor.
    me->tx = tx.
    CREATE OBJECT confirmer.
  ENDMETHOD.

  METHOD question_id.
    DATA parts TYPE STANDARD TABLE OF string WITH DEFAULT KEY.
    DATA part TYPE string.
    SPLIT path AT `/` INTO TABLE parts.
    DELETE parts WHERE table_line IS INITIAL.
    IF lines( parts ) <> 3.
      RETURN.
    ENDIF.
    READ TABLE parts INDEX 2 INTO part.
    IF part = zif_aib_mcp_server=>approval_segment.
      READ TABLE parts INDEX 3 INTO result.
    ENDIF.
  ENDMETHOD.

  METHOD handle.
    DATA question TYPE zaib_question.
    DATA header TYPE ty_header.
    IF to_lower( request-authorization ) CP `bearer *`.
      " With a token an AI client calls, not a person in the browser
      result = message( status = 403 title_en = `Open this page in the browser.`
                        title_de = `Bitte diese Seite im Browser &ouml;ffnen.` ).
    ELSEIF request-http_method = `POST`.
      result = answer( request = request question_id = question_id ).
    ELSEIF request-http_method <> `GET`.
      result = message( status = 405 title_en = `Not allowed.` title_de = `Nicht erlaubt.` ).
      header-name = `Allow`.
      header-value = `GET, POST`.
      APPEND header TO result-headers.
    ELSE.
      question = confirmer->read_approval( question_id ).
      IF question-state = zif_aib_confirmer=>approval_state-open.
        result-status = 200.
        result-html = question_page( question ).
      ELSE.
        result = message(
          status   = 404
          title_en = `There is nothing to approve here.`
          title_de = `Hier gibt es nichts freizugeben.`
          text_en  = |The link is older than one hour, already answered, or meant for another user. |
                  && |You are { escaped( sy-uname ) }.|
          text_de  = |Der Link ist &auml;lter als eine Stunde, schon beantwortet oder f&uuml;r einen anderen Benutzer. |
                  && |Sie sind { escaped( sy-uname ) }.| ).
      ENDIF.
    ENDIF.
    header-name = `Content-Type`.
    header-value = `text/html; charset=utf-8`.
    APPEND header TO result-headers.
    header-name = `Cache-Control`.
    header-value = `no-store`.
    APPEND header TO result-headers.
    header-name = `X-Content-Type-Options`.
    header-value = `nosniff`.
    APPEND header TO result-headers.
    " No other site may lay its own page over the buttons
    header-name = `X-Frame-Options`.
    header-value = `DENY`.
    APPEND header TO result-headers.
    header-name = `Content-Security-Policy`.
    header-value = `default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; frame-ancestors 'none'; base-uri 'none'`.
    APPEND header TO result-headers.
    " With no-referrer the browser would send the origin "null" with the form
    header-name = `Referrer-Policy`.
    header-value = `same-origin`.
    APPEND header TO result-headers.
  ENDMETHOD.

  METHOD answer.
    DATA origin TYPE string.
    DATA host TYPE string.
    DATA body TYPE string.
    DATA is_agreed TYPE abap_bool.
    " Browsers always send it with a form, so a form of another site is recognized
    origin = to_lower( request-origin ).
    host = to_lower( request-host ).
    IF host IS INITIAL OR ( origin <> `https://` && host AND origin <> `http://` && host ).
      result = message( status = 403 title_en = `This request came from another site.`
                        title_de = `Diese Anfrage kam von einer anderen Seite.` ).
      RETURN.
    ENDIF.
    TRY.
        body = zcl_aib_utf8=>decode( request-body ).
      CATCH zcx_aib_json.
        CLEAR body.
    ENDTRY.
    IF body <> `answer=agree` AND body <> `answer=decline`.
      result = message( status = 400 title_en = `The answer is not readable.`
                        title_de = `Die Antwort ist nicht lesbar.` ).
      RETURN.
    ENDIF.
    is_agreed = boolc( body = `answer=agree` ).
    IF confirmer->answer_approval( question_id = question_id is_agreed = is_agreed ) = abap_false.
      result = message( status = 404
                        title_en = `Nothing was saved.`
                        title_de = `Es wurde nichts gespeichert.`
                        text_en  = `The link is too old or already answered.`
                        text_de  = `Der Link ist zu alt oder schon beantwortet.` ).
      RETURN.
    ENDIF.
    tx->save_log( ).
    IF is_agreed = abap_true.
      result = message( status = 200
                        title_en = `Approved.`
                        title_de = `Freigegeben.`
                        text_en  = `Nothing has changed yet. Go back to the chat and tell the AI to continue.`
                        text_de  = `Noch ist nichts ge&auml;ndert. Bitte zur&uuml;ck in den Chat gehen ` &
                                   `und die KI weitermachen lassen.` ).
    ELSE.
      result = message( status = 200
                        title_en = `Declined.`
                        title_de = `Abgelehnt.`
                        text_en  = `Nothing will be changed. You can close this page.`
                        text_de  = `Es wird nichts ge&auml;ndert. Diese Seite kann geschlossen werden.` ).
    ENDIF.
  ENDMETHOD.

  METHOD question_page.
    DATA title TYPE string.
    DATA content TYPE string.
    title = text( en = `Approve this change in SAP?` de = `Diese &Auml;nderung in SAP freigeben?` ).
    content = |<p class="q">{ escaped( question-question ) }</p><dl>|
           && |<dt>{ text( en = `Tool` de = `Werkzeug` ) }</dt><dd>{ escaped( question-tool_name ) }</dd>|
           && |<dt>{ text( en = `Access point` de = `Zugangspunkt` ) }</dt><dd>{ escaped( question-access_id ) }</dd>|
           && |<dt>{ text( en = `You are` de = `Sie sind` ) }</dt><dd>{ escaped( sy-uname ) }</dd></dl>|
           && |<p>{ text( en = `An AI wants to do this with your authorizations. Agree only if you asked for it.`
                          de = `Eine KI m&ouml;chte das mit Ihren Berechtigungen tun. ` &
                               `Bitte nur zustimmen, wenn Sie das wollten.` ) }</p>|
           && |<form method="post"><button name="answer" value="agree">{ text( en = `Approve` de = `Freigeben` ) }</button>|
           && |<button name="answer" value="decline" class="no">{ text( en = `Decline` de = `Ablehnen` ) }</button></form>|.
    result = frame( title = title content = content ).
  ENDMETHOD.

  METHOD message.
    DATA content TYPE string.
    IF text_en IS NOT INITIAL.
      content = |<p>{ text( en = text_en de = text_de ) }</p>|.
    ENDIF.
    result-status = status.
    result-html = frame( title = text( en = title_en de = title_de ) content = content ).
  ENDMETHOD.

  METHOD frame.
    DATA style TYPE string.
    style = `:root{color-scheme:light dark}body{font:16px/1.5 system-ui,sans-serif;margin:0;padding:6vh 16px;`
         && `background:light-dark(#f4f5f6,#14181c);color:light-dark(#1d2d3e,#e8eaec)}`
         && `main{max-width:560px;margin:auto;padding:24px;border-radius:12px;background:light-dark(#fff,#1f262d);`
         && `box-shadow:0 1px 4px #0004}h1{font-size:22px;margin:0 0 16px}`
         && `.q{white-space:pre-wrap;overflow-wrap:anywhere;padding:12px 16px;border-left:4px solid #0070f2;`
         && `background:light-dark(#eef5ff,#18324d)}dl{display:grid;grid-template-columns:auto 1fr;gap:4px 16px}`
         && `dd{margin:0;overflow-wrap:anywhere}dt{opacity:.7}button{font:inherit;padding:10px 20px;margin:8px 8px 0 0;`
         && `border:1px solid #0064d9;border-radius:8px;background:#0064d9;color:#fff;cursor:pointer}`
         && `.no{background:none;color:inherit;border-color:currentColor}`.
    result = |<!DOCTYPE html><html lang="{ text( en = `en` de = `de` ) }"><head><meta charset="utf-8">|
          && |<meta name="viewport" content="width=device-width,initial-scale=1"><title>{ title }</title><style>|
          && style && |</style></head><body><main><h1>{ title }</h1>{ content }</main></body></html>|.
  ENDMETHOD.

  METHOD text.
    IF sy-langu = 'D'.
      result = de.
    ELSE.
      result = en.
    ENDIF.
  ENDMETHOD.

  METHOD escaped.
    result = value.
    REPLACE ALL OCCURRENCES OF `&` IN result WITH `&amp;`.
    REPLACE ALL OCCURRENCES OF `<` IN result WITH `&lt;`.
    REPLACE ALL OCCURRENCES OF `>` IN result WITH `&gt;`.
    REPLACE ALL OCCURRENCES OF `"` IN result WITH `&quot;`.
  ENDMETHOD.
ENDCLASS.
