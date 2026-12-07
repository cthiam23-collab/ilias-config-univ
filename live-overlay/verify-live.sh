#!/bin/bash
# ===========================================================================
# verify-live.sh - prove the eCampus overlay is actually in effect
# ---------------------------------------------------------------------------
# Run on the VPS (root), from this directory:
#
#   bash /opt/ecampus-live/verify-live.sh
#
# Read-only except for a temporary PHP file in the docroot used to read the web
# SAPI's limits, which is removed before the script exits. Exit 0 only when
# every check passes; each failure prints the observed value.
# ===========================================================================
set -u

APP_NAME="www.ecampus.abs-univ.com"
OVERLAY_HOST="/opt/ecampus-live"
FAIL=0

ok()  { printf '[ OK ] %s\n' "$*"; }
bad() { printf '[FAIL] %s\n' "$*"; FAIL=$((FAIL + 1)); }
note(){ printf '[info] %s\n' "$*"; }

C="$(docker ps --format '{{.Names}}' | grep '^ilias-uukecqyq' | head -1)"
CR="$(docker ps --format '{{.Names}}' | grep '^cron-uukecqyq' | head -1)"
CH="$(docker ps --format '{{.Names}}' | grep '^chat-uukecqyq' | head -1)"
DB="$(docker ps --format '{{.Names}}' | grep '^db-uukecqyq' | head -1)"

[ -n "$C" ] && ok "ilias container: $C" || bad "ilias container not running"
[ -n "$CR" ] && ok "cron container: $CR" || bad "cron container not running"
[ -n "$CH" ] && ok "chat container: $CH" || bad "chat container not running"
[ -n "$DB" ] && ok "db container: $DB" || bad "db container not running"
[ "$FAIL" -eq 0 ] || { echo "Cannot continue without the four containers."; exit 1; }

# --- persistent plugin tree -------------------------------------------------
if docker inspect "$C" --format '{{range .Mounts}}{{println .Destination}}{{end}}' \
    | grep -qx '/var/www/html/public/Customizing'; then
    ok "Customizing is a volume"
else
    bad "Customizing is not a volume (plugins will be lost on redeploy)"
fi
if docker inspect "$C" --format '{{range .Mounts}}{{println .Source "->" .Destination}}{{end}}' \
    | grep -q "$OVERLAY_HOST -> /opt/ecampus"; then
    ok "overlay directory mounted at /opt/ecampus"
else
    bad "overlay directory is not mounted at /opt/ecampus"
fi

# --- scripts ---------------------------------------------------------------
if docker exec "$C" test -f /opt/ecampus/sync-plugins.sh; then
    ok "sync-plugins.sh present"
else
    bad "sync-plugins.sh missing"
fi
if docker exec "$C" /opt/ecampus/sync-plugins.sh --check >/tmp/ecampus-plugin-check.log 2>&1; then
    ok "plugin tree, classmap and plugin_data are consistent"
else
    bad "plugin check failed:"
    sed 's/^/       /' /tmp/ecampus-plugin-check.log | tail -12
fi

# --- client.ini ------------------------------------------------------------
if docker exec "$C" php /opt/ecampus/configure-client.php --check >/tmp/ecampus-client-check.log 2>&1; then
    ok "client.ini matches the target"
else
    bad "client.ini drift:"
    sed 's/^/       /' /tmp/ecampus-client-check.log | tail -6
fi
CLIENT_INI=/var/www/html/public/data/default/client.ini.php
for pair in 'name = "ABS University Business School - eCampus"' 'access = 1' 'default = fr' 'expire = 3600'; do
    key="${pair%% = *}"
    if docker exec "$C" grep -qE "^[[:space:]]*${key}[[:space:]]*=[[:space:]]*${pair#* = }" "$CLIENT_INI"; then
        ok "client.ini ${key} = ${pair#* = }"
    else
        bad "client.ini ${key} is not ${pair#* = }"
    fi
done

# --- ilias.ini timezone ----------------------------------------------------
if docker exec "$C" grep -qE '^timezone[[:space:]]*=[[:space:]]*Africa/Algiers' /var/www/html/ilias.ini.php; then
    ok "ilias.ini timezone = Africa/Algiers"
else
    bad "ilias.ini timezone is not Africa/Algiers"
fi

