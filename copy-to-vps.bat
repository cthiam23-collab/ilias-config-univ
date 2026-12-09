@rem ===========================================================================
@rem copy-to-vps.bat  —  run on your Windows machine (Git Bash or cmd)
@rem ---------------------------------------------------------------------------
@rem Copies the updated ILIAS configuration files to the VPS for manual deploy.
@rem ===========================================================================
@echo off
setlocal

set VPS_USER=your-vps-user
set VPS_HOST=your-vps-ip-or-hostname
set REMOTE_DIR=/tmp/ilias-update

echo [copy] Creating remote directory...
ssh %VPS_USER%@%VPS_HOST% "mkdir -p %REMOTE_DIR%"

echo [copy] Copying files...
scp client.ini.php %VPS_USER%@%VPS_HOST%:%REMOTE_DIR%/
scp ilias-setup-roles.sql %VPS_USER%@%VPS_HOST%:%REMOTE_DIR%/
scp docker-entrypoint.sh %VPS_USER%@%VPS_HOST%:%REMOTE_DIR%/
scp .env.example %VPS_USER%@%VPS_HOST%:%REMOTE_DIR%/
scp Dockerfile %VPS_USER%@%VPS_HOST%:%REMOTE_DIR%/
scp deploy-ilias-update.sh %VPS_USER%@%VPS_HOST%:%REMOTE_DIR%/

echo [copy] Done. Now SSH into the VPS and run:
echo   ssh %VPS_USER%@%VPS_HOST%
echo   bash %REMOTE_DIR%/deploy-ilias-update.sh

endlocal
