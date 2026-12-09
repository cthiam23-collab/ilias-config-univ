#!/bin/bash
# ===========================================================================
# install-live-port.sh  —  install the eCampus live overlay on the VPS
# ---------------------------------------------------------------------------
# Installs /opt/ecampus-live/ with the extended configuration files and
# restarts the Coolify-rendered compose with the overlay applied.
#
# Run on the VPS (root).
# ===========================================================================
set -euo pipefail

OVERLAY_HOST="/opt/ecampus-live"
COMPOSE_DIR="/data/coolify/applications/uukecqyq579nmhuet94gop2u"

echo "[install] Creating $OVERLAY_HOST..."
install -d -m 0750 "$OVERLAY_HOST"

echo "[install] Copying overlay files..."
cp /tmp/live-port/* "$OVERLAY_HOST/"

echo "[install] Making scripts executable..."
chmod +x "$OVERLAY_HOST/start.sh" "$OVERLAY_HOST/start-cron.sh" "$OVERLAY_HOST/apply-db-settings.sh"

echo "[install] Backing up existing Coolify compose..."
cp "$COMPOSE_DIR/docker-compose.yaml" "$COMPOSE_DIR/docker-compose.yaml.bak-$(date -u +%Y%m%dT%H%M%SZ)"

echo "[install] Validating compose with overlay..."
docker compose \
    --project-directory "$COMPOSE_DIR" \
    -f "$COMPOSE_DIR/docker-compose.yaml" \
    -f "$OVERLAY_HOST/ecampus-overlay.yaml" config -q

echo "[install] Applying overlay (no rebuild)..."
docker compose \
    --project-directory "$COMPOSE_DIR" \
    -f "$COMPOSE_DIR/docker-compose.yaml" \
    -f "$OVERLAY_HOST/ecampus-overlay.yaml" up -d --no-build

echo "[install] Waiting for containers to be ready..."
sleep 10

echo "[install] Running verify-live.sh..."
bash "$OVERLAY_HOST/verify-live.sh"

echo "[install] Done."
