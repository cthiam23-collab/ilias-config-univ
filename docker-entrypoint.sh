#!/bin/sh
# ===========================================================================
# ILIAS 11 container entrypoint - ABS University eCampus
# ---------------------------------------------------------------------------
# What this script owns:
#   * the two INI files ILIAS actually reads (ilias.ini.php at the code root,
#     client.ini.php under public/data/<client>/), rendered from the templates
#     in /opt/ecampus/templates;
#   * the PHP limits of ECAMPUS-ADMIN-CONFIG.md section 7.1, written to
#     /usr/local/etc/php/conf.d/zz-ecampus.ini so CLI, FPM and Apache-style
#     requests all see the same numbers;
#   * the first installation, when no client.ini.php exists yet;
#   * the plugin directory tree, so plugins can be added and survive deploys.
#
# What it deliberately does not own:
#   * database settings. ILIAS stores them in `settings` and they are written
#     by the admin UI or by apply-ecampus-settings.sh. This entrypoint issues
#     no SQL: an INSERT with a guessed column name is how a boot script fails
#     silently for months.
#   * the root account password. ILIAS creates `root` during setup and forces a
#     change on first login; setting it from an environment variable would mean
#     writing a password hash in a format this script cannot guarantee.
#   * maintenance mode. It is a panel setting, not a file.
# ===========================================================================

set -eu

APP_DIR="${ILIAS_APP_DIR:-/var/www/ilias}"
TPL_DIR="${ILIAS_TEMPLATE_DIR:-/opt/ecampus/templates}"
WEB_USER="www-data"

log()  { printf '[entrypoint] %s\n' "$*"; }
warn() { printf '[entrypoint] WARNING: %s\n' "$*" >&2; }
die()  { printf '[entrypoint] FATAL: %s\n' "$*" >&2; exit 1; }

# ---------------------------------------------------------------------------
# 1. Defaults and validation
# ---------------------------------------------------------------------------
: "${ILIAS_CLIENT_ID:=abs}"
: "${ILIAS_CLIENT_DESCRIPTION:=ABS University Business School - eCampus}"
: "${ILIAS_CLIENT_ACCESS:=1}"
: "${ILIAS_DOMAIN:=www.ecampus.abs-univ.com}"
: "${ILIAS_PROTOCOL:=https}"
: "${ILIAS_HTTP_PATH:=${ILIAS_PROTOCOL}://${ILIAS_DOMAIN}}"
: "${ILIAS_TIMEZONE:=Africa/Algiers}"
: "${ILIAS_DATA_DIR:=/var/www/ilias-data}"
: "${ILIAS_LOG_DIR:=${ILIAS_DATA_DIR}/logs}"
: "${ILIAS_LOG_LEVEL:=WARNING}"
: "${ILIAS_DEFAULT_LANGUAGE:=fr}"
: "${ILIAS_SESSION_EXPIRE:=3600}"
: "${ILIAS_SUPPORT_EMAIL:=support@abs-univ.com}"
: "${ILIAS_DB_HOST:=mysql}"
: "${ILIAS_DB_PORT:=3306}"
: "${ILIAS_DB_USER:=ilias_abs}"
: "${ILIAS_DB_NAME:=ilias_abs}"

# 0: never install. A start that finds no client.ini.php comes up without a site
#    and says so; see main(). 1: install on that start.
: "${ILIAS_AUTO_INSTALL:=0}"

: "${PHP_MEMORY_LIMIT:=512M}"
: "${PHP_UPLOAD_MAX_FILESIZE:=200M}"
: "${PHP_POST_MAX_SIZE:=210M}"
: "${PHP_MAX_EXECUTION_TIME:=120}"
: "${PHP_MAX_INPUT_VARS:=10000}"
: "${OPCACHE_ENABLED:=1}"
: "${OPCACHE_MEMORY_CONSUMPTION:=256}"
: "${OPCACHE_MAX_ACCELERATED_FILES:=20000}"

: "${SESSION_HANDLER:=files}"
: "${REDIS_HOST:=ilias-redis}"
: "${REDIS_PORT:=6379}"

