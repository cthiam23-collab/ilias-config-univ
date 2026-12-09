#!/bin/bash
# ===========================================================================
# apply-db-settings.sh  —  live port
# ---------------------------------------------------------------------------
# Applies the 185 ILIAS settings keys from Section 8 of ilias-setup-roles.sql
# to the running MariaDB container on the eCampus VPS.
#
# Uses INSERT IGNORE: values already changed by an administrator in the UI
# are never overwritten. Safe to run on every container start.
#
# Run on the VPS (root):
#   bash /opt/ecampus-live/apply-db-settings.sh
# ===========================================================================
set -euo pipefail

echo "[apply-db-settings] Finding containers..."
C="$(docker ps --format '{{.Names}}' | grep '^ilias-uukecqyq' | head -1)"
DB="$(docker ps --format '{{.Names}}' | grep '^db-uukecqyq' | head -1)"

[ -n "$C" ] || { echo "[FAIL] ilias container not running"; exit 1; }
[ -n "$DB" ] || { echo "[FAIL] db container not running"; exit 1; }

echo "[apply-db-settings] ilias=$C  db=$DB"

echo "[apply-db-settings] Copying ilias-setup-roles.sql into ilias container..."
docker cp /opt/ecampus-live/ilias-setup-roles.sql "$C:/tmp/ilias-setup-roles.sql"

echo "[apply-db-settings] Applying DB settings (INSERT IGNORE — safe)..."
docker exec "$C" bash -c "
    MYSQL_PWD=\${ILIAS_DB_PASSWORD} mysql \
        -h \${ILIAS_DB_HOST} -P \${ILIAS_DB_PORT} \
        -u \${ILIAS_DB_USER} \${ILIAS_DB_NAME} < /tmp/ilias-setup-roles.sql
" && echo "[apply-db-settings] DB settings applied successfully" || {
    echo "[FAIL] DB settings failed"
    exit 1
}

echo "[apply-db-settings] Verifying key settings..."
docker exec "$C" bash -c "
    MYSQL_PWD=\${ILIAS_DB_PASSWORD} mysql \
        -h \${ILIAS_DB_HOST} -P \${ILIAS_DB_PORT} \
        -u \${ILIAS_DB_USER} \${ILIAS_DB_NAME} \
        -e \"SELECT setting, value FROM settings WHERE client_id='abs' AND setting IN ('badges_enabled','calendar_enabled','mail_enabled','gdpr_enabled','voting_enabled','blogs_enabled','chat_enabled','data_collection_enabled','forums_enabled','files_enabled','dashboard_enabled') ORDER BY setting;\"
"

echo "[apply-db-settings] Done."
