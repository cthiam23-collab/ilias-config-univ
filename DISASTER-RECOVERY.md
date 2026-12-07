# 🆘 eCampus Disaster Recovery Runbook
# ABS University Business School — ILIAS 11 at ecampus.abs-univ.com

## Which stack this restores

Two different stacks exist, and this runbook used to describe only one of them
while calling it "production". Read this table before running anything:

| | prepared configuration set (this repository) | live production |
| --- | --- | --- |
| containers | `ilias-app`, `ilias-nginx`, `mysql`, `ilias-cron`, `ilias-backup`, `mailhog` | `ilias-…`, `cron-…`, `chat-…`, `db-…` — Coolify appends the deployment stamp |
| volumes | `ilias-data`, `ilias-public`, `ilias-public-data`, `ilias-customizing`, `ilias-mysql`, `ilias-backups` | `uukecqyq579nmhuet94gop2u_iliasdata`, `_publicdata`, `_customizing`, `_db-data` |
| database | `mysql:8.0`, database `ilias_abs` | `mariadb:10.11`, database `ilias` |
| web server | `nginx:1.27-alpine` + PHP-FPM | Apache + mod_php inside `xfim-ilias:2.0.0` |
| document root | `/var/www/ilias/public` | `/var/www/html/public` |
| backups | `ilias-backup` container → `ilias-backups:/backups/ilias-*.…` | `ecampus-backup.timer` → `/var/backups/ecampus/<UTC stamp>/` |

**Sections 1–6 restore the prepared set only.** None of those service names,
volume names or paths exist on the live host, and following them there would
restore into a stack nobody runs.

**Section 7 is the production restore** — the stack that serves
`www.ecampus.abs-univ.com`. The authoritative operator copy of that procedure is
`deploy/ecampus/README.md` in `cthiam23-collab/ecampus.abs-univ.com`, together
with `backup-vps.sh`, `verify-live.sh` and `candidate-check.sh` in the same
directory. Use this section to know the names and the order; use those files for
the scripts.

> RTO (Recovery Time Objective): 4 hours
> RPO (Recovery Point Objective): 24 hours (one daily backup at 03:30 UTC)

---

# Part A — the prepared configuration set

## 1. Prerequisites — gather before starting

You need all three of these. A database dump alone is not enough; ILIAS 11 will
not boot without `client.ini.php` from `public/data` and uploaded files from the
external data dir.

| # | Item | Where to find it |
|---|------|------------------|
| 1 | Latest database dump | volume `ilias-backups`, file `ilias-db-*.sql.gz` |
| 2 | Latest data archive | volume `ilias-backups`, file `ilias-data-*.tar.gz` |
| 3 | Latest public-data archive | volume `ilias-backups`, file `ilias-public-data-*.tar.gz` |
| 4 | `.env` (secrets) | the host's own secret store or the operations repository (`ECAMPUS-ADMIN-CONFIG.md`) — never a git checkout |
| 5 | Coolify access, if this set is deployed through Coolify | Coolify UI |

If any of #1–#3 is missing or unreadable, stop — restore from the next newest
complete triplet. Never mix archives from different timestamps.

## 2. Verify backups before restore

The backups live in a named volume, so read them through the container that
writes them rather than through a host path (a Coolify host has no
`/var/lib/coolify/volumes/...`):

```bash
# from the directory that holds docker-compose.yml (compose project "ilias-ecampus")
docker compose exec ilias-backup ls -lt /backups | head -20

# gzip integrity for the three files you intend to use
docker compose exec ilias-backup sh -c 'gzip -t /backups/ilias-db-YYYYMMDDTHHMMSSZ.sql.gz'
docker compose exec ilias-backup sh -c 'gzip -t /backups/ilias-data-YYYYMMDDTHHMMSSZ.tar.gz'
docker compose exec ilias-backup sh -c 'gzip -t /backups/ilias-public-data-YYYYMMDDTHHMMSSZ.tar.gz'

# the dump starts with SQL comments, the archives list their top directory
docker compose exec -T ilias-backup sh -c 'zcat /backups/ilias-db-*.sql.gz | head -5'
docker compose exec -T ilias-backup sh -c 'tar -tzf /backups/ilias-data-*.tar.gz | head -3'
docker compose exec -T ilias-backup sh -c 'tar -tzf /backups/ilias-public-data-*.tar.gz | head -3'
```

`backup.sh` writes `ilias-data-*.tar.gz` with a top-level `ilias-data/` member
and `ilias-public-data-*.tar.gz` with a top-level `data/` member; the restore
below relies on that.

