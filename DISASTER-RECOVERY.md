# 🆘 eCampus Disaster Recovery Runbook
# ABS University Business School — ILIAS 11 at ecampus.abs-univ.com

## Purpose

This runbook tells an operator exactly how to restore the eCampus ILIAS
instance after a failure, using the automated backups produced by the
`ilias-backup` container. It is written to be followed by someone who has
**never seen this stack before**. No step is optional; skipping steps leaves
the restored instance in an inconsistent state.

> RTO (Recovery Time Objective): 4 hours
> RPO (Recovery Point Objective): 24 hours (one daily backup)

---

## 1. Prerequisites — gather before starting

You need all three of these. A database dump alone is not enough; ILIAS 11
will not boot without `client.ini.php` from `public/data` and uploaded files
from the external data dir.

| # | Item | Where to find it |
|---|------|------------------|
| 1 | Latest database dump | `ilias-backups:/backups/ilias-db-*.sql.gz` |
| 2 | Latest data archive | `ilias-backups:/backups/ilias-data-*.tar.gz` |
| 3 | Latest public-data archive | `ilias-backups:/backups/ilias-public-data-*.tar.gz` |
| 4 | `.env` file (secrets) | GitHub Secrets or the operations repository (`ECAMPUS-ADMIN-CONFIG.md`) |
| 5 | Coolify access / deploy credentials | Hostinger dashboard or Coolify UI |

If any of #1–#3 is missing or unreadable, stop — restore from the next newest
complete triplet. Never mix archives from different timestamps.

---

## 2. Verify backups before restore

Do not restore blindly. Validate each file first:

```bash
# On the host running Coolify
cd /var/lib/coolify/volumes/ilias/backups

# List available backups (newest first)
ls -lt ilias-db-*.sql.gz ilias-data-*.tar.gz ilias-public-data-*.tar.gz | head -20

# Verify gzip integrity for each archive you intend to use
gzip -t ilias-db-YYYYMMDDTHHMMSSZ.sql.gz
gzip -t ilias-data-YYYYMMDDTHHMMSSZ.tar.gz
gzip -t ilias-public-data-YYYYMMDDTHHMMSSZ.tar.gz

# Peek at the database dump header (should start with MySQL comments)
zcat ilias-db-*.sql.gz | head -5

# List contents of data archives (should contain ilias/ and public/data/)
tar -tzf ilias-data-*.tar.gz | head -10
tar -tzf ilias-public-data-*.tar.gz | head -10
```

If any `gzip -t` fails, that archive is truncated — use the next oldest set.

---

## 3. Full restore procedure (production)

This restores to the **production** environment. It assumes Coolify is
reachable and the Traefik network `coolify-traefik` exists.

### Step 3.1 — Stop the running stack (prevents data divergence)

```bash
# From the ilias-setup directory on the deploy host
cd /path/to/ilias-setup

# Stop all ILIAS services (keep volumes intact)
docker compose stop

# Verify containers are stopped
docker compose ps
```

### Step 3.2 — Restore the MySQL database

```bash
# Extract the database dump
cd /var/lib/coolify/volumes/ilias/backups
gunzip -k ilias-db-YYYYMMDDTHHMMSSZ.sql.gz   # -k keeps the .gz

# Restore into the running mysql container
docker compose exec -T mysql sh -c 'mysql -u root -p"$$MYSQL_ROOT_PASSWORD" ilias_abs' < ilias-db-YYYYMMDDTHHMMSSZ.sql

# Verify row counts (sanity check)
docker compose exec -T mysql sh -c 'mysql -u root -p"$$MYSQL_ROOT_PASSWORD" -e "SHOW TABLES;" ilias_abs | wc -l'
```

> If `MYSQL_ROOT_PASSWORD` is not set in `.env`, generate a new one, update
> `.env`, and restart MySQL with the new password before restoring.

### Step 3.3 — Restore the external data directory

```bash
# Extract to a temp location, then move into place
mkdir -p /tmp/ilias-restore
tar -xzf ilias-data-YYYYMMDDTHHMMSSZ.tar.gz -C /tmp/ilias-restore

# The archive contains the directory name (e.g. ilias-data/)
# Stop containers before overwriting live data
docker compose stop ilias-app ilias-nginx

# Replace the live data dir
rm -rf /var/lib/coolify/volumes/ilias/data/*
cp -a /tmp/ilias-restore/ilias-data/. /var/lib/coolify/volumes/ilias/data/

# Fix ownership (ILIAS runs as www-data inside the container)
chown -R 33:33 /var/lib/coolify/volumes/ilias/data   # 33 = www-data
chmod -R u+rwX /var/lib/coolify/volumes/ilias/data
```

