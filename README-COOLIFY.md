# ===========================================================================
# ILIAS on Coolify - Deployment Guide
# ABS University Business School | ecampus.abs-univ.com
# ===========================================================================

## Overview

This package deploys ILIAS 11.x as a containerized stack on Coolify (Ubuntu VPS):

- **ilias-app**: PHP 8.3-FPM + ILIAS 11 application
- **ilias-nginx**: Nginx reverse proxy (port 8080 → Traefik)
- **mysql**: MySQL 8.0 (data persistence via volumes)
- **ilias-rpc**: Java 17 RPC server (Lucene search + PDF)
- **ilias-cron**: Scheduled tasks (mail, cleanup, reminders)
- **mailhog**: Internal SMTP for testing (swap for external SMTP in production)

## Quick Deploy to Coolify

### Option A: GitHub Repo Deploy (Recommended)

1. **Push this folder** to a Git repository:
   ```bash
   cd H:\FinancialManagement\ilias-setup
   git init
   git add .
   git commit -m "ILIAS 11.x eCampus config for ABS University"
   git branch -M main
   git remote add origin <your-repo-url>
   git push -u origin main
   ```

2. **In Coolify:**
   - Add new resource → Git repository
   - Select your repo and branch
   - Set environment variables (see below)
   - Set domain: `ecampus.abs-univ.com`
   - Click "Deploy"

3. **After deployment**, run the SQL setup:
   ```bash
   docker exec -i ilias-mysql mysql -u root -p"${MYSQL_ROOT_PASSWORD}" ilias_abs < ilias-setup-roles.sql
   ```

### Option B: Manual Docker Compose Deploy

1. **On your Ubuntu VPS:**
   ```bash
   # Install Coolify (if not already installed)
   mkdir -p coolify && cd coolify
   curl -fsSL https://coolify.io/install.sh | bash

   # Or pull & run directly
   docker compose up -d --build
   ```

2. **Set environment variables:**
   ```bash
   cp .env.example .env   # if you have one
   # Edit .env with your credentials
   ```

3. **Deploy:**
   ```bash
   docker compose up -d --build
   ```

4. **Wait for MySQL to be ready**, then run setup:
   ```bash
   sleep 30  # wait for MySQL init
   docker exec -i ilias-mysql mysql -u root -p"${MYSQL_ROOT_PASSWORD}" ilias_abs < ilias-setup-roles.sql
   ```

## Environment Variables

All variables are in `.env` — set them in Coolify UI under your resource settings:

| Variable | Default | Description |
|----------|---------|-------------|
| `ILIAS_DB_PASSWORD` | `AbsUniDb2025!xK9mPq` | MySQL password for ILIAS |
| `MYSQL_ROOT_PASSWORD` | `AbsUniRoot2025!Mn7vWz` | MySQL root password |
| `ILIAS_ADMIN_PASSWORD` | `AbsUniRoot2025!` | Root admin login password |
| `ILIAS_COADMIN_PASSWORD` | `AbsUniCoadmin2025!jR4t` | Co-admin login password |
| `ILIAS_DOMAIN` | `ecampus.abs-univ.com` | Your domain |
| `ILIAS_PROTOCOL` | `https` | HTTP protocol |
| `ILIAS_SMTP_HOST` | `mailhog` | SMTP server (use external in prod) |
| `ILIAS_SMTP_PORT` | `1025` | SMTP port |
| `ILIAS_SMTP_ENCRYPTION` | `none` | TLS/SSL encryption |
| `ILIAS_SMTP_USERNAME` | (empty) | SMTP username |
| `ILIAS_SMTP_PASSWORD` | (empty) | SMTP password |
| `ILIAS_MAIL_FROM_ADDRESS` | `noreply@ecampus.abs-univ.com` | Sender email |
| `ILIAS_BOUNCE_ADDRESS` | `bounce@ecampus.abs-univ.com` | Bounce handler |
| `ILIAS_MAINTENANCE_MODE` | `0` | Enable maintenance (`1` or `0`) |
| `ILIAS_LOG_LEVEL` | `WARNING` | Log level (DEBUG/INFO/WARNING) |
| `ILIAS_SETUP_PASS` | `AbsUni2025Setup!` | ILIAS setup/installation password |
| `ILIAS_REST_API_KEY` | `AbsUniRestBridge2025!xK9mPq` | REST Bridge API key (server-to-server calls) |
| `ILIAS_SAML_ENABLED` | `0` | Enable SAML SSO (`0` or `1`) |
| `ILIAS_SAML_IDP_ENTITY_ID` | — | Supabase SAML entity ID |
| `ILIAS_SAML_IDP_SSO_LOGIN_URL` | — | Supabase SAML SSO login URL |
| `ILIAS_SAML_IDP_X509_CERT` | — | Supabase X.509 signing certificate |
| `ILIAS_SAML_ATTR_LOGIN` | `uid` | SAML attribute → ILIAS login |
| `ILIAS_SAML_ATTR_FIRSTNAME` | `givenName` | SAML attribute → first name |
| `ILIAS_SAML_ATTR_LASTNAME` | `familyName` | SAML attribute → last name |
| `ILIAS_SAML_ATTR_EMAIL` | `email` | SAML attribute → email |
| `PHP_MAX_EXECUTION_TIME` | `600` | PHP max execution time (seconds) |
| `PHP_MEMORY_LIMIT` | `512M` | PHP memory limit |
| `PHP_UPLOAD_MAX_FILESIZE` | `256M` | PHP max upload file size |
| `PHP_POST_MAX_SIZE` | `256M` | PHP max POST size |