If any `gzip -t` fails, that archive is truncated — use the next oldest set.

## 3. Restore the prepared set — not production

This restores the stack `docker-compose.yml` in this repository defines. It is
**not** the live instance (see Section 7). It assumes the `ilias-ecampus` compose
project is present on the host and its volumes exist.

### Step 3.1 — Stop the application tier

```bash
docker compose stop ilias-app ilias-nginx ilias-cron
docker compose ps
```

Leave `mysql` running: 3.2 restores into it. Leave `ilias-backup` running as
well, or read the archives from the `ilias-backups` volume with a throwaway
container.

### Step 3.2 — Restore the MySQL database

```bash
docker compose exec -T ilias-backup sh -c \
  'zcat /backups/ilias-db-YYYYMMDDTHHMMSSZ.sql.gz' \
  | docker compose exec -T mysql sh -c \
      'exec mysql -uroot -p"$MYSQL_ROOT_PASSWORD" "${ILIAS_DB_NAME:-ilias_abs}"'

# sanity check: the ILIAS tables exist
docker compose exec -T mysql sh -c \
  'exec mysql -uroot -p"$MYSQL_ROOT_PASSWORD" -e "SELECT COUNT(*) FROM usr_data;" "${ILIAS_DB_NAME:-ilias_abs}"'
```

`backup.sh` dumps one database (not `--all-databases`), so the database name is
passed explicitly. `mysqldump` emits `DROP TABLE IF EXISTS`, so the restore is
repeatable.

### Step 3.3 — Restore the external data directory

The archive holds `ilias-data/`; the volume mounts at `/var/www/ilias-data`, so
strip the leading component. This replaces the volume's contents — that is the
point of a restore.

```bash
# `cat`, not `zcat`: tar -xz decompresses, so the stream must stay gzipped
docker compose exec -T ilias-backup sh -c \
  'cat /backups/ilias-data-YYYYMMDDTHHMMSSZ.tar.gz' \
  | docker run --rm -i -v ilias-ecampus_ilias-data:/target alpine:3.20 sh -c \
      'find /target -mindepth 1 -delete && tar -xzpf - -C /target --strip-components=1 --numeric-owner'
```

### Step 3.4 — Restore public/data (contains `client.ini.php`)

The archive holds `data/`, the volume mounts at `/var/www/ilias/public/data`:

```bash
docker compose exec -T ilias-backup sh -c \
  'cat /backups/ilias-public-data-YYYYMMDDTHHMMSSZ.tar.gz' \
  | docker run --rm -i -v ilias-ecampus_ilias-public-data:/target alpine:3.20 sh -c \
      'find /target -mindepth 1 -delete && tar -xzpf - -C /target --strip-components=1 --numeric-owner'
```

`--numeric-owner` keeps the ownership the live tree had (`www-data`, uid 33, in
this image), so no `chown -R 33:33` guess is needed. If a host reports the wrong
owner anyway, compare with `stat -c '%u:%g'` on a known file rather than
changing the whole tree blindly.

### Step 3.5 — Configuration and secrets

Configuration comes from git, secrets from the host's store — never from a
backup:

```bash
git -C /path/to/ilias-setup checkout <commit-that-was-deployed>
cp /path/to/secrets/.env .env && chmod 600 .env    # ILIAS_DB_PASSWORD, MYSQL_ROOT_PASSWORD
```

`docker-entrypoint.sh` renders `ilias.ini.php` and patches `client.ini.php`
(`[db]`, `[client] access`, `[language] default`, `[session]`) on start. It does
not write administration settings: those are database rows, restored by 3.2.

### Step 3.6 — Start and verify

```bash
docker compose up -d
docker compose ps                       # expect healthy/running
docker compose exec ilias-app /healthcheck.sh
```

### Step 3.7 — Smoke tests

| Test | Command | Expected |
|------|---------|----------|
| App health | `docker compose exec ilias-app /healthcheck.sh` | `OK: php-fpm, docroot, database and disk` |
| Login page | `curl -sSI -H 'Host: www.ecampus.abs-univ.com' http://127.0.0.1:8080/login.php` | `200` or `302`, never `502` |
| DB connectivity | `docker compose exec -T mysql sh -c 'exec mysql -uroot -p"$MYSQL_ROOT_PASSWORD" -e "SELECT 1;" "${ILIAS_DB_NAME:-ilias_abs}"'` | `1` |
| Restored files | `docker compose exec ilias-app ls /var/www/ilias-data` | non-empty tree |