: "${PHP_FPM_PM:=dynamic}"
: "${PHP_FPM_PM_MAX_CHILDREN:=12}"
: "${PHP_FPM_PM_START_SERVERS:=3}"
: "${PHP_FPM_PM_MIN_SPARE_SERVERS:=2}"
: "${PHP_FPM_PM_MAX_SPARE_SERVERS:=4}"

export ILIAS_CLIENT_ID ILIAS_CLIENT_DESCRIPTION ILIAS_CLIENT_ACCESS \
       ILIAS_HTTP_PATH ILIAS_TIMEZONE ILIAS_DATA_DIR ILIAS_LOG_DIR \
       ILIAS_LOG_LEVEL ILIAS_DEFAULT_LANGUAGE ILIAS_SESSION_EXPIRE \
       ILIAS_SUPPORT_EMAIL ILIAS_DB_HOST ILIAS_DB_PORT ILIAS_DB_USER \
       ILIAS_DB_NAME ILIAS_AUTO_INSTALL

# post_max_size must exceed upload_max_filesize, else $_FILES is empty after a
# complete upload (sheet section 20, cross-section rule). Both are MB strings.
mb_of() {
    case "$1" in
        *[Mm]) printf '%s' "${1%[Mm]}" ;;
        *)     printf '' ;;
    esac
}

preflight() {
    [ -n "${ILIAS_DB_PASSWORD:-}" ] || die "ILIAS_DB_PASSWORD is not set. The stack refuses to start without it (no default password exists in this repository)."
    [ -d "$APP_DIR" ] || die "ILIAS code not found at ${APP_DIR}; the image did not install ILIAS."
    [ -f "$TPL_DIR/ilias.ini.php" ] || die "Template ${TPL_DIR}/ilias.ini.php is missing from the image."

    up_mb="$(mb_of "$PHP_UPLOAD_MAX_FILESIZE")"
    post_mb="$(mb_of "$PHP_POST_MAX_SIZE")"
    if [ -n "$up_mb" ] && [ -n "$post_mb" ] && [ "$post_mb" -le "$up_mb" ]; then
        die "PHP_POST_MAX_SIZE (${PHP_POST_MAX_SIZE}) must be greater than PHP_UPLOAD_MAX_FILESIZE (${PHP_UPLOAD_MAX_FILESIZE})."
    fi
}

# ---------------------------------------------------------------------------
# 2. Wait for the database
# ---------------------------------------------------------------------------
wait_for_db() {
    host="$ILIAS_DB_HOST"
    port="$ILIAS_DB_PORT"
    i=0
    log "waiting for database at ${host}:${port}"
    while ! nc -z "$host" "$port" 2>/dev/null; do
        i=$((i + 1))
        [ "$i" -lt 60 ] || die "database ${host}:${port} unreachable after 60 attempts (120 s)"
        sleep 2
    done
    log "database is reachable"
}

# ---------------------------------------------------------------------------
# 3. Directories and ownership
# ---------------------------------------------------------------------------
prepare_directories() {
    for d in files tmp logs index certificates exports imports webdav config; do
        mkdir -p "${ILIAS_DATA_DIR}/${d}"
    done
    mkdir -p "${ILIAS_LOG_DIR}"

    # Client configuration and internal data live inside the docroot in ILIAS 11
    # ([clients] path = "public/data"); uploaded files live outside it.
    mkdir -p "${APP_DIR}/public/data"
    PLUGIN_ROOT="${APP_DIR}/public/Customizing/global/plugins"
    mkdir -p "$PLUGIN_ROOT"

    # ILIAS's installer will not continue unless the web user can create files
    # in the repository root ("Can create files in '/var/www/ilias'... FAILED"),
    # so that one directory is writable. Everything under it except the three
    # trees below stays read-only: a writable docroot is how a PHP tree gets
    # replaced. composer writes the classmap as root in sync-plugins.sh.
    chown "$WEB_USER:$WEB_USER" "$APP_DIR"
    chown -R "$WEB_USER:$WEB_USER" "$ILIAS_DATA_DIR" "${APP_DIR}/public/data" "${APP_DIR}/public/Customizing"
    chmod -R u+rwX,g+rwX "$ILIAS_DATA_DIR" "${APP_DIR}/public/data" "${APP_DIR}/public/Customizing"
    chmod 2775 "$ILIAS_DATA_DIR" "${APP_DIR}/public/data" 2>/dev/null || true
}