## Post-Deploy Checklist

### 1. Verify Services
```bash
docker compose ps
# All should show "running" status
```

### 2. Check ILIAS Installation
```bash
# View setup logs
docker logs ilias-app --tail 100

# Check MySQL connectivity
docker exec ilias-app php -r "
    \$conn = new mysqli('mysql', 'ilias_abs', getenv('ILIAS_DB_PASSWORD'), 'ilias_abs');
    echo \$conn->connect_error ? 'FAIL: ' . \$conn->connect_error : 'Connected OK';
"
```

### 3. Run SQL Setup (Roles + Users + Courses)
```bash
docker exec -i ilias-mysql mysql -u root -p"${MYSQL_ROOT_PASSWORD}" ilias_abs < ilias-setup-roles.sql
```

### 4. Verify Java RPC Server
```bash
docker logs ilias-rpc --tail 50
# Should show Java RPC server started
```

### 5. Check Nginx
```bash
docker exec ilias-nginx nginx -t  # config test
docker logs ilias-nginx
```

### 6. Access ILIAS
- Open `https://ecampus.abs-univ.com`
- Login as `root` / `AbsUniRoot2025!`
- Go to Administration → General Settings to finalize config

### 7. Configure External SMTP (Production)
Edit `.env`:
```
ILIAS_SMTP_HOST=smtp.abs-univ.com
ILIAS_SMTP_PORT=587
ILIAS_SMTP_ENCRYPTION=tls
ILIAS_SMTP_USERNAME=noreply@ecampus.abs-univ.com
ILIAS_SMTP_PASSWORD=YourSMTPPassword
```
Then: `docker compose up -d --force-recreate ilias-app ilias-cron`

### 8. Set Up DNS
Point `ecampus.abs-univ.com` to your VPS IP:
```
A record: ecampus.abs-univ.com → <VPS_IP>
```

### 9. SSL Certificate (via Coolify Traefik)
- Coolify auto-manages Let's Encrypt via Traefik
- Verify: `curl -I https://ecampus.abs-univ.com`
- Check cert: `echo | openssl s_client -servername ecampus.abs-univ.com -connect ecampus.abs-univ.com:443 2>/dev/null | openssl x509 -noout -dates`

## Credentials Summary

| Account | Login | Password | Purpose |
|---------|-------|----------|---------|
| Root Admin | `root` | `AbsUniRoot2025!` | Full system access |
| Co-Admin | `coadmin` | `AbsUniCoadmin2025!jR4t` | Extended admin (no client deletion) |
| MySQL Root | - | `AbsUniRoot2025!Mn7vWz` | Database root |
| MySQL ILIAS | `ilias_abs` | `AbsUniDb2025!xK9mPq` | ILIAS database user |

