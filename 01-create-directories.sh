#!/bin/bash
# ===========================================================================
# ILIAS directory structure - BARE-METAL install helper
# ---------------------------------------------------------------------------
# Run once as root before the ILIAS setup, on the Apache/systemd path described
# in README-SETUP.md. The Docker stack does not use this file: its entrypoint
# creates the same tree inside the containers and owns it with www-data.
#
# Layout this creates (ILIAS 11):
#   /var/www/ilias                        code (installed by the release tarball)
#   /var/www/ilias/public/data            client.ini.php, error logs
#   /var/www/ilias/public/Customizing     plugins and skins (profiles/*.tsv)
#   /var/www/ilias-data                   uploaded files, tmp, index, exports
#   /var/log/ilias                        ilias.log, cron.log
#
# What it deliberately does not create:
#   * a placeholder public/index.php - the release tarball brings the real one,
#     and a placeholder left behind is what makes a broken install look alive;
#   * a WebDAV .htpasswd - WebDAV is off (ECAMPUS-ADMIN-CONFIG.md section 12.3),
#     and a password file under the data directory is an authentication path
#     nobody is watching.
# ===========================================================================

set -euo pipefail

ILIAS_DIR="/var/www/ilias"
DATA_DIR="/var/www/ilias-data"
LOG_DIR="/var/log/ilias"
WEB_USER="www-data"

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
[ "$(id -u)" -eq 0 ] || die "run as root"
getent passwd "$WEB_USER" >/dev/null || die "user ${WEB_USER} does not exist"

echo "=== ILIAS directory structure (bare metal) ==="

echo "[1/5] application tree"
mkdir -p "${ILIAS_DIR}/public/data" "${ILIAS_DIR}/public/Customizing/global/plugins" "${ILIAS_DIR}/public/Customizing/global/skin"

echo "[2/5] external data tree"
for d in files images tmp index certificates exports imports config; do
    mkdir -p "${DATA_DIR}/${d}"
done
# webdav/ is created only if WebDAV is ever enabled (sheet section 12.3).

echo "[3/5] log directory"
mkdir -p "${LOG_DIR}"

echo "[4/5] ownership"
chown -R "${WEB_USER}:${WEB_USER}" \
    "${ILIAS_DIR}/public/data" \
    "${ILIAS_DIR}/public/Customizing" \
    "${DATA_DIR}" \
    "${LOG_DIR}"
# The code tree itself stays read-only for the web user; only the three
# writable trees above are owned by it. composer/root writes the classmap.

echo "[5/5] permissions"
chmod 2775 "${DATA_DIR}" "${ILIAS_DIR}/public/data" "${ILIAS_DIR}/public/Customizing"
chmod 2750 "${LOG_DIR}"
for d in files images tmp index certificates exports imports config; do
    chmod 2775 "${DATA_DIR}/${d}"
done

echo
echo "=== done ==="
cat <<'NEXT'
Next:
  1. install the ILIAS 11.4 release tarball into /var/www/ilias
     (see README-SETUP.md step 5);
  2. copy php.ini to the PHP configuration directory of the Apache module;
  3. copy ilias.ini.php to /var/www/ilias/ after replacing its ${...}
     placeholders (or let the Docker entrypoint render it);
  4. run:  sudo -u www-data php /var/www/ilias/cli/setup.php install /var/www/config/ilias.json
     ('install' takes the configuration file as an argument; there is no
     --setup/--config form in ILIAS 11);
  5. enable ilias-cron.timer, then verify with
     systemctl list-timers ilias-cron.timer.
NEXT