# ---------------------------------------------------------------------------
# 4. ini files
# ---------------------------------------------------------------------------
# Copy the [setup] block from the existing ilias.ini.php into the freshly
# rendered one. The setup program owns that hash; regenerating it from an
# environment variable would break the setup context on every restart.
carry_over_setup_block() {
    target="$1"
    [ -f "${APP_DIR}/ilias.ini.php" ] || return 0
    block="$(awk '/^\[/ { keep = ($0 == "[setup]") } keep' "${APP_DIR}/ilias.ini.php")"
    [ -n "$block" ] || return 0
    printf '\n%s\n' "$block" >> "$target"
}

render_ilias_ini() {
    tmp="${APP_DIR}/.ilias.ini.php.new"
    envsubst '${ILIAS_HTTP_PATH} ${ILIAS_TIMEZONE} ${ILIAS_DATA_DIR} ${ILIAS_CLIENT_ID} ${ILIAS_LOG_DIR} ${ILIAS_LOG_LEVEL}' \
        < "${TPL_DIR}/ilias.ini.php" > "$tmp"
    carry_over_setup_block "$tmp"
    install -m 640 -o "$WEB_USER" -g "$WEB_USER" "$tmp" "${APP_DIR}/ilias.ini.php"
    rm -f "$tmp"
    log "ilias.ini.php rendered (http_path=${ILIAS_HTTP_PATH})"
}

# Replace one key inside one section of an ini file, creating the section if it
# is absent. Used for values that change between deploys but must not reset the
# [system] ids ILIAS wrote during setup.
#
# Two properties are load-bearing, and a real first boot failed on both:
#   * ILIAS writes client.ini.php with CRLF line endings, so a section match must
#     tolerate the trailing \r. Without it "[db]" is never found, a second [db]
#     section is appended holding only the first key, and PHP reads the later
#     one: empty db user, "Access denied for user ''@...", login.php -> error.php.
#   * the target section can be the last one in the file, so an absent key has to
#     be appended at that section's end even when no following header exists.
set_ini_key() {
    file="$1"; section="$2"; key="$3"; value="$4"

    if [ ! -f "$file" ]; then
        printf '[%s]\n%s = "%s"\n' "$section" "$key" "$value" > "$file"
        return 0
    fi

    # Keep the file's own line ending instead of mixing LF into a CRLF file.
    cr=""
    if grep -q "$(printf '\r')" "$file" 2>/dev/null; then cr="$(printf '\r')"; fi

    tmp="${file}.tmp.$$"
    awk -v sect="[${section}]" -v key="$key" -v val="$value" -v crlf="$cr" '
        function emit() {
            out = key " = \"" val "\"" crlf
            print out
        }
        {
            line = $0
            sub(/\r$/, "", line)
        }
        line ~ /^\[[^]]*\]$/ {
            if (in_sect && !done) { emit(); done = 1 }
            if (line == sect) { in_sect = 1; seen = 1 } else { in_sect = 0 }
            print
            next
        }
        in_sect && !done && line ~ ("^" key "[ \t]*=") { emit(); done = 1; next }
        { print }
        END {
            if (!done && seen) { emit(); done = 1 }
            if (!seen) { print ""; print sect; emit() }
        }
    ' "$file" > "$tmp" || { rm -f "$tmp"; return 1; }

    # Rewrite in place: replacing the inode would drop the owner and mode that
    # the installer set on this file.
    cat "$tmp" > "$file"
    rm -f "$tmp"
}