If the login page returns 500 or the healthcheck fails, see Section 5.

## 4. Failover to staging — prepared set only

`docker-compose.staging.yml` belongs to this prepared set; it is not a
production failover mechanism for the live stack (production failover is a Coolify
redeploy plus DNS, Section 7). Within this set:

1. Deploy `docker-compose.staging.yml` to `staging.ecampus.abs-univ.com`.
2. Point DNS at the staging host (Coolify / Hostinger DNS).
3. Restore the latest triplet there with Section 3, using a staging `.env`
   (`--env-file`) — never the production database credentials.
4. Reverse the DNS change once production is back.

## 5. Troubleshooting the prepared-set restore

| Symptom | Likely cause | Fix |
|---------|-------------|-----|
| `Access denied` from `mysql` | wrong `MYSQL_ROOT_PASSWORD` / `ILIAS_DB_PASSWORD` | fix `.env`, `docker compose up -d mysql`, re-run 3.2 |
| `client.ini.php not found` | `public/data` not restored | re-run 3.4 |
| healthcheck unhealthy | PHP-FPM not up yet | wait 30 s, then `docker compose logs ilias-app` |
| login redirects to `error.php` | `HTTP_HOST` not in `http_path`/`allowed_hosts` | use the real host header (3.7) or fix `ILIAS_DOMAIN` |
| uploads 403 | ownership lost in the restore | check `stat -c '%u:%g'` inside the app container; the archive already carries ownership |

## 6. Restore drills

| Test | Frequency | Who |
|------|-----------|-----|
| `gzip -t` + archive listing of the newest triplet | Weekly | Operations |
| Full restore of the prepared set into a scratch project | Monthly | Operations |
| Production restore drill against an isolated copy (`candidate-check.sh` builds one) | Quarterly | Operations + Engineering |
| Runbook review after any compose or volume change | On every deploy | Engineering |

Log every drill in the operations repository. A runbook that has not been
executed is fiction.

---

# Part B — the live production stack

## 7. Restoring live production

Production is application `uukecqyq579nmhuet94gop2u` on the Coolify host
`179.67.196.149`: composition `deploy/docker-compose.yaml` from
`cthiam23-collab/ecampus.abs-univ.com`, image `xfim-ilias:2.0.0` (Apache +
PHP 8.4), database `mariadb:10.11`, four containers (`ilias`, `cron`, `chat`,
`db`).

### 7.1 What the backup contains

`ecampus-backup.timer` runs `/usr/local/sbin/ecampus-backup.sh
uukecqyq579nmhuet94gop2u` daily at 03:30 UTC into
`/var/backups/ecampus/<UTC stamp>/`:

| File | Contents |
| --- | --- |
| `mariadb-all.sql.gz` | `mariadb-dump --all-databases --single-transaction --routines --events`; the database that matters is `ilias`, and the file also carries the `mysql`/`sys` system databases |
| `iliasdata.tar.gz` | the `iliasdata` volume, `/var/iliasdata/ilias` (uploads, certificates, exports, chat `server.cfg`/`client.cfg`) |
| `public-data.tar.gz` | the `publicdata` volume, `/var/www/html/public/data` (`client.ini.php`, `global.php`, logs) |
| `customizing.tar.gz` | the `customizing` volume, present only while that volume is mounted; the manifest then says `customizing=volume` |
| `manifest.txt` | `created_utc`, `compose_project`, the two container names, `compose_config`, `customizing=volume\|image-owned` |
| `SHA256SUMS` | sums of every file above |

Newest verified example: `20261207T092158Z` (60 MB, 25 `plugin.php` in
`customizing.tar.gz`). Retention is `BACKUP_RETENTION_DAYS` — 14 by default in
`backup-vps.sh`, and the installed `ecampus-backup.service` sets `7`. The timer is
`OnCalendar=*-*-* 03:30:00 UTC` with `Persistent=true`, so a missed run happens
at the next boot rather than being skipped.

> **Provenance check (2026-12-07), newest set `20261207T092158Z`:** `sha256sum -c
> SHA256SUMS` passes; the dump carries 1,202 `CREATE TABLE` statements, of which
> 1,172 are the `ilias` schema and the rest `mysql`/`sys`; the `awk` slice in 7.5
> selects exactly those 1,172, contains no `mysql.user` rows and no `GRANT`
> lines; the archives list `./default/…` (`iliasdata`) and `./config/…`
> (`public-data`).
>
> **Drilled end-to-end 2026-12-07** against an isolated Docker engine on a machine
> with headroom, not the production host: the corrected slice loaded 1,172 tables
> and 3 `usr_data` rows into a blank MariaDB 10.11; the restored `client.ini.php`
> is byte-identical to production (same sha256, owner `33:33`, mode `640`); the
> restored volumes carry 161 `iliasdata` files, 7 `public-data` files and 25
> `plugin.php`. The drill found two defects, fixed in 7.5 and 7.6: the dump's
> prologue must be kept, and the archives must not be decompressed twice. An
> earlier attempt on the production host was killed by memory pressure (32 GB,
> swap exhausted) — do not run a drill there.

