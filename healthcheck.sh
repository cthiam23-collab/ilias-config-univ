#!/bin/sh
# ===========================================================================
# healthcheck.sh - container health for ilias-app
# ---------------------------------------------------------------------------
# Answers one question: can this container serve a page? Four checks, in order
# of what actually breaks on this host:
#   1. php-fpm is running and accepting on 9000,
#   2. the docroot is present (a broken image or a bad volume),
#   3. the database answers a query (a stopped db-* container),
#   4. the data volume is not full (logs and uploads both land there).
#
# The Java RPC probe the previous version ran is gone: this stack has no RPC
# container, and a check that always fails marks a healthy container unhealthy.
# Credentials are passed through MYSQL_PWD, never on the command line.
#
# Exit codes: 0 healthy, 1 unhealthy (the Docker HEALTHCHECK contract).
# ===========================================================================

set -eu

DB_HOST="${ILIAS_DB_HOST:-mysql}"
DB_PORT="${ILIAS_DB_PORT:-3306}"
DB_USER="${ILIAS_DB_USER:-ilias_abs}"
DB_NAME="${ILIAS_DB_NAME:-ilias_abs}"
DATA_DIR="${ILIAS_DATA_DIR:-/var/www/ilias-data}"
DOCROOT="${ILIAS_APP_DIR:-/var/www/ilias}/public"

fail() {
    printf 'FAIL: %s\n' "$*"
    exit 1
}

# 1. PHP-FPM
if ! pgrep -f 'php-fpm' >/dev/null 2>&1; then
    fail "php-fpm is not running"
fi
if ! nc -z 127.0.0.1 9000 2>/dev/null; then
    fail "php-fpm is not accepting connections on 127.0.0.1:9000"
fi

# 2. Docroot
[ -f "${DOCROOT}/index.php" ] || fail "docroot ${DOCROOT} has no index.php"
[ -d "${DOCROOT}/data" ] || fail "internal data directory ${DOCROOT}/data is missing"

# 3. Database (a query, not just an open port: a started-but-not-ready MySQL
#    accepts the connection and refuses the query).
#
#    Probed with PHP's PDO, the driver that serves the pages - not the `mysql`
#    client. Alpine's mysql-client is MariaDB's, and it cannot authenticate
#    against MySQL 8's default caching_sha2_password, so it reported a perfectly
#    healthy database as down and marked every container unhealthy. The password
#    is read from the environment, never from the command line.
if command -v php >/dev/null 2>&1; then
    [ -n "${ILIAS_DB_PASSWORD:-}" ] || fail "ILIAS_DB_PASSWORD is empty; cannot probe the database"
    php -r '
        $host = getenv("ILIAS_DB_HOST") ?: "mysql";
        $port = getenv("ILIAS_DB_PORT") ?: "3306";
        $name = getenv("ILIAS_DB_NAME") ?: "ilias_abs";
        $user = getenv("ILIAS_DB_USER") ?: "ilias_abs";
        $pass = getenv("ILIAS_DB_PASSWORD");
        try {
            $pdo = new PDO(
                "mysql:host={$host};port={$port};dbname={$name}",
                $user,
                $pass,
                [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION, PDO::ATTR_TIMEOUT => 5]
            );
            $pdo->query("SELECT 1");
        } catch (Throwable $e) {
            fwrite(STDERR, $e->getMessage() . "\n");
            exit(1);
        }
    ' >/dev/null 2>&1 \
        || fail "database ${DB_HOST}:${DB_PORT}/${DB_NAME} did not answer a query"
elif ! nc -z "$DB_HOST" "$DB_PORT" 2>/dev/null; then
    fail "database ${DB_HOST}:${DB_PORT} is unreachable"
fi

# 4. Disk
if command -v df >/dev/null 2>&1; then
    usage="$(df -P "$DATA_DIR" 2>/dev/null | awk 'NR==2 { gsub(/%/, "", $5); print $5 }')"
    if [ -n "${usage:-}" ] && [ "$usage" -gt 90 ]; then
        fail "data volume ${DATA_DIR} is ${usage}% full"
    fi
fi

printf 'OK: php-fpm, docroot, database and disk\n'
exit 0
