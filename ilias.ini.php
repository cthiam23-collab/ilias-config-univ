; ===========================================================================
; ILIAS 11 global configuration - ABS University eCampus
; ---------------------------------------------------------------------------
; TEMPLATE. docker-entrypoint.sh renders this file with envsubst to
;   /var/www/ilias/ilias.ini.php
; and carries over an existing [setup] block, because the setup program owns
; that hash and rewriting it would lock the operator out of the setup context.
;
; Only keys documented for ILIAS 11 are present
; (docs/configuration/settings/ini-file.md at tag v11.4). The panel settings
; this estate depends on - languages, trash, upload policies, logging levels,
; mail - are rows in the database or files under the data directory; they are
; written by the admin UI or by audit/apply-ecampus-*.sh, never here. An ini
; key ILIAS does not read looks like configuration and silently does nothing.
;
; Bare-metal installs can copy this file to /var/www/ilias/ilias.ini.php after
; substituting the ${...} placeholders by hand.
; ===========================================================================

[server]
http_path = "${ILIAS_HTTP_PATH}"
absolute_path = "/var/www/ilias"
presetting = ""
timezone = "${ILIAS_TIMEZONE}"

[clients]
path = "public/data"
inifile = "client.ini.php"
datadir = "${ILIAS_DATA_DIR}"
default = "${ILIAS_CLIENT_ID}"
list = "${ILIAS_CLIENT_ID}"

[tools]
convert = "/usr/bin/convert"
zip = "/usr/bin/zip"
unzip = "/usr/bin/unzip"
java = ""
ffmpeg = ""
ghostscript = "/usr/bin/gs"
vscantype = "none"
scancommand = ""
cleancommand = ""
enable_system_styles_management = "1"
lessc = ""

[log]
path = "${ILIAS_LOG_DIR}"
file = "ilias.log"
enabled = "1"
level = "${ILIAS_LOG_LEVEL}"
error_path = "${ILIAS_LOG_DIR}"

[https]
; TLS ends at Coolify's Traefik proxy, which sets X-Forwarded-Proto.
; auto_https_detect is only needed when http_path cannot state https itself.
auto_https_detect_enabled = "0"
auto_https_detect_header_name = ""
auto_https_detect_header_value = ""
