CLASS ltd_tx DEFINITION FOR TESTING.
  PUBLIC SECTION.
    INTERFACES zif_aib_tx PARTIALLY IMPLEMENTED.
    DATA saved TYPE i.
ENDCLASS.
CLASS ltd_tx IMPLEMENTATION.
  METHOD zif_aib_tx~save_log.
    saved = saved + 1.
  ENDMETHOD.
ENDCLASS.

CLASS ltcl_page DEFINITION FOR TESTING RISK LEVEL HARMLESS DURATION SHORT FINAL.
  PRIVATE SECTION.
    CLASS-DATA environment TYPE REF TO if_osql_test_environment.
    DATA confirmer TYPE REF TO zif_aib_confirmer.
    DATA subject TYPE zif_aib_confirmer=>ty_subject.
    DATA tx TYPE REF TO ltd_tx.
    DATA id TYPE string.
    CLASS-METHODS class_setup.
    CLASS-METHODS class_teardown.
    METHODS setup RAISING cx_static_check.
    METHODS path FOR TESTING.
    METHODS shows_question FOR TESTING.
    METHODS agree FOR TESTING RAISING cx_static_check.
    METHODS decline FOR TESTING RAISING cx_static_check.
    METHODS other_site FOR TESTING RAISING cx_static_check.
    METHODS no_browser FOR TESTING RAISING cx_static_check.
    METHODS unknown_question FOR TESTING.
    METHODS other_method FOR TESTING.
    METHODS send
      IMPORTING http_method   TYPE string DEFAULT `POST`
                answer        TYPE string DEFAULT `answer=agree`
                origin        TYPE string DEFAULT `https://sap.example:44300`
                authorization TYPE string OPTIONAL
      RETURNING VALUE(result) TYPE zcl_aib_approval_page=>ty_response.
    METHODS state
      RETURNING VALUE(result) TYPE string
      RAISING   cx_static_check.
ENDCLASS.
CLASS ltcl_page IMPLEMENTATION.
  METHOD class_setup.
    environment = cl_osql_test_environment=>create( i_dependency_list = VALUE #( ( 'ZAIB_QUESTION' ) ) ).
  ENDMETHOD.
  METHOD class_teardown.
    environment->destroy( ).
  ENDMETHOD.
  METHOD setup.
    environment->clear_doubles( ).
    confirmer = NEW zcl_aib_confirmer( ).
    tx = NEW #( ).
    subject = VALUE #( access_id = `S` tool = `release` args_json = `{}` question = `Release <b>4711</b> & "4712"?` ).
    id = confirmer->approval( subject )-question_id.
  ENDMETHOD.
  METHOD send.
    result = NEW zcl_aib_approval_page( tx )->handle(
      question_id = id
      request     = VALUE #( http_method = http_method origin = origin host = `SAP.example:44300` authorization = authorization
                             body = cl_abap_conv_codepage=>create_out( )->convert( answer ) ) ).
  ENDMETHOD.
  METHOD state.
    result = confirmer->approval( subject )-state.
  ENDMETHOD.
  METHOD path.
    cl_abap_unit_assert=>assert_equals( act = zcl_aib_approval_page=>question_id( `/demo/approve/AB12` ) exp = `AB12` ).
    LOOP AT VALUE string_table( ( `/demo` ) ( `/demo/approve` ) ( `/demo/other/1` ) ( `/demo/approve/1/2` ) ( `` ) )
        INTO DATA(other).
      cl_abap_unit_assert=>assert_initial( act = zcl_aib_approval_page=>question_id( other ) msg = other ).
    ENDLOOP.
  ENDMETHOD.
  METHOD shows_question.
    DATA(response) = send( http_method = `GET` origin = `` ).
    cl_abap_unit_assert=>assert_equals( act = response-status exp = 200 ).
    cl_abap_unit_assert=>assert_char_cp( act = response-html
                                         exp = `*Release &lt;b&gt;4711&lt;/b&gt; &amp; &quot;4712&quot;?*` ).
    cl_abap_unit_assert=>assert_equals( act = response-headers[ name = `X-Frame-Options` ]-value exp = `DENY` ).
    cl_abap_unit_assert=>assert_equals( act = tx->saved exp = 0 ).
  ENDMETHOD.
  METHOD agree.
    cl_abap_unit_assert=>assert_equals( act = send( )-status exp = 200 ).
    cl_abap_unit_assert=>assert_equals( act = tx->saved exp = 1 ).
    cl_abap_unit_assert=>assert_equals( act = send( )-status exp = 404 msg = 'only once' ).
    cl_abap_unit_assert=>assert_equals( act = send( http_method = `GET` )-status exp = 404 ).
    cl_abap_unit_assert=>assert_equals( act = state( ) exp = 'A' ).
  ENDMETHOD.
  METHOD decline.
    cl_abap_unit_assert=>assert_equals( act = send( answer = `answer=yes` )-status exp = 400 ).
    cl_abap_unit_assert=>assert_equals( act = send( answer = `answer=decline` )-status exp = 200 ).
    cl_abap_unit_assert=>assert_equals( act = state( ) exp = 'D' ).
  ENDMETHOD.
  METHOD other_site.
    cl_abap_unit_assert=>assert_equals( act = send( origin = `https://evil.example` )-status exp = 403 ).
    cl_abap_unit_assert=>assert_equals( act = send( origin = `` )-status exp = 403 ).
    cl_abap_unit_assert=>assert_equals( act = send( origin = `null` )-status exp = 403 ).
    cl_abap_unit_assert=>assert_equals( act = state( ) exp = 'O' ).
  ENDMETHOD.
  METHOD no_browser.
    cl_abap_unit_assert=>assert_equals( act = send( authorization = `Bearer abc` )-status exp = 403 ).
    cl_abap_unit_assert=>assert_equals( act = state( ) exp = 'O' ).
  ENDMETHOD.
  METHOD unknown_question.
    id = `1`.
    cl_abap_unit_assert=>assert_equals( act = send( http_method = `GET` )-status exp = 404 ).
    cl_abap_unit_assert=>assert_equals( act = send( )-status exp = 404 ).
  ENDMETHOD.
  METHOD other_method.
    DATA(response) = send( http_method = `PUT` ).
    cl_abap_unit_assert=>assert_equals( act = response-status exp = 405 ).
    cl_abap_unit_assert=>assert_equals( act = response-headers[ name = `Allow` ]-value exp = `GET, POST` ).
  ENDMETHOD.
ENDCLASS.
