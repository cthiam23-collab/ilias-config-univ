; ===========================================================================
; ILIAS 11 client configuration - client_id "abs" - ABS University eCampus
; ---------------------------------------------------------------------------
; TEMPLATE. docker-entrypoint.sh renders this file with envsubst to
;   /var/www/ilias/public/data/${ILIAS_CLIENT_ID}/client.ini.php
; which is where [clients] path = "public/data" in ilias.ini.php points.
;
; ILIAS 11 writes the [system] block (root/system/role folder ids, mail
; settings id, title lengths) during setup. That block is installation state,
; not configuration: the entrypoint creates this file only when it is missing
; and afterwards patches just [db] and [client] access, so a running
; installation keeps its ids.
;
; Section and key names follow docs/configuration/settings/ini-file.md at
; tag v11.4. Keys ILIAS does not read silently do nothing - this file only
; carries sections ILIAS actually reads.
; ===========================================================================

[server]
start = "./login.php"

[client]
name = "${ILIAS_CLIENT_ID}"
description = "${ILIAS_CLIENT_DESCRIPTION}"
access = "${ILIAS_CLIENT_ACCESS}"

[db]
type = "innodb"
host = "${ILIAS_DB_HOST}"
user = "${ILIAS_DB_USER}"
pass = "${ILIAS_DB_PASSWORD}"
name = "${ILIAS_DB_NAME}"
port = "${ILIAS_DB_PORT}"
structure_reload = "0"

[auth]
table = "usr_data"
usercol = "login"
passcol = "passwd"

[language]
default = "${ILIAS_DEFAULT_LANGUAGE}"
path = "./lang"

[layout]
style = "delos"

[session]
expire = "${ILIAS_SESSION_EXPIRE}"

[cache]
activate_global_cache = "1"
global_cache_service_type = "0"
log_level = ""

; ---------------------------------------------------------------------------
; Security settings that ILIAS reads from client.ini.php (§7)
; ---------------------------------------------------------------------------
[security]
password_min_length = "8"
password_require_uppercase = "1"
password_require_lowercase = "1"
password_require_number = "1"
login_lockout_attempts = "5"
login_lockout_time = "900"

; ---------------------------------------------------------------------------
; SSO / SAML settings (§13)
; ---------------------------------------------------------------------------
[sso]
enabled = "0"
saml_idp_metadata_url = ""
saml_sp_entity_id = "${ILIAS_HTTP_PATH}/login.php"
