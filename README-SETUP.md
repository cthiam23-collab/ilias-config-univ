# 🎓 ABS University Business School - eCampus ILIAS Setup Guide

## Table of Contents

1. [Overview](#overview)
2. [Architecture](#architecture)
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

### Features Configured

- ✅ **Multi-language support**: French (primary), English, Arabic
- ✅ **User authentication**: Password-based (LDAP ready)
- ✅ **Course structure**: Business, Finance, Marketing, HR, International Business, Law, Economics
- ✅ **Assessment system**: Quizzes, exams, grading (0-20 scale)
- ✅ **Collaboration tools**: Forums, chat, wikis, groups
- ✅ **Content management**: SCORM, H5P, IMS packages
- ✅ **Media**: Video, audio, PDF generation
- ✅ **Communication**: Internal mail, notifications, news
- ✅ **Security**: HTTPS, GDPR compliance, account lockout, CAPTCHA
- ✅ **Search**: Lucene full-text search
- ✅ **Backup & export**: XML, SCORM, IMS formats
- ✅ **Admin roles**: Root Administrator + Co-Administrator

---

## Architecture

```
ecampus.abs-univ.com (HTTPS)
└── Docker / Coolify (Web Server)
    ├── nginx 1.25 (Reverse Proxy + PHP-FPM)
    │   └── PHP-FPM 8.3 (Application)
    ├── MySQL 8.0+ (Database: ilias_abs)
    ├── ILIAS 11.x (Application)
    │   ├── client.ini.php (Client conf)
    │   ├── minimal-config.json (Setup conf)
    │   └── ilServer.properties (RPC conf)
    └── MailHog / External SMTP (Email)
```

> **📋 Two Deployment Options**
>
> This repository supports two deployment methods:
> - **Docker / Coolify** — `docker-compose.yml`, `Dockerfile`, `nginx-ilias.conf`, `.env` (recommended)
> - **Bare-metal / Apache** — `apache-virtualhost.conf`, `ilias-cron.service`, `ilias-rpc.service`, `README-SETUP.md` steps (alternative)
>
> The architecture diagram above shows the **Docker / Coolify** stack. The bare-metal Apache setup uses Apache 2.4 + PHP-FPM + MariaDB 10.6+ per the installation steps below.

---

## Files Included

| File | Purpose |
|------|---------|
| `ilias.ini.php` | Main ILIAS global configuration |
| `client.ini.php` | Client-specific settings (ABS University) |
| `minimal-config.json` | CLI setup configuration (database, admin, etc.) |
| `ilServer.properties` | Java RPC server for Lucene search & PDF |
| `apache-virtualhost.conf` | Apache VirtualHost (HTTP + HTTPS) |
| `nginx-ilias.conf` | Nginx site config for Docker (PHP-FPM proxy) |
| `nginx.conf` | Base nginx configuration |
| `.htaccess` | Web server security, rewrites, caching |
| `ilias-setup-roles.sql` | SQL for roles, users, courses, categories |
| `ilias-cron.service` | systemd service for cron jobs |
| `ilias-crontab` | Fallback crontab configuration |
| `ilias-rpc.service` | systemd service for Java RPC server |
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
| Java | OpenJDK 17 or 21 LTS |
| Node.js | 16+ (for LESS compilation) |
| wkhtmltopdf | 0.12.6+ (PDF certificates) |
| ImageMagick | 6.9+ |
| Composer | Latest stable |

### PHP Extensions (Required)
`gd`, `dom`, `xsl`, `pdo`, `pdo_mysql`, `curl`, `json`, `simplexml`, `libxml`, `xml`, `zip`, `imagick`, `mbstring`, `intl`, `opcache`, `fileinfo`, `tokenizer`, `reflection`, `sodium`, `xmlwriter`, `xmlreader`

---

## Quick Setup

### Step 1: Install Dependencies

```bash
# Ubuntu/Debian
apt update && apt upgrade -y

# Install web server, database, PHP, Java
apt install -y apache2 mariadb-server php8.4 php8.4-{gd,mysql,pdo,curl,json,zip,mbstring,intl,xml,opcache,imagick,fileinfo,tokenizer} openjdk-17-jre-headless nodejs npm composer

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
CREATE USER 'ilias_abs'@'127.0.0.1' IDENTIFIED BY 'AbsUniDB2025!Secure';
GRANT ALL PRIVILEGES ON ilias_abs.* TO 'ilias_abs'@'127.0.0.1';
FLUSH PRIVILEGES;
EXIT;
```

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
# Copy minimal-config.json to a secure location
cp ilias-setup/minimal-config.json /var/www/config/ilias.json

# Run CLI setup
sudo -u www-data php /var/www/ilias/cli/setup.php --config /var/www/config/ilias.json
```

### Step 7: Run SQL for Roles & Users

```bash
# After ILIAS installation completes, run the roles SQL
mysql -u root -p ilias_abs < ilias-setup/ilias-setup-roles.sql
```

### Step 8: Configure Cron & RPC

```bash
# Install cron service
cp ilias-setup/ilias-cron.service /etc/systemd/system/
systemctl enable --now ilias-cron

# Install RPC service
cp ilias-setup/ilias-rpc.service /etc/systemd/system/
systemctl enable --now ilias-rpc

# Or use crontab instead of systemd:
# crontab -u www-data ilias-setup/ilias-crontab
```

### Step 9: Configure SSL & Restart

```bash
# Install Let's Encrypt (or use your preferred cert)
apt install -y certbot python3-certbot-apache
certbot --apache -d ecampus.abs-univ.com

# Restart Apache
systemctl restart apache2
```

---

## Roles & Administrator Accounts

### Pre-configured Accounts

| Login | Password | Role | Email |
|-------|----------|------|-------|
| `root` | `AbsUniRoot2025!` | Root Administrator (full access) | root@ecampus.abs-univ.com |
| `coadmin` | `AbsUniCoadmin2025!` | Co-Administrator (extended admin) | coadmin@ecampus.abs-univ.com |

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

- **Server tab**: Verify Java server connection
- **Languages tab**: Ensure French, English, Arabic are set up
- **Email tab**: Test SMTP connectivity
- **Cron Jobs tab**: Verify cron jobs are scheduled
- **Security tab**: Review password policy and session settings

### 2. Configure Java RPC Server

In **Administration → General Settings → Server → Java Server**:
1. Click "Create Configuration File"
2. Verify the settings match `ilServer.properties`
3. Restart the RPC service: `systemctl restart ilias-rpc`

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

| Job | Frequency | Purpose |
|-----|-----------|---------|
| Mail Queue | Every 10 min | Send pending internal emails |
| Task Reminders | Daily | Send task deadline notifications |
| Log Purge | Daily | Clean old log entries |
| Temp Cleanup | Daily | Remove temporary files |
| External Links | Weekly | Check broken external links |
| Web Links | Weekly | Check broken web link collections |
| Certificate Generation | On demand | Generate student certificates |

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
- Update Java (OpenJDK)

### Backup Commands

```bash
# Backup ILIAS files
tar -czf /backups/ilias-files-$(date +%Y%m%d).tar.gz /var/www/ilias/
tar -czf /backups/ilias-data-$(date +%Y%m%d).tar.gz /var/www/ilias-data/

# Backup database
mysqldump -u ilias_abs -p'ilias_pass' ilias_abs > /backups/ilias-db-$(date +%Y%m%d).sql

# Backup config
tar -czf /backups/ilias-config-$(date +%Y%m%d).tar.gz \
  /var/www/ilias/ilias.ini.php \
  /var/www/ilias-data/client.ini.php \
  /etc/php/8.4/apache2/php.ini
```

---

## Troubleshooting

### Common Issues

#### Java RPC Server Won't Start
```bash
# Check Java installation
java -version

# Check RPC logs
journalctl -u ilias-rpc -n 50

# Verify ilServer.properties
cat /var/www/ilias/Services/WebServices/RPC/lib/ilServer.properties
```

#### Lucene Search Not Working
1. Verify RPC service is running: `systemctl status ilias-rpc`
2. Check port 11111 is open: `netstat -tlnp | grep 11111`
3. In ILIAS Admin: Server → Java Server → Test Connection

#### Email Not Sending
1. Test SMTP: `telnet smtp.abs-univ.com 587`
2. Check mail logs: `tail -f /var/log/ilias/ilias.log`
3. Verify credentials in `client.ini.php`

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
