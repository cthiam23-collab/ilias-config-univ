#!/bin/bash
# ===========================================================================
# ILIAS Directory Structure Creation Script
# ABS University eCampus Setup
# Run as root or with appropriate permissions
# ===========================================================================

set -e

# Base paths
ILIAS_DIR="/var/www/ilias"
DATA_DIR="/var/www/ilias-data"
LOG_DIR="/var/log/ilias"

echo "=== Creating ILIAS Directory Structure ==="

# Create ILIAS directories
echo "[1/8] Creating ILIAS installation directories..."
mkdir -p "${ILIAS_DIR}/public"
mkdir -p "${ILIAS_DIR}/Customizing"
mkdir -p "${ILIAS_DIR}/Customizing/global"
mkdir -p "${ILIAS_DIR}/Customizing/global/skin"
mkdir -p "${ILIAS_DIR}/Customizing/global/skin/ABS"
mkdir -p "${ILIAS_DIR}/Customizing/plugins"
mkdir -p "${ILIAS_DIR}/components"
mkdir -p "${ILIAS_DIR}/Services"
mkdir -p "${ILIAS_DIR}/cli"

# Create data directories
echo "[2/8] Creating data directories..."
mkdir -p "${DATA_DIR}/files"
mkdir -p "${DATA_DIR}/images"
mkdir -p "${DATA_DIR}/logs"
mkdir -p "${DATA_DIR}/tmp"
mkdir -p "${DATA_DIR}/index"
mkdir -p "${DATA_DIR}/certificates"
mkdir -p "${DATA_DIR}/exports"
mkdir -p "${DATA_DIR}/imports"
mkdir -p "${DATA_DIR}/webdav"

# Create log directories
echo "[3/8] Creating log directories..."
mkdir -p "${LOG_DIR}/errors"

# Set ownership (adjust user/group as needed for your server)
echo "[4/8] Setting ownership (www-data:www-data)..."
chown -R www-data:www-data "${ILIAS_DIR}"
chown -R www-data:www-data "${DATA_DIR}"
chown -R www-data:www-data "${LOG_DIR}"

# Set permissions
echo "[5/8] Setting permissions..."
chmod 2775 "${DATA_DIR}"
chmod 2775 "${DATA_DIR}/files"
chmod 2775 "${DATA_DIR}/images"
chmod 2775 "${DATA_DIR}/logs"
chmod 2775 "${DATA_DIR}/tmp"
chmod 2775 "${DATA_DIR}/certificates"
chmod 2775 "${LOG_DIR}"
chmod 2775 "${LOG_DIR}/errors"

# Make config file writable during setup, then restrict after
echo "[6/8] Configuring file permissions..."
chmod 664 "${ILIAS_DIR}/ilias.ini.php"
chmod 664 "${DATA_DIR}/client.ini.php"

# Create .htpasswd for WebDAV
echo "[7/8] Creating WebDAV password file..."
htpasswd -cb "${DATA_DIR}/.htpasswd" webdav_user "$(openssl rand -base64 16)"
chown www-data:www-data "${DATA_DIR}/.htpasswd"
chmod 640 "${DATA_DIR}/.htpasswd"

# Create placeholder logo
echo "[8/8] Creating placeholder files..."
echo "ABS University" > "${DATA_DIR}/images/logo-text.txt"
echo "eCampus Configuration" > "${DATA_DIR}/images/README.txt"

# Create index.php placeholder
cat > "${ILIAS_DIR}/public/index.php" << 'EOF'
<?php
// ILIAS entry point - will be replaced by actual ILIAS installation
echo "ILIAS - ABS University eCampus";
?>
EOF

echo ""
echo "=== ILIAS Directory Structure Created Successfully ==="
echo ""
echo "Next steps:"
echo "1. Copy ILIAS files to ${ILIAS_DIR}"
echo "2. Copy ilias.ini.php and client.ini.php to the correct locations"
echo "3. Run the ILIAS setup (see README-SETUP.md for details)"
echo "4. Configure SSL certificate"
echo "5. Start Apache: systemctl start apache2"
echo "6. Start Java RPC: systemctl start ilias-rpc"
echo "7. Install cron: cp ilias-cron.service /etc/systemd/system/"
