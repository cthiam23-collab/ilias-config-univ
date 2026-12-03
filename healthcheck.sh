# ===========================================================================
# ILIAS Health Check Script
# Called by Docker HEALTHCHECK directive
# ===========================================================================

#!/bin/sh
set -e

# Check if PHP-FPM process is running (Alpine: php-fpm8.3 or php-fpm)
if ! pgrep -f "php-fpm" >/dev/null 2>&1; then
    exit 1
fi

# Check if MySQL is reachable
if ! nc -z "${ILIAS_DB_HOST:-mysql}" "${ILIAS_DB_PORT:-3306}" 2>/dev/null; then
    exit 1
fi

# Check if ILIAS heartbeat file exists (indicates installation)
if [ -f "/var/www/ilias/heartbeat.php" ]; then
    # Run a quick PHP syntax check on index.php
    php -l /var/www/ilias/index.php > /dev/null 2>&1
    exit $?
fi

# If not installed, check that entrypoint completed
if [ -f "/var/www/ilias-data/config/ilias.ini.php" ]; then
    exit 0
fi

# If we get here, something is wrong
exit 1
