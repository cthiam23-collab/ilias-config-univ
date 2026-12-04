#!/bin/sh
# ===========================================================================
# ILIAS Health Check Script
# Called by Docker HEALTHCHECK directive
# ===========================================================================

set -e

DB_HOST="${ILIAS_DB_HOST:-mysql}"
DB_PORT="${ILIAS_DB_PORT:-3306}"
DB_USER="${ILIAS_DB_USER:-ilias_abs}"
DB_PASSWORD="${ILIAS_DB_PASSWORD}"
DB_NAME="${ILIAS_DB_NAME:-ilias_abs}"
RPC_HOST="${ILIAS_RPC_HOST:-127.0.0.1}"
RPC_PORT="${ILIAS_RPC_PORT:-11111}"
PHP_FPM_SOCK="/run/php/php-fpm.sock"
DATA_DIR="/var/www/ilias-data"

# ------------------------------------------------------------------
# 1. PHP-FPM socket must exist and be accepting connections
# ------------------------------------------------------------------
if [ ! -S "$PHP_FPM_SOCK" ]; then
    echo "FAIL: PHP-FPM socket $PHP_FPM_SOCK not found"
    exit 1
fi

# ------------------------------------------------------------------
# 2. PHP-FPM process must be running
# ------------------------------------------------------------------
if ! pgrep -f "php-fpm" >/dev/null 2>&1; then
    echo "FAIL: PHP-FPM process not running"
    exit 1
fi

# ------------------------------------------------------------------
# 3. MySQL must be reachable AND responsive (actual query)
# ------------------------------------------------------------------
if command -v mysql >/dev/null 2>&1; then
    if ! mysql -h "$DB_HOST" -P "$DB_PORT" -u "$DB_USER" -p"$DB_PASSWORD" \
        -e "SELECT 1;" "$DB_NAME" >/dev/null 2>&1; then
        echo "FAIL: MySQL query failed"
        exit 1
    fi
elif command -v nc >/dev/null 2>&1; then
    if ! nc -z "$DB_HOST" "$DB_PORT" 2>/dev/null; then
        echo "FAIL: MySQL port not reachable"
        exit 1
    fi
else
    echo "FAIL: Neither mysql nor nc available for DB check"
    exit 1
fi

# ------------------------------------------------------------------
# 4. Java RPC server must be responding (if ILIAS is installed)
# ------------------------------------------------------------------
if [ -f "$DATA_DIR/config/ilias.ini.php" ]; then
    if command -v nc >/dev/null 2>&1; then
        if ! nc -z "$RPC_HOST" "$RPC_PORT" 2>/dev/null; then
            echo "FAIL: Java RPC server not responding on $RPC_HOST:$RPC_PORT"
            exit 1
        fi
    fi
fi

# ------------------------------------------------------------------
# 5. Disk space check — alert if data dir is > 90% full
# ------------------------------------------------------------------
if command -v df >/dev/null 2>&1; then
    USAGE_PCT=$(df -P "$DATA_DIR" 2>/dev/null | awk 'NR==2 {gsub("%",""); print $5}')
    if [ -n "$USAGE_PCT" ] && [ "$USAGE_PCT" -gt 90 ]; then
        echo "FAIL: Data directory usage at ${USAGE_PCT}% (>90% threshold)"
        exit 1
    fi
fi

# ------------------------------------------------------------------
# 6. ILIAS installation checks
# ------------------------------------------------------------------
if [ -f "/var/www/ilias/heartbeat.php" ]; then
    # ILIAS is installed — verify PHP can parse index.php
    if ! php -l /var/www/ilias/index.php > /dev/null 2>&1; then
        echo "FAIL: ILIAS index.php has PHP syntax errors"
        exit 1
    fi
elif [ -f "$DATA_DIR/config/ilias.ini.php" ]; then
    # ILIAS is configured but not fully installed
    exit 0
else
    # Not yet installed — that's OK during initial setup
    exit 0
fi

echo "OK: All health checks passed"
exit 0