### Step 3.4 — Restore public/data (contains client.ini.php)

```bash
tar -xzf ilias-public-data-YYYYMMDDTHHMMSSZ.tar.gz -C /tmp/ilias-restore

# Stop containers
docker compose stop ilias-app ilias-nginx

# Replace public/data
rm -rf /var/lib/coolify/volumes/ilias/app/public/data/*
cp -a /tmp/ilias-restore/public/data/. /var/lib/coolify/volumes/ilias/app/public/data/

chown -R 33:33 /var/lib/coolify/volumes/ilias/app/public/data
chmod -R u+rwX /var/lib/coolify/volumes/ilias/app/public/data
```

### Step 3.5 — Restore configuration files from git

The `.ini` templates, `docker-compose.yml`, `docker-entrypoint.sh`, and
nginx configs live in git. Check out the tagged commit that matches the
backup timestamp:

```bash
cd /path/to/ilias-setup
git log --oneline --since="2026-01-01" --until="2026-01-02"   # find commit near backup time
git checkout <commit-sha>
```

Then regenerate runtime configs:

```bash
cp .env.example .env
# Fill in ILIAS_DB_PASSWORD, MYSQL_ROOT_PASSWORD, ILIAS_ADMIN_PASSWORD, etc.
chmod 600 .env

docker compose up -d
```

The entrypoint regenerates `ilias.ini.php` and `client.ini.php` from templates
+ `.env` on first start.

### Step 3.6 — Start the stack and verify

```bash
docker compose up -d

# Wait for healthchecks to pass (up to 2 minutes)
docker compose ps
```

Expected output: all services show `healthy` or `running`.

### Step 3.7 — Post-restore smoke tests

| Test | Command | Expected result |
|------|---------|-----------------|
| App health | `curl -f https://ecampus.abs-univ.com/heartbeat.php` | HTTP 200 |
| Login page | `curl -I https://ecampus.abs-univ.com/login.php` | HTTP 200, `Set-Cookie` present |
| DB connectivity | `docker compose exec mysql mysql -e "SELECT 1;" ilias_abs` | `1` |
| File accessibility | `ls /var/lib/coolify/volumes/ilias/data/` | Non-empty directory tree |

If the login page returns HTTP 500 or the healthcheck fails, see §5.

---

## 4. Failover to staging

If production is unreachable and restore will take longer than RTO allows:

1. Deploy `docker-compose.staging.yml` to the staging domain
   (`staging.ecampus.abs-univ.com`)
2. Point DNS `ecampus.abs-univ.com` at the staging IP (Coolify / Hostinger DNS)
3. Restore the latest backup triplet onto staging (same procedure as §3)
4. Update Traefik router rule in `docker-compose.staging.yml` to serve the
   production domain temporarily
5. When production is restored, reverse the DNS change

---

## 5. Troubleshooting common restore failures

| Symptom | Likely cause | Fix |
|---------|-------------|-----|
| `mysqldump: access denied` | Wrong `MYSQL_PASSWORD` in `.env` | Update `.env`, restart mysql, re-run §3.2 |
| `client.ini.php not found` | `public/data` not restored | Re-run §3.4 |
| Healthcheck `unhealthy` | PHP-FPM socket missing | Wait 30s; if still failing, check `docker compose logs ilias-app` |
| Login redirects loop | Cookie domain mismatch in `client.ini.php` | Verify `http_path` matches restored domain |
| File uploads 403 | Wrong ownership on `ilias-data` | Re-run `chown -R 33:33` (§3.3) |

---

## 6. Runbook testing schedule

| Test | Frequency | Who |
|------|-----------|-----|
| Backup integrity check (`gzip -t` + archive listing) | Weekly | Operations |
| Full restore to staging (end-to-end) | Monthly | Operations |
| Production failover drill | Quarterly | Operations + Engineering |
| Runbook review (update after any config change) | On every deploy | Engineering |

Log every test in the operations repository. A runbook that has not been
executed is fiction.

---

## 7. Related documents

- `README-SETUP.md` — initial installation guide
- `README-COOLIFY.md` — Coolify deployment details
- `backup.sh` — the backup script that produces the files restored here
- `verify-config.sh` — pre-deploy config validation
- `ECAMPUS-ADMIN-CONFIG.md` — operations sheet (secrets, contacts, escalation)

---

*End of runbook. Version 1.0 — reviewed after production hardening (CI checks, Redis, CSP, staging).*