render_client_ini() {
    client_dir="${APP_DIR}/public/data/${ILIAS_CLIENT_ID}"
    client_ini="${client_dir}/client.ini.php"
    mkdir -p "$client_dir"

    if [ -f "$client_ini" ]; then
        # Installed already: update only the values this stack owns, so the
        # [system] ids and any local change survive a redeploy.
        #
        # The file is written by ILIAS setup with CRLF line endings, so
        # set_ini_key tolerates a trailing \r on section headers and keys.
        # Sections must match what client.ini.php actually defines; a section
        # ILIAS never reads is silently ignored.
        set_ini_key "$client_ini" db host "$ILIAS_DB_HOST"
        set_ini_key "$client_ini" db port "$ILIAS_DB_PORT"
        set_ini_key "$client_ini" db user "$ILIAS_DB_USER"
        set_ini_key "$client_ini" db pass "${ILIAS_DB_PASSWORD}"
        set_ini_key "$client_ini" db name "$ILIAS_DB_NAME"
        set_ini_key "$client_ini" client access "$ILIAS_CLIENT_ACCESS"
        set_ini_key "$client_ini" language default "$ILIAS_DEFAULT_LANGUAGE"
        set_ini_key "$client_ini" session expire "$ILIAS_SESSION_EXPIRE"

        # Security (§7)
        set_ini_key "$client_ini" security password_min_length "8"
        set_ini_key "$client_ini" security password_require_uppercase "1"
        set_ini_key "$client_ini" security password_require_lowercase "1"
        set_ini_key "$client_ini" security password_require_number "1"
        set_ini_key "$client_ini" security login_lockout_attempts "5"
        set_ini_key "$client_ini" security login_lockout_time "900"

        # SSO (§13)
        set_ini_key "$client_ini" sso enabled "0"
        set_ini_key "$client_ini" sso saml_idp_metadata_url ""
        set_ini_key "$client_ini" sso saml_sp_entity_id "${ILIAS_HTTP_PATH}/login.php"

        chown "$WEB_USER:$WEB_USER" "$client_ini"
        chmod 660 "$client_ini"
        log "client.ini.php updated in place (db, access, language, session, security, sso)"
        return 0
    fi

    # No client.ini.php: ILIAS is not installed. Fabricating one from the
    # template here would be a lie that also silences the install gate - the next
    # start would see the file, conclude the site is installed, and never run
    # cli/setup.php install, even with ILIAS_AUTO_INSTALL=1. Setup creates this
    # file (with the [system] ids); until it has, there is nothing to patch.
    log "no client configuration at ${client_ini} - ILIAS is not installed, nothing to patch"
}

# ---------------------------------------------------------------------------
# 5. First installation
# ---------------------------------------------------------------------------
# The caller decides whether this is a first installation, because the order
# matters: setup must create client.ini.php itself (it writes the [system] ids
# too), and only afterwards does render_client_ini patch the keys we own.
# Rendering the file first and then asking "does it exist?" is how a container
# starts without ever installing ILIAS.
#
# The decision is opt-in (ILIAS_AUTO_INSTALL=1). A missing client.ini.php on its
# own is not a reason to install: after a restore from an older dump, a pointed
# volume, or a half-finished migration it is a symptom, and installing over it
# is a migration nobody asked for.
maybe_install() {
    [ "${1:-0}" = "1" ] || return 0
    [ -f "${APP_DIR}/cli/setup.php" ] || die "cli/setup.php is missing; this image does not contain an ILIAS 11 code tree."
    command -v su-exec >/dev/null 2>&1 || die "su-exec is missing; the setup cannot drop to ${WEB_USER}."

    # Not under ${ILIAS_DATA_DIR}: ILIAS 11's HasConfigReader::isConfigInRoot()
    # is a plain prefix comparison against ${APP_DIR}, so /var/www/ilias-data/...
    # counts as "in the webroot" and setup aborts with "Thou shall not put your
    # config file in the webroot!!". /opt/ecampus is outside that prefix.
    mkdir -p /opt/ecampus/tmp
    setup_json="/opt/ecampus/tmp/setup.json"
    envsubst '${ILIAS_CLIENT_ID} ${ILIAS_TIMEZONE} ${ILIAS_DB_HOST} ${ILIAS_DB_PORT} ${ILIAS_DB_NAME} ${ILIAS_DB_USER} ${ILIAS_DB_PASSWORD} ${ILIAS_DATA_DIR} ${ILIAS_HTTP_PATH} ${ILIAS_CLIENT_DESCRIPTION} ${ILIAS_SUPPORT_EMAIL} ${ILIAS_LOG_DIR}' \
        < "${TPL_DIR}/minimal-config.json" > "$setup_json"
    # Setup runs as ${WEB_USER}, so that user must be able to read it; 600 keeps
    # the database password out of every other account in the container.
    chown "$WEB_USER" "$setup_json"
    chmod 600 "$setup_json"

    log "no client configuration found: running cli/setup.php install"
    # Run as the web user, as the ILIAS installation guide requires, so the
    # directories setup creates are writable by the process that serves pages.
    su-exec "$WEB_USER" php "${APP_DIR}/cli/setup.php" install "$setup_json" --yes \
        || { rm -f "$setup_json"; die "ILIAS setup failed; see the output above."; }
    rm -f "$setup_json"

    warn "ILIAS created its default root account during installation. Log in immediately and change that password (ECAMPUS-ADMIN-CONFIG.md section 2.1); this container does not set it."
}

