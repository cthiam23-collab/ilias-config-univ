#!/bin/bash
# ===========================================================================
# eCampus ILIAS start wrapper (live image xfim-ilias:2.0.0)
# ---------------------------------------------------------------------------
# The image entrypoint (docker-ilias-entrypoint) has already run by the time
# this script starts: it wrote public/data/<client>/client.ini.php and the PHP
# ini files. This wrapper then:
#
#   1. corrects the client.ini values the entrypoint template gets wrong
#      (display name, French default, 60-minute session) and syncs the setup
#      copy so the setup CLI reads the same database/language/session values;
#      (`is_installed` itself stays false on this layout - see README.md);
#   2. runs the image's own container-init.sh (global.php, plugin artifact,
#      admin account, chat, OIDC, footer);
#   3. verifies the plugin tree and rebuilds the classmap/plugin_data only if
#      it drifted (e.g. after a plugin was added to the Customizing volume);
#   4. hands over to Apache.
#
# A failure in 1-3 is logged and does not stop Apache: a wrong label is better
# than a down site, and the healthcheck still decides whether the container is
# fit to serve.
# ===========================================================================
set -u

log() { printf '[ecampus] %s\n' "$*"; }

log "start wrapper: $(date -u +%Y-%m-%dT%H:%M:%SZ)"

if [ -f /opt/ecampus/configure-client.php ]; then
    php /opt/ecampus/configure-client.php \
        || log "WARNING: client.ini normalisation failed; continuing with the entrypoint values"
else
    log "WARNING: /opt/ecampus/configure-client.php missing; client.ini left as the entrypoint wrote it"
fi

if [ -f /usr/local/share/ilias/init/container-init.sh ]; then
    bash /usr/local/share/ilias/init/container-init.sh \
        || log "WARNING: baked container-init.sh failed; continuing"
else
    log "WARNING: baked container-init.sh missing; skipping"
fi

if [ -f /opt/ecampus/sync-plugins.sh ]; then
    /opt/ecampus/sync-plugins.sh --ensure \
        || log "WARNING: plugin consistency check failed; see the [plugins] lines above"
else
    log "WARNING: /opt/ecampus/sync-plugins.sh missing; plugin classmap not verified"
fi

log "starting Apache"
exec apache2-foreground
