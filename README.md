# config-management

[![abap2UI5-addons](https://img.shields.io/badge/abap2UI5--addons-app-1873b4)](https://github.com/abap2UI5-addons)
[![ABAP](https://img.shields.io/badge/ABAP-Cloud%20%7C%20Standard%20%E2%89%A5%207.50%20%7C%207.02-blue)](#installation)
[![abap2UI5](https://img.shields.io/badge/requires-abap2UI5-blue)](https://github.com/abap2UI5/abap2UI5)
[![License](https://img.shields.io/github/license/abap2UI5-addons/config-management)](LICENSE)
<br>
[![CI](https://img.shields.io/github/actions/workflow/status/abap2UI5-addons/config-management/ci.yaml?branch=main&label=CI)](https://github.com/abap2UI5-addons/config-management/actions/workflows/ci.yaml)
[![ABAP 7.02](https://img.shields.io/github/actions/workflow/status/abap2UI5-addons/config-management/ci-702.yaml?branch=main&label=ABAP%207.02)](https://github.com/abap2UI5-addons/config-management/actions/workflows/ci-702.yaml)
[![check-abap2UI5](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Fabap2UI5-addons%2Fconfig-management%2Fbadges%2Fcheck-abap2ui5.json)](https://github.com/abap2UI5-addons/config-management/actions/workflows/ci.yaml)
[![abap2UI5](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Fabap2UI5-addons%2Fconfig-management%2Fbadges%2Fabap2ui5.json)](https://github.com/abap2UI5-addons/config-management/actions/workflows/ci.yaml)

**Store the settings of the abap2UI5 page in database tables instead of in
code.** Theme, UI5 bootstrap source, custom CSS and Content-Security-Policy
are kept in tables and edited in a popup app; a user exit of your own applies
them to every page abap2UI5 serves. For abap2UI5 administrators who want to
change those settings at runtime without touching the HTTP handler.

> Part of [abap2UI5-addons](https://github.com/abap2UI5-addons) - addons and apps for [abap2UI5](https://github.com/abap2UI5/abap2UI5), installed with [abapGit](https://abapgit.org).

![466231499-ebaa079d-8f53-483f-be75-e40e9a4dc7c9](https://github.com/user-attachments/assets/d2b1d0ba-4343-47b1-96f4-ff53c3a5e4d7)

## Why

The settings of the abap2UI5 page usually live in code. Changing the theme or
the UI5 source then means changing the HTTP handler or the user exit.
config-management moves them to the database:

- Eliminates the need to modify HTTP handler code for configuration changes
- Enables per-user customization (themes, custom CSS, etc.)
- Provides secure admin-only controls for system-level settings
- Maintains framework performance through intelligent caching
- Supports UI5 theme compatibility validation

This enhancement significantly improves the flexibility and maintainability
of abap2UI5 installations by moving configuration from code to database,
while maintaining full backward compatibility.

## Standalone frontends and launchpad

The exit changes the page that the ABAP HTTP handler serves. A standalone BSP
index or a launchpad component can start without requesting that page. Its
theme and bootstrap settings then come from the host. A theme preview can
therefore disappear on reload even when the configuration table is unchanged.

To diagnose [issue 3](https://github.com/abap2UI5-addons/config-management/issues/3),
compare a direct handler start with the standalone URL under the same test
user. Check the stored value after each reload and the origin of the initial
HTML in the browser network panel. Configure the owning host for settings
that must apply before the first backend call.

## Installation

**Requirements**

- Standard ABAP 7.50 or higher - the code is written for ABAP 7.50 and is
  syntax-checked at that release on every pull request.
- ABAP Cloud (BTP ABAP Environment, S/4HANA Cloud Public Edition) - every
  pull request also checks the code against the ABAP Cloud language version
  and the released APIs (`.github/abaplint/abap_cloud.jsonc`); it has not
  been tried on such a system yet.
- NetWeaver 7.02 - 7.40: the branch `702`, downported automatically from
  `main` on every push and checked on every pull request - pull abap2UI5
  from its `702` branch as well
- [abap2UI5](https://github.com/abap2UI5/abap2UI5) 1.145.0 or later

**Renamed (2026-11).** The second field of the authorization object `Z2UI5_CONF` is `Z2UI5_CTYP` now; it was `CONFIG_TYP`, outside the customer namespace. On a system that has the addon already, the pull changes the object: open the roles that contain `Z2UI5_CONF` in `PFCG`, maintain `Z2UI5_CTYP` = `*` for the master users (the value `CONFIG_TYP` had - the only one the addon checks) and generate the profiles. Until then nobody is a master user. Then delete the field `CONFIG_TYP` in `SU20`.

**Renamed (2026-11).** The configuration app `z2ui5_cl_app_icf_config` is `z2ui5_cl_config_app` now, in the addon's own `config` segment. abap2UI5's start page opens the new name and falls back to the old one from its next release on; an abap2UI5 from before knows the old name only. After the pull abapGit lists the old class as deleted in the repository: delete it once abap2UI5 is updated, and update `?app_start=` links.

**No seeded UI5 source (2026-11).** Up to 2026-11 the configuration app stored the OpenUI5 CDN as a global `UI5_SRC` on its first start. With the exit below that pinned every page to the CDN, and on ABAP Cloud, whose Content-Security-Policy refuses that host, the page no longer booted. The app seeds no `UI5_SRC` (and no `CSP_POLICY`) now, and `get_config` ignores the row an earlier version seeded as long as nobody has saved the field since: the abap2UI5 default applies again. The row itself stays in `Z2UI5_T_29`; a master user who wants a source of their own saves it in the app as before.

**Renumbered tables (2026-11).** The tables follow the numbering all addons share now: `Z2UI5_CONFIG` is `Z2UI5_T_29`, `Z2UI5_THEMES` is `Z2UI5_T_30`. The pull creates the new tables empty, and the data stays in the old ones. Copy it once per client before you delete an old table - for each pair, in a scratch report:

```abap
DATA lr_rows TYPE REF TO data.
FIELD-SYMBOLS <rows> TYPE STANDARD TABLE.
CREATE DATA lr_rows TYPE STANDARD TABLE OF ('Z2UI5_T_29').
ASSIGN lr_rows->* TO <rows>.
SELECT * FROM ('Z2UI5_CONFIG') INTO TABLE <rows>.
MODIFY ('Z2UI5_T_29') FROM TABLE <rows>.
COMMIT WORK.
```

**Steps** - with [abapGit](https://abapgit.org), in this order:

1. [abap2UI5](https://github.com/abap2UI5/abap2UI5)
2. this repository (branch `main`) next to abap2UI5 - the HTTP handler stays
   as it is
3. Connect the user exit. abap2UI5 reads the settings of its page from its
   user exit, `z2ui5_if_ui5_exit`. Implement the interface in a class of your
   own - abap2UI5 finds the class by the interface, there is nothing to
   register - and let it apply the stored configuration:
```abap
CLASS zcl_my_abap2ui5_exit DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES z2ui5_if_ui5_exit.
  PROTECTED SECTION.
  PRIVATE SECTION.
ENDCLASS.

CLASS zcl_my_abap2ui5_exit IMPLEMENTATION.

  METHOD z2ui5_if_ui5_exit~set_config_http_get.

    " cs_config arrives filled with the abap2UI5 defaults - a value is only
    " replaced when one is stored, so an empty entry keeps the default
    DATA(lv_theme) = z2ui5_cl_config_service=>get_current_theme( ).
    IF lv_theme IS NOT INITIAL.
      cs_config-theme = lv_theme.
    ENDIF.

    DATA(lv_src) = z2ui5_cl_config_service=>get_config( `UI5_SRC` ).
    IF lv_src IS NOT INITIAL.
      cs_config-src = lv_src.
    ENDIF.

    DATA(lv_styles_css) = z2ui5_cl_config_service=>get_config( `STYLES_CSS` ).
    IF lv_styles_css IS NOT INITIAL.
      cs_config-styles_css = lv_styles_css.
    ENDIF.

    " the complete <meta http-equiv="Content-Security-Policy" ...> tag
    DATA(lv_csp) = z2ui5_cl_config_service=>get_config( `CSP_POLICY` ).
    IF lv_csp IS NOT INITIAL.
      cs_config-content_security_policy = lv_csp.
    ENDIF.

    " the user's Debug Mode: UI5 loads its debug sources - `X` as the app
    " saves it, `true` or `1` as the app reads it too
    DATA(lv_debug) = z2ui5_cl_config_service=>get_config( `DEBUG_MODE` ).
    IF lv_debug = `X` OR lv_debug = `true` OR lv_debug = `1`.
      INSERT VALUE #( n = `data-sap-ui-debug`
                      v = `true` ) INTO TABLE cs_config-t_add_config.
    ENDIF.

  ENDMETHOD.

  METHOD z2ui5_if_ui5_exit~set_config_http_post.
  ENDMETHOD.

ENDCLASS.
```

- abap2UI5 calls one exit only. If your system already has a class implementing `z2ui5_if_ui5_exit`, add the lines above to that class instead.
- `set_config_http_get` runs for every response, not only for the page request - the response headers come from it too. `z2ui5_cl_config_service` caches the configuration, so that costs one table read per request.
- The fields of `z2ui5_if_ui5_exit=>ty_s_http_config` are `src`, `theme`, `content_security_policy`, `styles_css`, `t_add_config` and `t_security_header`. The `title` field is gone (removed in abap2UI5 1.145.0, the page carries a constant `<title>`), so `APP_TITLE` is not applied by the exit. An app that wants it as its browser tab title sets it while it runs:
```abap
client->follow_up_action( val   = client->cs_event-set_title
                          t_arg = VALUE #( ( z2ui5_cl_config_service=>get_config( `APP_TITLE` ) ) ) ).
```

**Start** - open the configuration app like any abap2UI5 app -
`?app_start=z2ui5_cl_config_app` on your abap2UI5 ICF path, or its class
name on the abap2UI5 start page. It fills the configuration tables with their
defaults on its first start - not `UI5_SRC` or `CSP_POLICY`: left empty, they
keep the abap2UI5 default, which the app names as a placeholder. Emptying
either field and saving goes back to that default. Started directly, it has no app to return to:
after Save or Cancel it shows a page with an **Open Settings** button.

## Usage

### Configurable parameters

- **THEME**: UI5 theme with version-specific compatibility  
- **APP_TITLE**: Application title - stored for apps to set as tab title, the exit has no title field (see [Installation](#installation))  
- **UI5_SRC**: UI5 bootstrap source URL (admin-only, one value for all users; empty: the abap2UI5 default - the OpenUI5 CDN, `ui5.sap.com` on ABAP Cloud)  
- **DEBUG_MODE**: Debug mode toggle, per user - `X` when on (`true` and `1` count as on too). abap2UI5 has no debug setting of its own: the exit above turns it into the bootstrap attribute `data-sap-ui-debug="true"`, so UI5 loads its debug sources, module by module and unminified - slower, meant for analysis. Without those lines in the exit the toggle has no effect  
- **STYLES_CSS**: Custom CSS injection  
- **CSP_POLICY**: Content Security Policy (admin-only, one value for all users) - the complete `<meta http-equiv="Content-Security-Policy" ...>` tag; empty: the abap2UI5 default policy  

## Features

### Core Configuration Service
- **z2ui5_cl_config_service**: Central service for managing application configurations  
  - User-specific and global configuration support  
  - In-memory caching for performance  
  - Authority-based access control (master user vs regular user)  
  - Automatic fallback to framework defaults  
  
### Configuration App
- **z2ui5_cl_config_app**: The configuration popup  
  - Theme selection from the themes of the running UI5 release (`Z2UI5_T_30`)  
  - Real-time theme preview with global application, reverted on Cancel  
  - Form-based editing for all configurable parameters  
  - Role-based field visibility (admin-only fields)  
  - Automatic initialization of default configurations  
  
### User Exit
- **your `z2ui5_if_ui5_exit` class** (see [Installation](#installation)): Applies the stored configuration to every page abap2UI5 serves  
  - Replaces hard-coded values with dynamic database lookups  
  - Keeps the abap2UI5 default wherever nothing is stored  
  
### Database Objects
- **Z2UI5_T_29**: Main configuration table with user/global scope support. `CONFIG_VALUE` is a STRING, so a full CSP tag or a longer stylesheet is stored whole (it was CHAR 255 before and cut such values off). On a system that already holds rows, the pull changes the column type: if activation asks for it, adjust the table in SE14 with "Activate and adjust database" and "Save data".  
- **Z2UI5_T_30**: UI5 theme compatibility matrix by version  
- **Z2UI5_CONF**: Message class for configuration-related messages  
- **Z2UI5_CX_CONFIG_ERROR**: Exception class for configuration errors  
  
## Security
- **Z2UI5_CONF**: Authorization object with the fields ACTVT and Z2UI5_CTYP (named CONFIG_TYP up to 2026-11 - see Installation). The addon checks one combination: `ACTVT` `02` with `Z2UI5_CTYP` `*` makes a master user. Values for single configuration keys are not checked  
- Master user concept for sensitive configurations (UI5_SRC, CSP_POLICY)  
- A user's own settings (THEME, APP_TITLE, STYLES_CSS, DEBUG_MODE) need no authorization: every user may set them, and they change that user's page only. A global value that is locked takes changes from master users only  
- Configuration locking mechanism for system-critical settings  
  
## Technical Implementation
- ABAP 7.50: the code uses 7.40 syntax (inline declarations, `NEW`, `COND`, `VALUE`) and abaplint checks it at `v750` (`abaplint.jsonc`)  
- Efficient caching strategy to minimize database calls    
- Theme preview through the whitelisted frontend action `THEMING` / `setTheme` (`client->cs_event-control_global`) - abap2UI5 no longer runs raw JavaScript such as `sap.ui.getCore().applyTheme()`. It needs UI5 1.118 or later; on an older release the saved theme applies with the next page load  
- Released abap2UI5 API (`src/02`) only: views built with `z2ui5_cl_ui5_view_builder`, no frozen `src/99` classes such as `z2ui5_cl_xml_view` or `z2ui5_cl_pop_to_select`  
- Transaction-safe with COMMIT WORK AND WAIT and rollback on errors  

## Development

```sh
npm ci
npm run check
```

`npm run check` runs what the `ci` workflow runs: abaplint at `v750`
(`abaplint.jsonc`) and for ABAP Cloud (`.github/abaplint/abap_cloud.jsonc`),
the 7.02 downport of a scratch copy (`npm run check:702`) and the
abap2UI5-linter (`abap2ui5lint.jsonc`).

### Namespace rename

`npm run rename` checks abap2UI5's namespace rename of the addon (every
`z2ui5_` object to `<name>_...` or `/<ns>/...`, at most 10 characters); the
manual `build-rename` workflow pushes a renamed branch `rename_<name>`, and
`build-namespace` the `/Z2UI5/` variants. The authorization object
`Z2UI5_CONF` and its field `Z2UI5_CTYP` keep their names in every renamed
variant - they already have the 10 characters a SUSO or AUTH name may have -
and are delivered with them. The `/Z2UI5/` variants never stand next to the
original, so that is all they need; a parallel installation under a name of
its own shares the authorization object with the original installation.

## Contributing

Issues and pull requests are welcome - see [CONTRIBUTING.md](CONTRIBUTING.md).

## License

MIT - see [LICENSE](LICENSE).