> **⚠️ Change all passwords after first login!**

## Docker Commands Reference

```bash
# View all logs
docker compose logs -f

# View specific service logs
docker logs -f ilias-app
docker logs -f ilias-mysql
docker logs -f ilias-rpc
docker logs -f ilias-nginx
docker logs -f ilias-cron

# Restart services
docker compose restart
docker compose restart ilias-app

# Rebuild after config changes
docker compose up -d --build

# Backup
docker exec ilias-mysql mysqldump -u root -p"${MYSQL_ROOT_PASSWORD}" ilias_abs > backup.sql
docker exec ilias-app tar czf /tmp/ilias-files.tar.gz -C /var/www/ilias .

# Enter containers
docker exec -it ilias-app sh
docker exec -it ilias-mysql bash

# Check resources
docker stats

# Clean up unused images
docker image prune -a
```

## Maintenance

### Update ILIAS
1. Pull new ILIAS version
2. Update `ILIAS_VERSION` in Dockerfile build args
3. Rebuild: `docker compose up -d --build ilias-app`
4. Run ILIAS upgrade in admin panel

### Backup Schedule
```bash
# Add to crontab (root)
0 3 * * 0 docker exec ilias-mysql mysqldump -u root -p'PASSWORD' ilias_abs > /backups/ilias-db-$(date +\%Y\%m\%d).sql
0 3 * * 0 tar czf /backups/ilias-files-$(date +\%Y\%m\%d).tar.gz -C /var/lib/coolify/volumes/ilias/app .
```

### Rotate Logs
```bash
docker compose exec ilias-app truncate -s 0 /var/www/ilias-data/logs/ilias.log
docker compose exec ilias-nginx truncate -s 0 /var/log/nginx/access.log
```

## Troubleshooting

### "Cannot connect to MySQL"
```bash
docker logs ilias-mysql --tail 50
docker compose exec mysql mysql -u root -p"${MYSQL_ROOT_PASSWORD}" -e "SHOW DATABASES;"
```

### Java RPC server won't start
```bash
docker logs ilias-rpc --tail 100
docker exec ilias-app ls -la /var/www/ilias/Services/WebServices/RPC/lib/
```

### Nginx returns 502
```bash
docker logs ilias-nginx --tail 50
docker exec ilias-nginx nginx -t
# Check PHP-FPM is running
docker logs ilias-app --tail 50
```

### ILIAS white screen
```bash
# Check PHP-FPM logs
docker logs ilias-app --tail 100
# Check ILIAS error logs
docker exec ilias-app cat /var/www/ilias-data/logs/errors/*.log
# Enable debug
docker exec ilias-app sed -i 's/WARNING/DEBUG/' /var/www/ilias/ilias.ini.php
```

### Search not working
```bash
docker exec ilias-rpc cat /var/www/ilias-data/logs/ilServer.log
# Restart RPC
docker compose restart ilias-rpc
```

## Architecture

```
                    Internet
                         |
                    Coolify Traefik
               (SSL/TLS + HTTPS)
                         |
              ecampus.abs-univ.com
                         |
              +----------+----------+
              |                     |
         ilias-nginx:8080    ilias-app (PHP-FPM)
              |                     |
              |          +----------+----------+
              |          |                     |
              |     mysql:3306           ilias-rpc
              |     ilias_abs              Java 17
              |     (InnoDB)           RPC:11111
              |                         (Lucene)
              |                     ilias-cron
              |                     (scheduled tasks)
              |
    /var/lib/coolify/volumes/ilias/
    ├── app/              → ILIAS application
    ├── data/             → uploads, files, cache
    ├── mysql/            → MySQL data
    ├── rpc/              → Lucene search index
    └── config/           → runtime config files
```

## Support

- **Admin**: admin@ecampus.abs-univ.com
- **Support**: support@ecampus.abs-univ.com
- **Co-Admin**: coadmin@ecampus.abs-univ.com

---

*ILIAS 11.x on Coolify | PHP 8.3 | MySQL 8.0 | Java 17 | Nginx*
*ABS University Business School - eCampus*