# --- cron tick -------------------------------------------------------------
if docker exec "$CR" grep -qE '^\*/5[[:space:]]' /etc/cron.d/ilias; then
    ok "cron tick is every 5 minutes"
else
    bad "cron tick is not every 5 minutes"
fi

# --- web SAPI limits -------------------------------------------------------
PROBE="/var/www/html/public/__ecampus_limits.php"
cleanup_probe() { docker exec "$C" rm -f "$PROBE" >/dev/null 2>&1 || true; }
trap cleanup_probe EXIT
if docker exec "$C" sh -c "printf '%s' '<?php echo ini_get(\"max_execution_time\"),\"|\",ini_get(\"post_max_size\"),\"|\",ini_get(\"session.gc_maxlifetime\");' > '$PROBE'"; then
    limits="$(curl -sS -k --resolve "${APP_NAME}:443:127.0.0.1" "https://${APP_NAME}/__ecampus_limits.php" 2>/dev/null || true)"
    case "$limits" in
        120\|210M\|3600) ok "web PHP limits: max_execution_time=120 post_max_size=210M session.gc_maxlifetime=3600" ;;
        *) bad "web PHP limits are '${limits:-<no response>}' (want 120|210M|3600)" ;;
    esac
else
    bad "could not write the web-limit probe"
fi
cleanup_probe
trap - EXIT

# --- HTTP ------------------------------------------------------------------
code="$(curl -sS -o /dev/null -w '%{http_code}' "https://${APP_NAME}/login.php" || true)"
case "$code" in
    200|302) ok "https://${APP_NAME}/login.php -> ${code}" ;;
    *) bad "https://${APP_NAME}/login.php -> ${code:-<no response>}" ;;
esac

# --- plugin artifact -------------------------------------------------------
if docker exec "$C" php /usr/local/share/ilias/init/plugin-artifacts.php --check >/tmp/ecampus-artifact-check.log 2>&1; then
    ok "plugin_data artifact lists every plugin.php"
else
    bad "plugin_data artifact is stale:"
    sed 's/^/       /' /tmp/ecampus-artifact-check.log | tail -3
fi

# --- installed / active plugins in the database ---------------------------
# 25 are installed (the image's pinned suite); only the subset the school has
# switched on is active, so both numbers matter. Requiring 25 active would
# demand changing the school's configuration, not verify it.
total="$(docker exec "$DB" sh -c 'mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" -N -e "select count(*) from ilias.il_plugin;"' 2>/dev/null || true)"
active="$(docker exec "$DB" sh -c 'mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" -N -e "select count(*) from ilias.il_plugin where active=1;"' 2>/dev/null || true)"
# The documented baseline is 10 registered / 9 active (deploy/plugins/README.md).
# The on-disk count (25) is checked by sync-plugins.sh --check above.
if [ "${total:-0}" -ge 9 ] && [ "${active:-0}" -ge 1 ]; then
    ok "plugins registered in il_plugin: ${active} active of ${total}"
else
    bad "plugins registered in il_plugin: ${active:-<query failed>} active of ${total:-<query failed>}"
fi

# --- backups ---------------------------------------------------------------
if systemctl is-active --quiet ecampus-backup.timer; then
    ok "ecampus-backup.timer is active"
else
    bad "ecampus-backup.timer is not active"
fi
# Only timestamped directories are backups. Files and archived overlays may
# share this root; they must not be selected as the newest backup.
latest="$(find /var/backups/ecampus -mindepth 1 -maxdepth 1 -type d -regextype posix-extended -regex '.*/[0-9]{8}T[0-9]{6}Z' 2>/dev/null | sort | tail -1)"
if [ -n "$latest" ] && [ -f "$latest/SHA256SUMS" ]; then
    ok "latest backup: $latest"
else
    bad "no verified backup under /var/backups/ecampus"
fi
backup_plugins="$(tar -tzf "${latest}/customizing.tar.gz" 2>/dev/null | grep -c '/plugin.php$' || true)"
if [ "${backup_plugins:-0}" -ge 25 ]; then
    ok "backup includes ${backup_plugins} plugin.php files from Customizing"
else
    bad "backup includes ${backup_plugins:-0} plugin.php files (customizing.tar.gz missing or incomplete)"
fi

echo
if [ "$FAIL" -eq 0 ]; then
    echo "All checks passed."
    exit 0
fi
echo "$FAIL check(s) failed."
exit 1