Not in the backup, and needed as well: the image `xfim-ilias:2.0.0` on the host,
the compose file (Coolify holds it; the repository is the source), the
`/opt/ecampus-live` overlay (rollback copy of the scripts in
`deploy/ecampus/`), and the Coolify `.env` (recreated from the panel on deploy).

### 7.2 Resolve the live names

Container names carry the deployment stamp, and volumes carry the project
prefix, so look them up instead of copying an old name:

```bash
APP=/data/coolify/applications/uukecqyq579nmhuet94gop2u
VOL=uukecqyq579nmhuet94gop2u

docker compose --project-directory "$APP" ps
docker volume ls --format '{{.Name}}' | grep "^${VOL}_"   # iliasdata publicdata customizing db-data
docker image ls xfim-ilias                                  # 2.0.0 must be present
systemctl status ecampus-backup.timer                       # backups are still being taken
```

### 7.3 Verify the backup before touching anything

```bash
B=/var/backups/ecampus/20261207T092158Z          # pick the newest complete set
cd "$B" && sha256sum -c SHA256SUMS
gzip -t mariadb-all.sql.gz
tar -tzf iliasdata.tar.gz | head -3                # ./, ./default/, ...
tar -tzf public-data.tar.gz | head -3              # ./, ./config/, ...
cat manifest.txt                                   # customizing=volume or image-owned
```

If `sha256sum -c` fails, that set is incomplete — use the next newest one, never
a mixture.

### 7.4 Stop the application tier

Restoring over a serving stack guarantees divergence. `db` stays up for 7.5;
take `chat` down first or it will write into `iliasdata` while it is replaced.

```bash
docker compose --project-directory "$APP" stop chat cron ilias
docker compose --project-directory "$APP" ps
```

### 7.5 Restore the database

`mariadb-all.sql.gz` is `--all-databases` with `DROP TABLE IF EXISTS` per table
and `CREATE DATABASE IF NOT EXISTS`, so it is re-runnable over a live schema.
It also contains the `mysql` system database, which is a trap after a password
rotation: restoring `mysql.user` reverts the root password to the one at backup
time, the `MARIADB_ROOT_PASSWORD` in the container environment no longer matches,
and `db` refuses every login.

So restore the `ilias` database only — keep the dump's prologue and that one
database:

```bash
gunzip -c "$B/mariadb-all.sql.gz" \
  | awk '
      done { next }
      /^USE `/ {
        if ($0 ~ /^USE `ilias`;/) { print; next }
        done = 1; next
      }
      /^CREATE DATABASE/ && $0 !~ /`ilias`/ { next }
      { print }
    ' \
  | docker compose --project-directory "$APP" exec -T db sh -c \
      'exec mariadb -uroot -p"$MARIADB_ROOT_PASSWORD"'

# sanity: the live schema is back
docker compose --project-directory "$APP" exec -T db sh -c \
  'exec mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" -e "SELECT COUNT(*) FROM ilias.usr_data;"'
```

Two details in that `awk` are load-bearing, and the drill found both:

- **it keeps the prologue.** The file starts with `SET FOREIGN_KEY_CHECKS=0`,
  `SET NAMES utf8mb4` and the other session settings. A slice that starts at
  `USE \`ilias\`;` loses them and the import dies partway through with
  `ERROR 1005 … Can't create table `ilias`.`tst_defaults_marks` (errno: 150)`.
- **it never calls `exit`.** Exiting at the next database closes the pipe,
  `gunzip` takes SIGPIPE, and a shell with `set -o pipefail` aborts the restore
  with 141 even though every row was imported. The `done` flag consumes the rest
  of the stream instead.

The prologue also carries `CREATE DATABASE /*!32312 IF NOT EXISTS*/ \`ilias\``, so
the database is created when absent and no separate step is needed. Restoring the
whole file instead (drop the `awk` stage) also rewrites `mysql` and `sys`; do that
only when the root password has not changed since the backup, or when the old
`.env` is being restored with it.

