#!/bin/bash
# ===========================================================================
# eCampus ILIAS cron wrapper (live image xfim-ilias:2.0.0)
# ---------------------------------------------------------------------------
# The image entrypoint writes /etc/cron.d/ilias with a 10-minute tick. The
# settings sheet asks for five minutes (section 8), and the per-job schedules
# decide which jobs are due; a 10-minute tick makes a five-minute job run at
# ten. This wrapper:
#
#   1. normalises the shared client.ini (the cron container mounts the same
#      public/data volume and its entrypoint overwrites the file too);
#   2. rewrites the tick to every five minutes;
#   3. verifies the plugin tree/classmap in this container, because plugin cron
#      hooks (H5PCron, SrLifeCycleManager, ...) must be autoloadable here too;
#   4. becomes cron.
#
# Failures are logged, not fatal: a missed tick is worse than a noisy log, but
# a cron container that refuses to start runs nothing at all.
# ===========================================================================
set -u

log() { printf '[ecampus-cron] %s\n' "$*"; }

log "cron wrapper: $(date -u +%Y-%m-%dT%H:%M:%SZ)"

if [ -f /opt/ecampus/configure-client.php ]; then
    php /opt/ecampus/configure-client.php \
        || log "WARNING: client.ini normalisation failed; continuing"
fi

if [ -f /etc/cron.d/ilias ]; then
    sed -i 's#^\*/10 #*/5 #' /etc/cron.d/ilias
    log "cron tick: $(grep -v '^#' /etc/cron.d/ilias | grep -v '^$' | head -1)"
else
    log "WARNING: /etc/cron.d/ilias missing; cron will start with no ILIAS job"
fi

if [ -f /opt/ecampus/sync-plugins.sh ]; then
    /opt/ecampus/sync-plugins.sh --ensure \
        || log "WARNING: plugin consistency check failed in the cron container"
fi

log "starting cron"
exec cron -f
