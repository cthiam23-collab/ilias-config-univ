# 🎓 ABS University Business School - eCampus ILIAS Setup Guide

## Table of Contents

1. [Overview](#overview)
2. [Architecture of this configuration set](#architecture-of-this-configuration-set)
3. [Files Included](#files-included)
4. [Server Requirements](#server-requirements)
5. [Quick Setup](#quick-setup)
6. [Detailed Installation](#detailed-installation)
7. [Roles & Administrator Accounts](#roles--administrator-accounts)
8. [Post-Installation](#post-installation)
9. [Cron Jobs](#cron-jobs)
10. [Maintenance](#maintenance)
11. [Troubleshooting](#troubleshooting)

---

## Overview

This package contains all configuration files needed to set up ILIAS (Open Source Learning Management System) for **ABS University Business School**'s eCampus at `ecampus.abs-univ.com`.

**This is the prepared configuration set, not the live instance.** Production runs
`xfim-ilias:2.0.0` (Apache, PHP 8.4) with `mariadb:10.11` and a chat service on
Coolify, deployed from `cthiam23-collab/ecampus.abs-univ.com`; nothing in this
repository produces it. The container stack described below — nginx + PHP-FPM +
`mysql:8.0` — is what `docker-compose.yml` here defines, and the bare-metal path
is an alternative to that, not to production. The comparison is in
`README-COOLIFY.md`, "This set vs. the live instance"; the production restore path
is `DISASTER-RECOVERY.md` Part B.

### Features to configure

These are capabilities the installation must be set up to use in
*Administration*; this repository ships the files, not the panel values, which
are database rows written by the panel (see `README-COOLIFY.md`, "What the files
configure — and what they do not").

- ✅ **Multi-language support**: French (primary), English, Arabic
- ✅ **User authentication**: Password-based (LDAP ready)
- ✅ **Course structure**: Business, Finance, Marketing, HR, International Business, Law, Economics
- ✅ **Assessment system**: Quizzes, exams, grading (0-20 scale)
- ✅ **Collaboration tools**: Forums, chat, wikis, groups
- ✅ **Content management**: SCORM, H5P, IMS packages
- ✅ **Media**: Video, audio, PDF generation
- ✅ **Communication**: Internal mail, notifications, news
- ✅ **Security**: HTTPS, GDPR compliance, account lockout, CAPTCHA
- ✅ **Search**: off until a contract exists (ECAMPUS-ADMIN-CONFIG.md §18.1); ILIAS 11 has no Lucene
- ✅ **Backup & export**: XML, SCORM, IMS formats
- ✅ **Admin roles**: Root Administrator + Co-Administrator

---

## Architecture of this configuration set

This is the stack `docker-compose.yml` defines, not the live one (see the scope
note under *Overview*). Replace the hostname below with the one you deploy it on.

```
<hostname you deploy it on> (HTTPS)
└── Docker / Coolify (Web Server)
    ├── nginx 1.27 (reverse proxy)
    │   └── PHP-FPM 8.3 (Application)
    ├── MySQL 8.0+ (Database: ilias_abs)
    ├── ILIAS 11.x (Application)
    │   ├── client.ini.php (8 sections: server, client, db, auth, ...)
    │   ├── ilias.ini.php (5 sections: server, clients, tools, log, https)
    │   └── minimal-config.json (setup input, outside the docroot)
    └── External SMTP relay (Email)
```

> **📋 Two Deployment Options**
>
> This repository supports two deployment methods:
> - **Docker / Coolify** — `docker-compose.yml`, `Dockerfile`, `nginx-ilias.conf`, `.env` (recommended)
> - **Bare-metal / Apache** — `apache-virtualhost.conf`, `ilias-cron.service` + `ilias-cron.timer`, `01-create-directories.sh`, `README-SETUP.md` steps (alternative)
>
> The architecture diagram above shows the **Docker / Coolify** stack. The bare-metal Apache setup uses Apache 2.4 + PHP-FPM + MariaDB 10.6+ per the installation steps below. Both are paths this repository defines; neither is the live production stack — see the scope note under *Overview*.

---

## Files Included

| File | Purpose |
|------|---------|
| `ilias.ini.php` | Main ILIAS global configuration |
| `client.ini.php` | Client-specific settings (ABS University) |
| `minimal-config.json` | CLI setup configuration (database, admin, etc.) |
| `plugins/plugins.tsv` | Plugin manifest: slot path, source, pinned ref, owner |
| `sync-plugins.sh` | `--check` / `--apply` / `--status` for the plugin manifest |
| `backup.sh` | Database + both data trees, verified and rotated |
| `apache-virtualhost.conf` | Apache VirtualHost (HTTP + HTTPS) |
| `nginx-ilias.conf` | Nginx site config for Docker (PHP-FPM proxy) |
| `nginx.conf` | Base nginx configuration |
| `.htaccess` | Web server security, rewrites, caching |
| `ilias-setup-roles.sql` | SQL for roles, users, courses, categories |
| `ilias-cron.service` | systemd service for cron jobs |
| `ilias-crontab` | Fallback crontab configuration |
| `ilias-cron.timer` | five-minute timer that drives `ilias-cron.service` |
| `01-create-directories.sh` | Directory creation script |
| `ABS-custom.variables.less` | Custom ABS University skin colors |
| `ilias.env` | Environment variables |
| `README-SETUP.md` | This file |
| `README-COOLIFY.md` | Coolify deployment guide |
| `docker-compose.yml` | Docker Compose service definitions |
| `Dockerfile` | Docker image build instructions |
| `.env` | Environment variables template |
| `healthcheck.sh` | Container health check script |
| `ilias-rest-bridge-jwt.php` | JWT-authenticated REST bridge for Supabase |
| `SAML-SETUP.md` | SAML SSO configuration guide (Supabase IdP) |

---

## Server Requirements

These are the bare-metal path's versions. The compose stack pins its own
(`php:8.3-fpm-alpine`, `mysql:8.0`, `nginx:1.27-alpine`). For production's stack,
see the scope note under *Overview*.

### Minimum
- **OS**: Ubuntu 22.04 LTS / Debian 12 / RHEL 8+
- **CPU**: Dual-core (2+ cores recommended)
- **RAM**: 4 GB (8+ GB recommended)
- **Storage**: 25 GB minimum (100+ GB recommended for content)
- **Bandwidth**: 100 Mbit/s

### Software
| Component | Required Version |
|-----------|-----------------|
| Web Server | Apache 2.4.x or nginx 1.12+ |
| PHP | 8.3 or 8.4 (with required extensions) |
| Database | MySQL 8.0+ or MariaDB 10.6+ |
| Node.js | 16+ (for LESS compilation) |
| wkhtmltopdf | 0.12.6+ (PDF certificates) |
| ImageMagick | 6.9+ |
| Composer | Latest stable |

### PHP Extensions (Required)
`gd`, `dom`, `xsl`, `pdo`, `pdo_mysql`, `curl`, `json`, `simplexml`, `libxml`, `xml`, `zip`, `imagick`, `mbstring`, `intl`, `opcache`, `fileinfo`, `tokenizer`, `reflection`, `sodium`, `xmlwriter`, `xmlreader`

---

## Quick Setup

Bare-metal Apache + MariaDB. The container path is `README-COOLIFY.md`.

### Step 1: Install Dependencies

```bash
# Ubuntu/Debian
apt update && apt upgrade -y

# Install web server, database, PHP, Java
apt install -y apache2 mariadb-server php8.4 php8.4-{gd,mysql,pdo,curl,json,zip,mbstring,intl,xml,opcache,imagick,fileinfo,tokenizer} nodejs npm composer

# Install wkhtmltopdf for PDF certificates
apt install -y wkhtmltopdf

# Enable Apache modules
a2enmod rewrite headers ssl proxy proxy_http
systemctl enable --now apache2 mariadb
```

### Step 2: Create Directories

```bash
# Make directories writable by root for script
chmod +x ilias-setup/01-create-directories.sh
bash ilias-setup/01-create-directories.sh
```

### Step 3: Copy Configuration Files

```bash
# Copy ILIAS config
cp ilias-setup/ilias.ini.php /var/www/ilias/
cp ilias-setup/client.ini.php /var/www/ilias-data/

# Copy PHP config (backup existing first!)
cp /etc/php/8.4/apache2/php.ini /etc/php/8.4/apache2/php.ini.backup
cp ilias-setup/php.ini /etc/php/8.4/apache2/php.ini

# Copy Apache VirtualHost
cp ilias-setup/apache-virtualhost.conf /etc/apache2/sites-available/ilias.conf
a2dissite 000-default.conf
a2ensite ilias.conf
```

### Step 4: Create Database

```bash
# Login to MariaDB
mysql -u root -p

# Run the setup queries
CREATE DATABASE ilias_abs CHARACTER SET utf8 COLLATE utf8_general_ci;
CREATE USER 'ilias_abs'@'127.0.0.1' IDENTIFIED BY '<choose-a-strong-password>';
GRANT ALL PRIVILEGES ON ilias_abs.* TO 'ilias_abs'@'127.0.0.1';
FLUSH PRIVILEGES;
EXIT;
```

Use the same value as `ILIAS_DB_PASSWORD` in `.env`. No password belongs in this
repository: a literal one here is a published one.

### Step 5: Install ILIAS Application

```bash
# Download ILIAS 11.x
cd /tmp
wget https://github.com/ILIAS-eLearning/ILIAS/releases/download/v11.4/ILIAS-11.4.tar.gz
tar -xzf ILIAS-11.4.tar.gz

# Copy ILIAS to installation directory
cp -r ILIAS-11.4/* /var/www/ilias/
rm -rf ILIAS-11.4

# Copy .htaccess
cp ilias-setup/.htaccess /var/www/ilias/public/
```

### Step 6: Run ILIAS Setup

```bash
# Copy the setup configuration outside the docroot and fill its ${...} placeholders
cp ilias-setup/minimal-config.json /var/www/config/ilias.json
chmod 600 /var/www/config/ilias.json

# ILIAS 11's install takes the configuration file as a positional argument.
# There is no --setup/--config form: 'cli/setup.php --help' lists the commands
# (install, update, status, build, achieve, migrate).
sudo -u www-data php /var/www/ilias/cli/setup.php install /var/www/config/ilias.json --yes
```

The configuration file stays outside the docroot and is kept for later updates.
Mail, languages, logging levels and the rest of the sheet are panel settings, not
setup fields.

### Step 7: Do not run the roles SQL

`ilias-setup-roles.sql` does not match ILIAS 11 (it writes `password` and
`auth_method`, where ILIAS has `passwd` and `auth_mode`, and its hashes are
placeholders). It is kept for reference only and carries a DO-NOT-RUN banner.

Roles, categories and accounts are created in the panel, or with
`apply-ecampus-coadmin.sh --accounts` from the operations repository. That script
re-reads every account it creates; this SQL file never did.

### Step 8: Configure Cron

```bash
# Install the timer and service (five-minute cadence, sheet §8)
cp ilias-setup/ilias-cron.service ilias-setup/ilias-cron.timer /etc/systemd/system/
systemctl daemon-reload
systemctl enable --now ilias-cron.timer
systemctl list-timers ilias-cron.timer

# Or use the crontab instead of systemd, never both:
# crontab -u www-data ilias-setup/ilias-crontab
```

ILIAS 11 has no Java RPC server, so there is no second service to install.

### Step 9: Configure SSL & Restart

```bash
# Install Let's Encrypt (or use your preferred cert)
apt install -y certbot python3-certbot-apache
certbot --apache -d <your-hostname>

# Restart Apache
systemctl restart apache2
```

On the live host `ecampus.abs-univ.com` and `www.ecampus.abs-univ.com` are served
by production's own Traefik router; request a certificate for those names only if
you are replacing production, otherwise give this install its own hostname.

---

## Roles & Administrator Accounts

### Accounts the installation needs

None of these exists yet: `root` is created by the setup wizard, `coadmin` by an
operator. No password is stored in this repository. ILIAS creates its root account during
setup and forces a password change at the first login; every other account is
created deliberately, with a password file on the host that is never committed
(`ecampus-accounts.tsv` and `apply-ecampus-coadmin.sh --accounts` in the
operations repository, ECAMPUS-ADMIN-CONFIG.md §2).

| Login | Role | Email |
|-------|------|-------|
| `root` | Root Administrator (full access) | root@abs-univ.com |
| `coadmin` | Co-Administrator (extended admin, no client deletion) | admin@abs-univ.com |

### Default Roles

1. **Administrator** (`admin`) - Full system access, can delete client
2. **Co-Administrator** (`coadmin`) - Most admin functions except client deletion
3. **Instructor/Teacher** - Can create/edit courses, manage participants, grade
4. **Student/User** - Can view courses, submit assessments, participate
5. **Guest** - Read-only access to public content
6. **Cron User** - System automated tasks only

> **⚠️ Note**: Change passwords immediately after first login!

---

## Post-Installation

### 1. Complete Setup in Admin Panel

After installation, log in as `root` and visit **Administration → General Settings**:

- **Server tab**: check absolute paths and the PDF renderer (ILIAS 11 has no Java RPC service)
- **Languages tab**: Ensure French, English, Arabic are set up
- **Email tab**: Test SMTP connectivity
- **Cron Jobs tab**: Verify cron jobs are scheduled
- **Security tab**: Review password policy and session settings

### 2. Search and PDF rendering

ILIAS 11 has no Java RPC server and no Lucene index, so there is nothing to
configure here: search stays off (ECAMPUS-ADMIN-CONFIG.md §18.1) and PDF output
uses the image's renderer configured under *Server → PDF Configuration*.
Generating one certificate is the only honest check of the renderer — an empty
PDF is the only symptom of a wrong path.

### 3. Set Up ABS University Skin

1. Copy `ABS-custom.variables.less` to `/var/www/ilias/Customizing/global/skin/ABS/`
2. Compile LESS: `lessc ABS-custom.variables.less > ABS-custom.css`
3. In ILIAS: **Administration → Layout and Styles → Add System Style → ABS**
4. Activate the ABS skin

### 4. Create Initial Courses

1. Navigate to the **ABS University eCampus** category
2. Create courses for each faculty:
   - Administration des Affaires
   - Finance
   - Marketing
   - Ressources Humaines
   - Commerce International
   - Droit des Affaires
   - Économie
3. Set course visibility, enrollment mode, and time periods

### 5. Test User Registration

1. Register a test student account
2. Verify email verification works
3. Log in and check dashboard
4. Test course enrollment
5. Test forum, chat, and assessment features

---

## Cron Jobs

### Via systemd (Recommended)

```bash
systemctl status ilias-cron    # Check status
systemctl restart ilias-cron   # Restart
journalctl -u ilias-cron -f    # Follow logs
```

### Via crontab (Alternative)

```bash
crontab -u www-data -e
# Add entries from ilias-crontab file
```

### Cron Jobs Run by ILIAS

ILIAS 11's CLI has exactly one scheduled entry point:

```bash
php /var/www/ilias/cli/cron.php run-jobs root abs
```

It runs every job that is due. The per-job frequencies (mail digest, log purge,
temp cleanup, link checks) are set in *Administration → Cron Jobs* and stored in
the database — they are not CLI subcommands, and a crontab that calls
`send-mail` or `purge-log-files` fails silently at every tick. The cadence of the
runner itself is five minutes (`ilias-cron.timer`, or the `ilias-cron` container
in the compose stack). Run one runner, never both.

---

## Maintenance

### Daily
- Monitor cron logs: `journalctl -u ilias-cron`
- Check ILIAS logs: `tail -f /var/log/ilias/ilias.log`
- Review error logs: `/var/log/ilias/errors/`

### Weekly
- Check disk usage: `df -h`
- Verify SSL certificate: `certbot certificates`
- Review user registrations
- Check backup completeness

### Monthly
- Update ILIAS (minor version)
- Update PHP
- Rotate log files
- Review database size
- Test restore from backup

### Backup Commands

On the container stack the backup is the `ilias-backup` service
(`docker compose exec ilias-backup /bin/sh /usr/local/bin/backup.sh`), which
writes database, `public/data` and the external data tree into `/backups/`. The
commands below are the bare-metal equivalent.

```bash
# Backup ILIAS files
tar -czf /backups/ilias-files-$(date +%Y%m%d).tar.gz /var/www/ilias/
tar -czf /backups/ilias-data-$(date +%Y%m%d).tar.gz /var/www/ilias-data/

# Backup database
mysqldump -u ilias_abs -p ilias_abs > /backups/ilias-db-$(date +%Y%m%d).sql   # -p prompts; no password in the shell history

# Backup config
# client.ini.php lives inside the docroot in ILIAS 11 (public/data/<client>/),
# and the uploaded files live outside it - a backup needs both.
tar -czf /backups/ilias-config-$(date +%Y%m%d).tar.gz \
  /var/www/ilias/ilias.ini.php \
  /var/www/ilias/public/data \
  /var/www/ilias-data \
  /etc/php/8.4/apache2/php.ini
```

---

## Troubleshooting

### Common Issues

#### Search Is Not Available
That is the configured state: ILIAS 11 has no Lucene and the sheet keeps search
off (§18.1). There is no RPC service to start and no port 11111 to open.

#### Email Not Sending
1. Test the relay: `openssl s_client -connect smtp.abs-univ.com:587 -starttls smtp`
2. Check the ILIAS log: `tail -f /var/log/ilias/ilias.log`
3. Re-check the mail settings in **Administration → General Settings → Mail** —
   they live in the database, not in `client.ini.php`.
4. Check SPF/DKIM/DMARC for the sender domain in `dns/`; a rejected sender still
   shows ILIAS reporting success.

#### File Upload Fails
1. Check `php.ini` upload limits: `upload_max_filesize`, `post_max_size`
2. Check data directory permissions: `ls -la /var/www/ilias-data/files/`
3. Verify disk space: `df -h`

#### White Screen / 500 Error
1. Check PHP error log: `tail -f /var/log/ilias/php-errors.log`
2. Check ILIAS error log: `tail -f /var/log/ilias/ilias.log`
3. Enable display_errors temporarily: `display_errors = On`
4. Check file permissions: all ILIAS files should be owned by web server user

#### LDAP Connection Issues
1. Verify LDAP server: `ldapsearch -x -H ldap://ldap.abs-univ.com -b "dc=abs-univ,dc=com"`
2. Check `client.ini.php` sso_* settings
3. Enable LDAP debug in ILIAS Admin

---

## Contact & Support

- **Admin Email**: admin@ecampus.abs-univ.com
- **Support Email**: support@ecampus.abs-univ.com
- **Co-Admin Email**: coadmin@ecampus.abs-univ.com

---

*Configuration generated for ABS University Business School eCampus*
*ILIAS Version: 11.x | PHP: 8.3/8.4 | Database: MySQL/MariaDB*