# ---------------------------------------------------------------------------
# 6. PHP limits and FPM pool
# ---------------------------------------------------------------------------
apply_php_settings() {
    ini="/usr/local/etc/php/conf.d/zz-ecampus.ini"
    {
        printf '; Generated by docker-entrypoint.sh - do not edit inside the container.\n'
        printf '; Values: ECAMPUS-ADMIN-CONFIG.md section 7.1.\n'
        printf 'memory_limit = %s\n'            "$PHP_MEMORY_LIMIT"
        printf 'upload_max_filesize = %s\n'     "$PHP_UPLOAD_MAX_FILESIZE"
        printf 'post_max_size = %s\n'           "$PHP_POST_MAX_SIZE"
        printf 'max_execution_time = %s\n'      "$PHP_MAX_EXECUTION_TIME"
        printf 'max_input_time = %s\n'          "$PHP_MAX_EXECUTION_TIME"
        printf 'max_input_vars = %s\n'          "$PHP_MAX_INPUT_VARS"
        printf 'display_errors = Off\n'
        printf 'log_errors = On\n'
        printf 'error_log = %s/php-errors.log\n' "$ILIAS_LOG_DIR"
        printf 'date.timezone = %s\n'           "$ILIAS_TIMEZONE"
        printf 'upload_tmp_dir = %s/tmp\n'      "$ILIAS_DATA_DIR"
        printf 'session.save_path = "%s/tmp"\n' "$ILIAS_DATA_DIR"
        printf 'session.gc_maxlifetime = %s\n'  "$ILIAS_SESSION_EXPIRE"
        printf 'session.cookie_secure = 1\n'
        printf 'session.cookie_httponly = 1\n'
        printf 'session.use_strict_mode = 1\n'
        printf 'opcache.enable = %s\n'          "$OPCACHE_ENABLED"
        printf 'opcache.enable_cli = 0\n'
        printf 'opcache.memory_consumption = %s\n'      "$OPCACHE_MEMORY_CONSUMPTION"
        printf 'opcache.max_accelerated_files = %s\n'   "$OPCACHE_MAX_ACCELERATED_FILES"
        printf 'opcache.interned_strings_buffer = 16\n'
        printf 'opcache.validate_timestamps = 1\n'
        printf 'opcache.revalidate_freq = 2\n'
        printf 'opcache.save_comments = 1\n'
        if [ "$SESSION_HANDLER" = "redis" ]; then
            printf 'session.save_handler = redis\n'
            printf 'session.save_path = "tcp://%s:%s"\n' "$REDIS_HOST" "$REDIS_PORT"
        fi
    } > "$ini"
    log "PHP limits applied: memory=${PHP_MEMORY_LIMIT} upload=${PHP_UPLOAD_MAX_FILESIZE} post=${PHP_POST_MAX_SIZE} exec=${PHP_MAX_EXECUTION_TIME}s input_vars=${PHP_MAX_INPUT_VARS}"
}

apply_fpm_settings() {
    conf="/usr/local/etc/php-fpm.d/www.conf"
    [ -f "$conf" ] || return 0
    set_pool() {
        key="$1"; value="$2"
        if grep -q "^${key}[[:space:]]*=" "$conf"; then
            sed -i "s|^${key}[[:space:]]*=.*|${key} = ${value}|" "$conf"
        else
            printf '%s = %s\n' "$key" "$value" >> "$conf"
        fi
    }
    set_pool listen "9000"
    set_pool pm "$PHP_FPM_PM"
    set_pool pm.max_children "$PHP_FPM_PM_MAX_CHILDREN"
    set_pool pm.start_servers "$PHP_FPM_PM_START_SERVERS"
    set_pool pm.min_spare_servers "$PHP_FPM_PM_MIN_SPARE_SERVERS"
    set_pool pm.max_spare_servers "$PHP_FPM_PM_MAX_SPARE_SERVERS"
    set_pool clear_env "no"
    log "PHP-FPM pool: ${PHP_FPM_PM}, max_children=${PHP_FPM_PM_MAX_CHILDREN}, listen=9000"
}

