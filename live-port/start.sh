#!/bin/bash
# ===========================================================================
# eCampus ILIAS start wrapper (live image xfim-ilias:2.0.0)
# ---------------------------------------------------------------------------
# Extended version: also applies DB settings from Section 8
# (badges, calendar, mail, news, forums, blogs, chat, data collection,
# files, dashboard, voting, booking pool, GDPR, etc.)
# ===========================================================================
set -u

log() { printf '[ecampus] %s\n' "$*"; }

log "start wrapper: $(date -u +%Y-%m-%dT%H:%M:%SZ)"

# 1. Normalise client.ini.php (client, language, session, log, security, sso)
if [ -f /opt/ecampus/configure-client.php ]; then
    php /opt/ecampus/configure-client.php \
        || log "WARNING: client.ini normalisation failed; continuing with the entrypoint values"
else
    log "WARNING: /opt/ecampus/configure-client.php missing; client.ini left as the entrypoint wrote it"
fi

# 2. Apply DB settings (INSERT IGNORE — safe for existing UI values)
if [ -f /opt/ecampus/apply-db-settings.sh ]; then
    bash /opt/ecampus/apply-db-settings.sh \
        || log "WARNING: DB settings application failed; continuing anyway"
else
    log "WARNING: /opt/ecampus/apply-db-settings.sh missing; DB settings not applied"
fi

# 3. Run the image's own container-init.sh (global.php, plugin artifact,
#    admin account, chat, OIDC, footer)
if [ -f /usr/local/share/ilias/init/container-init.sh ]; then
    bash /usr/local/share/ilias/init/container-init.sh \
        || log "WARNING: container-init.sh failed; continuing with Apache"
else
    log "WARNING: /usr/local/share/ilias/init/container-init.sh missing"
fi

# 4. Verify plugin tree and rebuild classmap/plugin_data only if drifted
if [ -f /opt/ecampus/sync-plugins.sh ]; then
    bash /opt/ecampus/sync-plugins.sh --ensure \
        || log "WARNING: plugin sync reported drift; continuing with Apache"
fi

# 5. Hand over to Apache
log "handing over to Apache"
exec apache2-foreground
