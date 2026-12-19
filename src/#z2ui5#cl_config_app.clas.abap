CLASS /z2ui5/cl_config_app DEFINITION
  PUBLIC FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    INTERFACES /z2ui5/if_app.

    TYPES:
      BEGIN OF ty_s_theme,
        theme TYPE string,
      END OF ty_s_theme.
    TYPES ty_t_themes TYPE STANDARD TABLE OF ty_s_theme WITH DEFAULT KEY.

    DATA mv_ui5_version TYPE string.
    DATA client         TYPE REF TO /z2ui5/if_client.
    DATA:
      BEGIN OF ms_config,
        theme      TYPE string,
        debug_mode TYPE abap_bool,
        ui5_src    TYPE string,
        app_title  TYPE string,
        styles_css TYPE string,
        csp_policy TYPE string,
      END OF ms_config.

    " deprecated: never filled or shown - kept for compatibility, to be removed
    DATA mt_all_configs TYPE /z2ui5/cl_config_service=>ty_t_config ##NEEDED.
    " the items of the theme Select - the themes of the running UI5 release
    DATA mt_themes      TYPE ty_t_themes.

    CLASS-METHODS factory
      RETURNING VALUE(result) TYPE REF TO /z2ui5/cl_config_app.

    METHODS z2ui5_on_init.
    METHODS z2ui5_on_event.
    " deprecated: the System Information popup - no view of this app opens
    " it any more (the abap2UI5 start page has its own). Kept for
    " compatibility, to be removed.
    METHODS view_display_popup.
    METHODS view_display_config_popup.
    METHODS save_all_configs.

  PROTECTED SECTION.
    "! what an empty UI5_SRC means - abap2UI5's own bootstrap source
    CONSTANTS cv_default_ui5_src TYPE string VALUE `Empty: the abap2UI5 default - the OpenUI5 CDN, ui5.sap.com on ABAP Cloud`.
    "! what an empty CSP_POLICY means - abap2UI5's own policy
    CONSTANTS cv_default_csp TYPE string VALUE `Empty: the abap2UI5 default policy`.

    METHODS ui5_version_read.
    METHODS themes_read.

    METHODS theme_apply
      IMPORTING iv_theme TYPE string.

    METHODS leave_deferred.

    "! nav_app_leave( ) back to the caller - or, started directly with
    "! nothing to return to, view_display_start( )
    METHODS leave.

    "! The page shown under the popup once it is closed in an app that was
    "! started directly: a button to open the settings again
    METHODS view_display_start.

    "! set_config( ) for a value that differs from the one in effect (the
    "! user's, else the global one) - an unchanged value is not written
    METHODS config_save_if_changed
      IMPORTING iv_key   TYPE clike
                iv_value TYPE string
      RAISING   /z2ui5/cx_config_error.

ENDCLASS.


