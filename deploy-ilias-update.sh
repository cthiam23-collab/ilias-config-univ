#!/bin/bash
# ===========================================================================
# deploy-ilias-update.sh  —  run on the VPS (Coolify host)
# ---------------------------------------------------------------------------
# Applies the updated ILIAS configuration files to the running container.
# Safe: uses INSERT IGNORE for DB settings, so it never clobbers values
# an administrator changed in the ILIAS UI.
# ===========================================================================
set -euo pipefail

echo "[deploy] Finding running ILIAS container..."
CONTAINER=$(docker ps --filter "ancestor=ilias-abs" --format "{{.ID}}" | head -1)
if [ -z "$CONTAINER" ]; then
    echo "[deploy] No container with image ilias-abs found. Listing containers:"
    docker ps --format "{{.Names}}  {{.Image}}"
    exit 1
fi
echo "[deploy] Using container: $CONTAINER"

echo "[deploy] Copying client.ini.php..."
docker cp /tmp/ilias-update/client.ini.php "$CONTAINER:/var/www/ilias/public/data/abs/client.ini.php"
docker exec "$CONTAINER" chown www-data:www-data /var/www/ilias/public/data/abs/client.ini.php
docker exec "$CONTAINER" chmod 660 /var/www/ilias/public/data/abs/client.ini.php

echo "[deploy] Restarting container to apply INI changes..."
docker restart "$CONTAINER"

# Wait for container to be ready
echo "[deploy] Waiting for container to be ready..."
sleep 10

echo "[deploy] Copying ilias-setup-roles.sql..."
docker cp /tmp/ilias-update/ilias-setup-roles.sql "$CONTAINER:/tmp/ilias-setup-roles.sql"

echo "[deploy] Applying DB settings (INSERT IGNORE — safe for existing values)..."
docker exec "$CONTAINER" bash -c "
    MYSQL_PWD=\${ILIAS_DB_PASSWORD} mysql \
        -h \${ILIAS_DB_HOST} -P \${ILIAS_DB_PORT} \
        -u \${ILIAS_DB_USER} \${ILIAS_DB_NAME} < /tmp/ilias-setup-roles.sql
" && echo "[deploy] DB settings applied successfully" || {
    echo "[deploy] WARNING: DB settings failed. Run manually:"
    echo "  docker exec $CONTAINER bash -c 'MYSQL_PWD=\$ILIAS_DB_PASSWORD mysql -h \$ILIAS_DB_HOST -P \$ILIAS_DB_PORT -u \$ILIAS_DB_USER \$ILIAS_DB_NAME < /tmp/ilias-setup-roles.sql'"
}

echo "[deploy] Verifying INI sections..."
docker exec "$CONTAINER" php -r "
    \$ini = parse_ini_file('/var/www/ilias/public/data/abs/client.ini.php', true);
    echo 'Sections: ' . implode(', ', array_keys(\$ini)) . PHP_EOL;
"

echo "[deploy] Done."