The dump is `utf8mb3`, ILIAS's schema charset; there is no conversion step, so
let `mariadb` read it as it is.

### 7.6 Restore the file volumes

Use a throwaway container that mounts the named volume, so nothing depends on a
host path. `-p` and `--numeric-owner` keep the ownership the archive recorded
(`www-data` in the image), and `find -delete` makes this a replacement rather
than a merge.

The archives are already gzipped and `tar -xz` decompresses them itself, so feed
the `.tar.gz` straight in — piping `gunzip -c` into `tar -xz` decompresses twice
and fails with `tar: invalid magic` (the drill hit this too).

```bash
# uploaded files, certificates, chat config
docker run --rm -i -v "${VOL}_iliasdata:/target" alpine:3.20 sh -c \
  'find /target -mindepth 1 -delete && tar -xzpf - -C /target --numeric-owner' \
  < "$B/iliasdata.tar.gz"

# client.ini.php, global.php, logs
docker run --rm -i -v "${VOL}_publicdata:/target" alpine:3.20 sh -c \
  'find /target -mindepth 1 -delete && tar -xzpf - -C /target --numeric-owner' \
  < "$B/public-data.tar.gz"
```

`customizing` only when the manifest says `customizing=volume` and the volume is
still mounted; when it says `image-owned`, the tree comes from the image and
there is no volume to write:

```bash
grep -q '^customizing=volume$' "$B/manifest.txt" && docker run --rm -i \
  -v "${VOL}_customizing:/target" alpine:3.20 sh -c \
  'find /target -mindepth 1 -delete && tar -xzpf - -C /target --numeric-owner' \
  < "$B/customizing.tar.gz"
```

Ownership is now the archive's. If a host reports the wrong owner, compare
`stat -c '%u:%g'` on a file inside the container with a known-good one; do not
chown a whole tree by guess.

### 7.7 Start and verify

Bring the stack back from the same compose the deployment uses. A Coolify
deployment does this too (it re-renders the compose from the repository, stops
and re-creates the four containers, and does **not** touch named volumes), so
either path is valid:

```bash
# direct, without waiting for a deploy
docker compose --project-directory "$APP" up -d --no-build

# or: Coolify -> ecampus-ilias -> Deploy (re-reads the repository compose)
```

Then prove it, rather than assuming it:

```bash
bash /opt/ecampus-live/verify-live.sh          # 22 checks; exits non-zero on the first problem
curl -sSI https://www.ecampus.abs-univ.com/login.php    # 200 or 302, never 502
docker compose --project-directory "$APP" ps   # ilias healthy; chat, cron, db running
```

`verify-live.sh` checks the four containers, the plugin tree and classmap, the
client name/language/session, the timezone, the cron tick, the PHP limits, the
public login response, the backup timer and the newest backup's plugin count. If
it fails, fix the first `[FAIL]` line; do not redeploy blindly.

Clean up afterwards: re-check the `.env` mode (`600`; the default ACL plus
`ecampus-env-perms` enforce it), and take one fresh backup so the next restore
does not start from a set that predates this incident.

### 7.8 What this procedure does not restore

- the image `xfim-ilias:2.0.0` — if it is gone, the compose cannot start; it is
  reproducible from `deploy/Dockerfile` at the deployed commit;
- the `/opt/ecampus-live` overlay — a copy of `deploy/ecampus/` kept for rollback;
- the compose file — Coolify re-renders it from the repository on deploy;
- the Coolify `.env` — recreated from the environment panel on deploy;
- DNS, certificates and Traefik routing — unchanged by a restore, but they are
  what decides whether users reach the restored stack.

---

## 8. Related documents

In this repository:

- `README-SETUP.md` — initial installation guide for the prepared set
- `README-COOLIFY.md` — Coolify deployment guide, and the table of differences
  between this set and the live stack
- `backup.sh` — the prepared set's backup script (Part A of this runbook)
- `verify-config.sh` — offline config validation; not a restore check

In `cthiam23-collab/ecampus.abs-univ.com` (production):

- `deploy/ecampus/README.md` — the live stack: deployment, backup, verify, rollback
- `deploy/ecampus/backup-vps.sh` — the script that produces the sets restored in Section 7
- `deploy/ecampus/verify-live.sh` — the 22 checks to run after any restore
- `deploy/ecampus/candidate-check.sh` — restore drill against an isolated copy
- `docs/adr/0001-ecampus-deployment-architecture.md` — why the two stacks differ

---

*End of runbook. Version 2.0 — Part A restores the prepared configuration set;
Part B restores the live production stack.*