CLASS /z2ui5/cl_config_app IMPLEMENTATION.
  METHOD factory.
    CREATE OBJECT result.
  ENDMETHOD.

  METHOD save_all_configs.
        DATA lv_debug_saved TYPE string.
        DATA lv_debug_was_on TYPE abap_bool.
        DATA temp2 TYPE xsdboolean.
          DATA temp1 TYPE string.
        DATA lv_is_master TYPE boolean.
        DATA lx_error TYPE REF TO cx_root.
    TRY.
        " only what was changed is written: set_config refuses every write
        " to a locked key from a user who is no master user - an unchanged
        " locked value must not stop the save of the others

        " Save theme from bound form field
        IF ms_config-theme IS NOT INITIAL.
          theme_apply( ms_config-theme ).
          config_save_if_changed( iv_key   = 'THEME'
                                  iv_value = ms_config-theme ).
        ENDIF.

        " Save debug mode from bound form field - compared as a flag, the
        " stored value may also be 'true' or '1'
        lv_debug_saved = /z2ui5/cl_config_service=>get_config( 'DEBUG_MODE' ).
        temp2 = boolc( lv_debug_saved = 'X' OR lv_debug_saved = 'true' OR lv_debug_saved = '1' ).
        lv_debug_was_on = temp2.
        IF lv_debug_was_on <> ms_config-debug_mode.
          IF ms_config-debug_mode = abap_true.
            temp1 = `X`.
          ELSE.
            CLEAR temp1.
          ENDIF.
          /z2ui5/cl_config_service=>set_config( iv_key   = 'DEBUG_MODE'
                                               iv_value = temp1
                                               iv_type  = 'BOOLEAN' ).
        ENDIF.

        " Save application title from bound form field
        IF ms_config-app_title IS NOT INITIAL.
          config_save_if_changed( iv_key   = 'APP_TITLE'
                                  iv_value = ms_config-app_title ).
        ENDIF.

        " Save custom CSS from bound form field
        config_save_if_changed( iv_key   = 'STYLES_CSS'
                                iv_value = ms_config-styles_css ).

        " Save other configurations if user has authority
        lv_is_master = /z2ui5/cl_config_service=>is_master_user( ).

        " Save UI5 source (admin only) - an emptied field is saved too: an
        " empty value lets the exit keep the abap2UI5 default
        IF lv_is_master = abap_true.
          config_save_if_changed( iv_key   = 'UI5_SRC'
                                  iv_value = ms_config-ui5_src ).

          " Save CSP policy (admin only)
          config_save_if_changed( iv_key   = 'CSP_POLICY'
                                  iv_value = ms_config-csp_policy ).
        ENDIF.

        " Commit all changes to database
        COMMIT WORK AND WAIT.

        " Clear cache to force reload
        /z2ui5/cl_config_service=>load_config_cache( ).

        client->message_toast_display( 'Configuration saved successfully' ).
        leave_deferred( ).

      CATCH cx_root INTO lx_error.
        " the popup stays open with the input, so the user can correct it or cancel
        ROLLBACK WORK.
        " set_config( ) has already put the rows it wrote into the cache -
        " reload it, or a retry would take them for saved and skip them
        /z2ui5/cl_config_service=>load_config_cache( ).
        client->message_box_display( text = |Error saving configuration: { lx_error->get_text( ) }|
                                     type = 'error' ).
    ENDTRY.
  ENDMETHOD.

  METHOD config_save_if_changed.

    DATA lv_saved TYPE string.
    lv_saved = /z2ui5/cl_config_service=>get_config( iv_key ).
    IF lv_saved = iv_value.
      RETURN.
    ENDIF.

    /z2ui5/cl_config_service=>set_config( iv_key   = iv_key
                                         iv_value = iv_value ).

  ENDMETHOD.

  METHOD view_display_config_popup.
    DATA lv_is_master TYPE boolean.
    DATA popup TYPE REF TO /z2ui5/cl_ui5_view_builder.
    DATA dialog TYPE REF TO /z2ui5/cl_ui5_view_builder.
    DATA form TYPE REF TO /z2ui5/cl_ui5_view_builder.
      DATA lv_ui5_src LIKE ms_config-ui5_src.
      DATA lv_csp_policy LIKE ms_config-csp_policy.

    " Check if user is master user
    lv_is_master = /z2ui5/cl_config_service=>is_master_user( ).

    " ms_config holds the values to show: z2ui5_on_init( ) loaded them, a
    " restored draft brings them back with the input that was not saved, a
    " theme picked for the preview included

    " the items of the theme Select
    themes_read( ).

    popup = /z2ui5/cl_ui5_view_builder=>factory( ).

    dialog = popup->ele( n = `FragmentDefinition` ns = `core`
        )->a( n = `xmlns`       v = `sap.m`
        )->a( n = `xmlns:core`  v = `sap.ui.core`
        )->a( n = `xmlns:form`  v = `sap.ui.layout.form`

        )->ele( `Dialog`
            )->a( n = `title`          v = `Configuration Settings`
            )->a( n = `afterClose`     v = client->_event( `CLOSE_CONFIG` )
            )->a( n = `contentWidth`   v = `60%`
            )->a( n = `contentHeight`  v = `70%` ).

    form = dialog->ele( `content`
        )->ele( n = `SimpleForm` ns = `form`
            )->a( n = `editable`  v = `true`
            )->a( n = `layout`    v = `ResponsiveGridLayout`
            )->ele( n = `content` ns = `form` ).

    " Theme configuration section - picking a theme previews it (THEME_CHANGE)
    form->ele( `Toolbar`
        )->tag( `Title`
            )->a( n = `text`  v = `Theme Settings` ).
    form->tag( `Label`
        )->a( n = `text`  v = `Theme` ).
    form->ele( `Select`
        )->a( n = `selectedKey`  v = client->_bind( ms_config-theme )
        )->a( n = `items`        v = client->_bind( mt_themes )
        )->a( n = `change`       v = client->_event( `THEME_CHANGE` )
        )->ele( `items`
            )->tag( n = `Item` ns = `core`
                )->a( n = `key`   v = `{THEME}`
                )->a( n = `text`  v = `{THEME}` ).

    " Debug mode section
    form->ele( `Toolbar`
        )->tag( `Title`
            )->a( n = `text`  v = `Debug Settings` ).
    form->tag( `Label`
        )->a( n = `text`  v = `Debug Mode` ).
    form->tag( `CheckBox`
        )->a( n = `selected`  v = client->_bind( ms_config-debug_mode ) ).

    " UI5 Source configuration (admin only)
    form->ele( `Toolbar`
        )->tag( `Title`
            )->a( n = `text`  v = `UI5 Bootstrap Settings` ).
    form->tag( `Label`
        )->a( n = `text`  v = `UI5 Source URL` ).
    " nothing stored - the abap2UI5 default applies, named as a placeholder
    " rather than stored, so that it follows abap2UI5 and the platform
    IF lv_is_master = abap_true.
      form->tag( `Input`
          )->a( n = `value`        v = client->_bind( ms_config-ui5_src )
          )->a( n = `placeholder`  t = cv_default_ui5_src ).
    ELSE.
      lv_ui5_src = ms_config-ui5_src.
      IF lv_ui5_src IS INITIAL.
        lv_ui5_src = cv_default_ui5_src.
      ENDIF.
      form->tag( `Text`
          )->a( n = `text`  t = lv_ui5_src ).
      form->tag( `Text`
          )->a( n = `text`  v = `(Admin only)` ).
    ENDIF.

    " Application Title configuration
    form->ele( `Toolbar`
        )->tag( `Title`
            )->a( n = `text`  v = `Application Settings` ).
    form->tag( `Label`
        )->a( n = `text`  v = `Application Title` ).
    form->tag( `Input`
        )->a( n = `value`  v = client->_bind( ms_config-app_title ) ).

    " Custom CSS configuration
    form->ele( `Toolbar`
        )->tag( `Title`
            )->a( n = `text`  v = `Style Settings` ).
    form->tag( `Label`
        )->a( n = `text`  v = `Custom CSS` ).
    form->tag( `TextArea`
        )->a( n = `value`  v = client->_bind( ms_config-styles_css )
        )->a( n = `rows`   v = `5` ).

    " Content Security Policy (admin only)
    form->ele( `Toolbar`
        )->tag( `Title`
            )->a( n = `text`  v = `Security Settings` ).
    form->tag( `Label`
        )->a( n = `text`  v = `Content Security Policy` ).
    IF lv_is_master = abap_true.
      form->tag( `TextArea`
          )->a( n = `value`        v = client->_bind( ms_config-csp_policy )
          )->a( n = `rows`         v = `3`
          )->a( n = `placeholder`  t = cv_default_csp ).
    ELSE.
      lv_csp_policy = ms_config-csp_policy.
      IF lv_csp_policy IS INITIAL.
        lv_csp_policy = cv_default_csp.
      ENDIF.
      form->tag( `Text`
          )->a( n = `text`  t = lv_csp_policy ).
      form->tag( `Text`
          )->a( n = `text`  v = `(Admin only)` ).
    ENDIF.

    " Buttons
    dialog->ele( `buttons`
        )->tag( `Button`
            )->a( n = `text`   v = `Save`
            )->a( n = `press`  v = client->_event( `CONFIG_SAVE` )
            )->a( n = `type`   v = `Emphasized`
        )->tag( `Button`
            )->a( n = `text`   v = `Cancel`
            )->a( n = `press`  v = client->_event( `CLOSE_CONFIG` ) ).

    client->popup_display( popup->stringify( ) ).
  ENDMETHOD.

  METHOD view_display_popup.
    DATA popup TYPE REF TO /z2ui5/cl_ui5_view_builder.
    DATA dialog TYPE REF TO /z2ui5/cl_ui5_view_builder.
    DATA form TYPE REF TO /z2ui5/cl_ui5_view_builder.

    " the frontend reports its UI5 runtime with every request
    ui5_version_read( ).

    popup = /z2ui5/cl_ui5_view_builder=>factory( ).

    dialog = popup->ele( n = `FragmentDefinition` ns = `core`
        )->a( n = `xmlns`       v = `sap.m`
        )->a( n = `xmlns:core`  v = `sap.ui.core`
        )->a( n = `xmlns:form`  v = `sap.ui.layout.form`

        )->ele( `Dialog`
            )->a( n = `title`       v = `abap2UI5 - System Information`
            )->a( n = `afterClose`  v = client->_event( `CLOSE` ) ).

    form = dialog->ele( `content`
        )->ele( n = `SimpleForm` ns = `form`
            )->a( n = `editable`                 v = `true`
            )->a( n = `layout`                   v = `ResponsiveGridLayout`
            )->a( n = `labelSpanXL`              v = `4`
            )->a( n = `labelSpanL`               v = `3`
            )->a( n = `labelSpanM`               v = `4`
            )->a( n = `labelSpanS`               v = `12`
            )->a( n = `adjustLabelSpan`          v = `false`
            )->a( n = `emptySpanXL`              v = `0`
            )->a( n = `emptySpanL`               v = `4`
            )->a( n = `emptySpanM`               v = `0`
            )->a( n = `emptySpanS`               v = `0`
            )->a( n = `columnsXL`                v = `1`
            )->a( n = `columnsL`                 v = `1`
            )->a( n = `columnsM`                 v = `1`
            )->a( n = `singleContainerFullSize`  v = `false`
            )->ele( n = `content` ns = `form` ).

    form->ele( `Toolbar`
        )->tag( `Title`
            )->a( n = `text`  v = `Frontend` ).
    form->tag( `Label`
        )->a( n = `text`  v = `UI5 Version` ).
    form->tag( `Text`
        )->a( n = `text`  v = client->_bind( mv_ui5_version ) ).
    form->tag( `Label`
        )->a( n = `text`  v = `Launchpad active` ).
    form->tag( `CheckBox`
        )->a( n = `selected`  b = client->get( )-check_launchpad_active
        )->a( n = `enabled`   v = `false` ).

    " The draft count and the ABAP for Cloud flag are gone from here: the
    " released API (src/02) answers neither, only core internals do. The
    " abap2UI5 start page shows both in its own System Information popup.
    form->ele( `Toolbar`
        )->tag( `Title`
            )->a( n = `text`  v = `abap2UI5` ).
    form->tag( `Label`
        )->a( n = `text`  v = `Version` ).
    form->tag( `Text`
        )->a( n = `text`  v = /z2ui5/if_app=>version ).

    dialog->ele( `endButton`
        )->tag( `Button`
            )->a( n = `text`   v = `Close`
            )->a( n = `press`  v = client->_event( `CLOSE` )
            )->a( n = `type`   v = `Emphasized` ).

    client->popup_display( popup->stringify( ) ).
  ENDMETHOD.

  METHOD /z2ui5/if_app~main.
    me->client = client.

    IF client->check_on_init( ) IS NOT INITIAL.
      z2ui5_on_init( ).
      view_display_config_popup( ).
    ELSEIF client->check_on_navigated( ) IS NOT INITIAL.
      " a restored draft (bookmark, browser Back/Forward) - the popup is the
      " only view this app has, so it is displayed again
      view_display_config_popup( ).
    ELSEIF client->check_on_event( ) IS NOT INITIAL.
      z2ui5_on_event( ).
    ENDIF.
  ENDMETHOD.

  METHOD z2ui5_on_event.
        DATA lv_saved_theme TYPE string.

    CASE client->get_event( ).

      WHEN `CLOSE`.
        " the Close of view_display_popup( )
        client->popup_destroy( ).
        leave( ).

      WHEN `THEME_CHANGE`.
        " preview - the Select has written the picked theme into ms_config-theme
        theme_apply( ms_config-theme ).

      WHEN 'CONFIG_SAVE'.
        save_all_configs( ).

      WHEN 'CLOSE_CONFIG'.
        " Reset theme to saved value if user cancels without saving
        lv_saved_theme = /z2ui5/cl_config_service=>get_current_theme( ).

        IF ms_config-theme <> lv_saved_theme.
          " Revert to saved theme
          theme_apply( lv_saved_theme ).
          ms_config-theme = lv_saved_theme.
        ENDIF.
        leave_deferred( ).

      WHEN `CONFIG_LEAVE`.
        " fired by the timer leave_deferred( ) started
        client->popup_destroy( ).
        leave( ).

      WHEN `CONFIG_OPEN`.
        " the button of view_display_start( ) - the saved values, not the
        " input a Cancel discarded
        z2ui5_on_init( ).
        view_display_config_popup( ).

    ENDCASE.
  ENDMETHOD.

  METHOD ui5_version_read.

    mv_ui5_version = client->get( )-s_ui5-version.
    IF mv_ui5_version IS INITIAL.
      mv_ui5_version = '1.120.32'. " Default fallback version
    ENDIF.

  ENDMETHOD.

  METHOD themes_read.
    DATA lt_theme_names TYPE /z2ui5/cl_config_service=>ty_t_themes.
    DATA temp2 TYPE /z2ui5/cl_config_app=>ty_t_themes.
    DATA lv_theme_name LIKE LINE OF lt_theme_names.
      DATA temp3 LIKE LINE OF temp2.
    DATA temp4 LIKE sy-subrc.
      DATA temp5 TYPE /z2ui5/cl_config_app=>ty_s_theme.

    IF mv_ui5_version IS INITIAL.
      ui5_version_read( ).
    ENDIF.

    lt_theme_names = /z2ui5/cl_config_service=>get_theme_list( mv_ui5_version ).
    CLEAR temp2.
    LOOP AT lt_theme_names INTO lv_theme_name.
      temp3-theme = lv_theme_name.
      INSERT temp3 INTO TABLE temp2.
    ENDLOOP.
    mt_themes = temp2.

    " the current theme stays selectable even when the list of the running
    " release does not carry it - the Select forces a selection, and would
    " otherwise put its first entry into ms_config-theme and save that
    IF ms_config-theme IS NOT INITIAL.
      READ TABLE mt_themes WITH KEY theme = ms_config-theme TRANSPORTING NO FIELDS.
      temp4 = sy-subrc.
    ENDIF.
    IF ms_config-theme IS NOT INITIAL AND NOT temp4 = 0. "#EC CI_SORTSEQ
      CLEAR temp5.
      temp5-theme = ms_config-theme.
      INSERT temp5 INTO mt_themes INDEX 1.
    ENDIF.

  ENDMETHOD.

  METHOD theme_apply.

    " The whitelisted frontend action for the theme (GLOBAL_TARGETS-THEMING
    " in the abap2UI5 frontend) - follow_up_action( ) no longer runs raw
    " JavaScript such as sap.ui.getCore( ).applyTheme( ). THEMING is the lazily
    " required sap/ui/core/Theming, which exists from UI5 1.118 on: on an older
    " release the frontend logs "not available" and the preview stays out,
    " while a saved theme still applies with the next page load (user exit).
    " The arguments are appended one by one, not built with VALUE #( ): the
    " 702 downport cannot rewrite a VALUE #( ) in this call.
    DATA lt_arg TYPE string_table.
    INSERT `THEMING` INTO TABLE lt_arg.
    INSERT `setTheme` INTO TABLE lt_arg.
    INSERT iv_theme INTO TABLE lt_arg.
    client->follow_up_action( val   = client->cs_event-control_global
                              t_arg = lt_arg ).

  ENDMETHOD.

  METHOD leave_deferred.

    " The frontend actions an app queues do not survive its own
    " nav_app_leave( ) - the app it returns to starts with an empty queue - so
    " the theme, its revert on Cancel and the toast of the save cannot share a
    " roundtrip with the leave. This roundtrip sends them; the client timer
    " fires CONFIG_LEAVE right after it has been rendered, and that roundtrip
    " closes the popup and leaves.
    DATA lt_arg TYPE string_table.
    INSERT `CONFIG_LEAVE` INTO TABLE lt_arg.
    INSERT `0` INTO TABLE lt_arg.
    client->follow_up_action( val   = client->cs_event-start_timer
                              t_arg = lt_arg ).

  ENDMETHOD.

  METHOD leave.

    " Started directly (?app_start=z2ui5_cl_config_app) the app is the root
    " of the stack: nav_app_leave( ) has nowhere to go and is dropped, and
    " with its popup destroyed the app would leave an empty page behind -
    " the only view it had was the popup.
    IF client->check_app_prev_stack( ) = abap_false.
      view_display_start( ).
      RETURN.
    ENDIF.

    client->nav_app_leave( ).

  ENDMETHOD.

  METHOD view_display_start.

    DATA view TYPE REF TO /z2ui5/cl_ui5_view_builder.
    view = /z2ui5/cl_ui5_view_builder=>factory(
        )->ele( n = `View` ns = `mvc`
            )->a( n = `xmlns`         v = `sap.m`
            )->a( n = `xmlns:mvc`     v = `sap.ui.core.mvc`
            )->a( n = `displayBlock`  v = `true`
            )->a( n = `height`        v = `100%`

            )->ele( `Page`
                )->a( n = `title`  v = `Configuration Settings`

                )->tag( `Button`
                    )->a( n = `text`   v = `Open Settings`
                    )->a( n = `icon`   v = `sap-icon://action-settings`
                    )->a( n = `press`  v = client->_event( `CONFIG_OPEN` )
                    )->a( n = `type`   v = `Emphasized`
                    )->a( n = `class`  v = `sapUiSmallMargin` ).

    client->view_display( view->stringify( ) ).

  ENDMETHOD.

  METHOD z2ui5_on_init.
    DATA lv_debug_value TYPE string.
    DATA temp3 TYPE xsdboolean.

    " the UI5 version the browser runs - it selects the theme list
    ui5_version_read( ).

    " Initialize default configs early
    /z2ui5/cl_config_service=>initialize_default_configs( ).

    " Load current configurations into ms_config structure
    ms_config-theme = /z2ui5/cl_config_service=>get_current_theme( ).
    lv_debug_value = /z2ui5/cl_config_service=>get_config( 'DEBUG_MODE' ).
    temp3 = boolc( lv_debug_value = 'X' OR lv_debug_value = 'true' OR lv_debug_value = '1' ).
    ms_config-debug_mode = temp3.

    " Load other configuration values
    ms_config-ui5_src    = /z2ui5/cl_config_service=>get_config( 'UI5_SRC' ).
    ms_config-app_title  = /z2ui5/cl_config_service=>get_config( 'APP_TITLE' ).
    ms_config-styles_css = /z2ui5/cl_config_service=>get_config( 'STYLES_CSS' ).
    ms_config-csp_policy = /z2ui5/cl_config_service=>get_config( 'CSP_POLICY' ).
  ENDMETHOD.
ENDCLASS.