# ---------------------------------------------------------------------------
# 7. Plugins
# ---------------------------------------------------------------------------
ensure_plugins() {
    count="$(find "$PLUGIN_ROOT" -name plugin.php -type f 2>/dev/null | wc -l | tr -d ' ')"
    log "plugin root ready at ${PLUGIN_ROOT} (${count} plugin.php file(s))"
    if [ "${ILIAS_PLUGINS_SYNC:-0}" = "1" ]; then
        if [ -x /opt/ecampus/sync-plugins.sh ]; then
            log "ILIAS_PLUGINS_SYNC=1: applying the plugin manifest"
            /opt/ecampus/sync-plugins.sh --apply || warn "plugin sync failed; the previous plugin set is still in place"
        else
            warn "ILIAS_PLUGINS_SYNC=1 but /opt/ecampus/sync-plugins.sh is missing from the image"
        fi
    fi
}

# ---------------------------------------------------------------------------
# 8. Database settings (skills, competencies, certificates, portfolio, etc.)
# ---------------------------------------------------------------------------
# ILIAS stores most admin settings in the `settings` table (ECAMPUS-ADMIN-CONFIG.md
# sections 7-40), not in ini files. ilias-setup-roles.sql carries the full set
# with INSERT IGNORE so it can run after every install or redeploy without
# clobbering values an administrator changed in the UI.
#
# Runs only after cli/setup.php install succeeded: before that there is no
# settings table to insert into.
apply_db_settings() {
    sql="/opt/ecampus/sql/ilias-setup-roles.sql"
    [ -f "$sql" ] || { log "no SQL settings file at $sql: skipping database settings"; return 0; }
    [ -n "${ILIAS_DB_PASSWORD:-}" ] || { warn "ILIAS_DB_PASSWORD empty: cannot apply database settings"; return 0; }

    if command -v mysql >/dev/null 2>&1; then
        MYSQL_PWD="${ILIAS_DB_PASSWORD}" mysql \
            -h "${ILIAS_DB_HOST}" -P "${ILIAS_DB_PORT}" \
            -u "${ILIAS_DB_USER}" "${ILIAS_DB_NAME}" < "$sql" >/dev/null 2>&1 \
            && log "database settings applied from ${sql}" \
            || warn "database settings failed; run manually: mysql -h ${ILIAS_DB_HOST} -u ${ILIAS_DB_USER} ${ILIAS_DB_NAME} < ${sql}"
    else
        warn "mysql client not in image: database settings not applied"
    fi
}

# ---------------------------------------------------------------------------
# main
# ---------------------------------------------------------------------------
main() {
    preflight
    wait_for_db
    prepare_directories

    client_ini="${APP_DIR}/public/data/${ILIAS_CLIENT_ID}/client.ini.php"
    needs_install=0
    if [ ! -f "$client_ini" ]; then
        case "$ILIAS_AUTO_INSTALL" in
            1|true|TRUE|yes|on)
                needs_install=1
                ;;
            *)
                warn "no client configuration at ${client_ini} and ILIAS_AUTO_INSTALL is not 1: starting without installing ILIAS."
                warn "For a first deployment set ILIAS_AUTO_INSTALL=1 once, then turn it back off. Leaving it off is what stops a restart after a restore or a half-finished migration from running cli/setup.php install over that database."
                ;;
        esac
    fi

    render_ilias_ini
    maybe_install "$needs_install"
    render_client_ini
    apply_php_settings
    apply_fpm_settings
    ensure_plugins
    apply_db_settings
    log "starting: $*"
    exec "$@"
}

# Lets the configuration checks source this file and unit-test set_ini_key and
# carry_over_setup_block without starting a container (see .tmp/cfgtest).
if [ "${ILIAS_ENTRYPOINT_LIB_ONLY:-0}" = "1" ]; then
    return 0 2>/dev/null || true
else
    main "$@"
fi
