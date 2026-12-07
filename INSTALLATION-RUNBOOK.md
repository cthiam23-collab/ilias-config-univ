# 🎓 ILIAS Installation & Post-Deploy Runbook
# ABS University Business School — ILIAS 11 (prepared configuration set)

## Purpose

This runbook tells an operator how to turn a stack **built from this repository**
— `docker-compose.yml`: `ilias-app`, `ilias-nginx`, `mysql`, `ilias-cron`,
`ilias-backup` — into a working eCampus instance. It covers:

1. Running the ILIAS setup wizard (create database schema, admin account)
2. Walking the 40 administration sections in the table below (skills,
   competencies, certificates, etc.) and applying each setting in the panel
3. Creating administrator accounts
4. Enabling plugins and verifying they load
5. Final smoke tests before opening to users

> Run this **after** `docker compose up -d` succeeds and all containers are
> `healthy`. Do not skip steps — ILIAS 11 will not behave correctly if the
> setup wizard or post-install configuration is incomplete.

> **This is not the production deployment plan.** Production runs
> `xfim-ilias:2.0.0` (Apache, PHP 8.4) with `mariadb:10.11`, a `chat` service and
> no nginx container, deployed by Coolify from
> `cthiam23-collab/ecampus.abs-univ.com`; its administration sections already have
> their own panel history. Service and volume names below (`ilias-app`, `mysql`,
> `ilias-cron`, `ilias-backup`) belong to this repository's compose file and do
> not exist on the live host. See `README-COOLIFY.md`, "This set vs. the live
> instance", and `DISASTER-RECOVERY.md` Part B for the live stack.

> **The 40 sections are a checklist, not configuration stored here.** Every
> administration setting below is a database row in the ILIAS schema, written
> by the panel. The two INI files hold 13 section blocks in total — 8 in
> `client.ini.php` (`[server] [client] [db] [auth] [language] [layout]
> [session] [cache]`) and 5 in `ilias.ini.php` (`[server] [clients] [tools]
> [log] [https]`) — and those are the only blocks ILIAS 11 reads from them.
> `verify-config.sh` pins both sets, so this stays true.

---

## Prerequisites

| Item | Where | Notes |
|------|-------|-------|
| `.env` filled in | `cp .env.example .env` then edit | `ILIAS_DB_PASSWORD`, `MYSQL_ROOT_PASSWORD` — the only two with no default |
| All containers healthy | `docker compose ps` | `healthy` or `running` for all services |
| Admin access URL | the hostname you deploy this set on | On the live host that name is already served by production's Traefik router; a parallel install needs its own hostname |

---

## Step 1 — Run the ILIAS setup wizard

ILIAS 11 installs via `cli/setup.php install <config.json>`. The config template
is `minimal-config.json` in this repository; it stays outside the docroot.

```bash
cd /path/to/ilias-setup

# Copy config template outside docroot (never inside public/)
cp minimal-config.json /var/www/config/ilias.json
chmod 600 /var/www/config/ilias.json

# Fill in the ${...} placeholders in /var/www/config/ilias.json
# (database credentials, admin email, default language, etc.)

# Run the installer as www-data
docker compose exec -T ilias-app sh -c '
  sudo -u www-data php /var/www/ilias/cli/setup.php install /var/www/config/ilias.json --yes
'
```

### What the installer does

| Action | Result |
|--------|--------|
| Creates MySQL schema | Tables in `ilias_abs` database |
| Creates root admin account | Login: `root`, with ILIAS's own default password and a forced change at first login (the setup file sets no admin password) |
| Creates `abs` client | Client ID `abs`, visible on login page |
| Writes `ilias.ini.php` + `client.ini.php` | Runtime config merged with entrypoint templates |
| Sets up cron user | System user for scheduled jobs |

### Verify setup completed

```bash
# Check for setup completion marker
docker compose exec -T ilias-app test -f /var/www/ilias/setup/config.txt && echo "SETUP OK"

# Check database has tables
docker compose exec -T mysql mysql -u ilias_abs -p"$$ILIAS_DB_PASSWORD" -e "SHOW TABLES;" ilias_abs | wc -l
```

---

## Step 2 — First login and mandatory password change

1. Open `https://ecampus.abs-univ.com`
2. Log in as `root` — the setup wizard created it with ILIAS's default password;
   there is no `ILIAS_ADMIN_PASSWORD` variable and the setup file sets none
3. **You will be forced to change the password** — set a strong one and record it
   in the operations password vault (never in git)
4. After the change, you land on the Administration dashboard

> ⚠️ If you do not change the password, ILIAS will keep redirecting to the
> password-change form and admin functions will be blocked.

---

## Step 3 — Work through the 40 administration sections

The configuration files in this repository do **not** pre-populate these
sections. Each row below is a database row in the ILIAS schema, written by the
**Administration** panel; this table is the order to visit them in after setup,
and the third column names the part of the panel each value lives in.

### Navigation: Administration → [section]

| # | Section | Tab | What to verify/set |
|---|---------|-----|-------------------|
| 1 | **General Settings** | Server | `http_path`, absolute path, default language (`fr`) |
| 2 | **General Settings** | Languages | French, English, Arabic enabled; fallback = English |
| 3 | **General Settings** | Email | SMTP host, port, from address, test mail |
| 4 | **User Management** | Departments | Business Admin, Finance, Marketing, HR, Intl Business, Law, Economics |
| 5 | **User Management** | Roles | Administrator, Co-Administrator, Instructor, Student, Guest |
| 6 | **Authentication** | Settings | Method = `passwd`, session timeout 3600s, remember me 7 days |
| 7 | **Authentication** | Password Policy | Min 8 chars, uppercase+lowercase+number, lockout after 5 attempts |
| 8 | **SSO / SAML** | SAML | Enable only when IdP metadata is ready (disabled by default) |
| 9 | **Course Management** | Defaults | Enrollment = direct, self-enrollment allowed, visibility = logged_in |
| 10 | **Course Management** | Categories | Create categories matching departments |
| 11 | **Assessment** | Grade Scale | Default 0-20, pass threshold 10, 2 decimals |
| 12 | **Assessment** | Settings | Allow self-assessment, multiple attempts, randomize questions |
| 13 | **Skills** | Configuration | Skills enabled, rating scale 1-5, self-assessment allowed |
| 14 | **Skills** | Skill Library | Create skill entries for each department/program |
| 15 | **Competencies** | Configuration | Competencies enabled, assessment = self + peer, show progress |
| 16 | **Competencies** | Competency Library | Define competency frameworks per course of study |
| 17 | **Learning Progress** | Settings | Show percentage, estimate time, track time spent |
| 18 | **Portfolio** | Configuration | Portfolio enabled, max 500 MB per user, sharing enabled |
| 19 | **Portfolio** | Templates | Upload portfolio template documents |
| 20 | **Survey** | Configuration | Anonymous surveys, results visible after close, email invites |
| 21 | **Survey** | Survey Library | Create course evaluation templates |
| 22 | **Certificate** | Configuration | Certificate enabled, PDF generator = wkhtmltopdf, auto-issue |
| 23 | **Certificate** | Templates | Upload certificate PDF templates |
| 24 | **Group** | Configuration | Group enabled, self-enrollment allowed, chat enabled |
| 25 | **Exercise** | Configuration | Exercise enabled, resubmission allowed, max file 256 MB |
| 26 | **Forum** | Configuration | Forum enabled, attachments max 10 MB, no anonymous |
| 27 | **Chatroom** | Configuration | Chat enabled, max 50 participants, log retention 90 days |
| 28 | **Blog** | Configuration | Blog enabled, comments allowed, not public by default |
| 29 | **Wiki** | Configuration | Wiki enabled, version history, max 100 pages per course |
| 30 | **Glossary** | Configuration | Glossary enabled, user terms allowed, moderation required |
| 31 | **WebDAV** | Configuration | WebDAV enabled, max file 256 MB, allowed extensions list |
| 32 | **Mail** | Configuration | Internal mail enabled, attachments allowed, BCC self |
| 33 | **Learning Context** | Configuration | Learning contexts enabled, auto-create disabled |
| 34 | **Open URL** | Configuration | Open URL objects enabled, max URL 2048 chars |
| 35 | **Repository** | Configuration | SCORM/H5P/IMS enabled, max object 512 MB |
| 36 | **Repository** | Object Library | Import sample SCORM/H5P packages |
| 37 | **Calendar** | Configuration | Calendar enabled, user events allowed, share with course |
| 38 | **Tasks** | Configuration | Tasks enabled, due dates, 3 priority levels |
| 39 | **News** | Configuration | News enabled, comments allowed, max 10 items, no email digest |
| 40 | **Cron / Scheduled Jobs** | Settings | Cron enabled, runs every 5 minutes, user = admin |

### What is actually pre-configured

| Item | Where it lives | In this repository |
|------|----------------|--------------------|
| The 40 settings above | ILIAS database rows (`settings`, …), written by the panel | no — they are applied here, once, by an operator |
| Client wiring (8 blocks: `[server]` `[client]` `[db]` `[auth]` `[language]` `[layout]` `[session]` `[cache]`) | `client.ini.php` | yes — `[db]`, `[client] access`, `[language] default` and `[session]` are rendered and patched by `docker-entrypoint.sh` |
| Global paths and http settings (5 blocks: `[server]` `[clients]` `[tools]` `[log]` `[https]`) | `ilias.ini.php` | yes — rendered from the template on first start; the `[setup]` hash is the installer's |
| PHP limits (512M / 200M / 210M / 120s / 10000) | `php.ini`, then `conf.d/zz-ecampus.ini` | yes |
| Plugin code | plugin tree, driven by `plugins/plugins.tsv` | manifest ships with no active row |

> Nothing here sets an administration value. A fresh installation has ILIAS's own
> defaults for all 40 rows; the table above is work to do in the panel, not
> configuration already applied.

---

## Step 4 — Create administrator accounts

Do not use `root` for daily administration. Create a dedicated Co-Administrator:

### In the UI (Administration → User Management → Administrators)

1. Click **Add administrator**
2. Login: `coadmin`
3. Email: `admin@abs-univ.com`
4. Role: Co-Administrator
5. Set a strong password (generated by password manager)

### Via CLI (alternative)

```bash
docker compose exec -T ilias-app sh -c '
  sudo -u www-data php /var/www/ilias/cli/admin/user.php \
    --create --login coadmin --email admin@abs-univ.com \
    --role coadmin --password-file /tmp/coadmin-pass.txt
'
```

Record the `coadmin` password in the operations vault. Test login as `coadmin`
and verify they can access Administration but **cannot** delete the `abs` client
(that is Root-only).

---

## Step 5 — Enable and verify plugins

No plugin is listed by default. The ILIAS 11 tree already carries the core
components below (SCORM, H5P, forum, …) — they are modules, not plugins, and no
INI file lists them. Plugins are the extension under
`public/Customizing/global/plugins`, declared one row at a time in
`plugins/plugins.tsv` and installed by `sync-plugins.sh`; that manifest ships
with every row commented out. Verify what is active:

```bash
# List active plugins
docker compose exec -T ilias-app sh -c '
  sudo -u www-data php /var/www/ilias/cli/admin/plugin.php --list
'
```

| Component | Purpose | Verify |
|-----------|---------|--------|
| `scorm2004` | SCORM 2004 course packages | Can upload .zip SCORM |
| `h5p` | Interactive H5P content | Can create H5P activities |
| `forum` | Course discussion forums | Forum object creatable |
| `calendar` | Course/events calendar | Calendar block visible |
| `tasks` | Task management | Task object creatable |
| `glossary` | Course glossary | Glossary object creatable |
| `quiz` | Quizzes and exams | Quiz object creatable |
| `portfolio` | Learner portfolios | Portfolio section accessible |
| `chatroom` | Real-time chat | Chatroom object creatable |
| `webdav` | WebDAV file sync | WebDAV endpoint responds |
| `mail` | Internal messaging | Mail compose works |
| `news` | Course news announcements | News block visible |
| `blog` | Personal blogs | Blog object creatable |
| `wiki` | Collaborative wiki | Wiki object creatable |
| `exercise` | File submission exercises | Exercise object creatable |
| `surveymanager` | Surveys and evaluations | Survey object creatable |
| `certificate` | PDF certificates | Certificate template upload |
| `open_url` | External URL objects | Open URL object creatable |
| `learning_context` | Learning contexts | Context creation works |
| `repository` | Content repository | Repository object creatable |
| `group` | Course groups | Group object creatable |
| `feedback` | Feedback forms | Feedback object creatable |

If a plugin fails to load, check `docker compose logs ilias-app` for errors and
verify its directory exists under
`/var/www/ilias/public/Customizing/global/plugins/<Component>/<Module>/<Slot>/<Name>`
— the only path ILIAS 11 scans.

---

## Step 6 — Configure cron / scheduled jobs

ILIAS 11 runs scheduled tasks via `cli/cron.php`. The compose stack runs one
runner, the `ilias-cron` container, every 5 minutes; the bare-metal path
(`ilias-cron.timer`) is an alternative to it, never an addition — two runners
double-run every job.

### Verify cron is running

```bash
# Check the cron container
docker compose ps ilias-cron
# Should show "running"

# Check recent cron log
docker compose logs --tail=20 ilias-cron
```

### Jobs that run automatically

ILIAS 11's CLI has one scheduled entry point, `run-jobs`. Which jobs are due at a
tick is a panel setting, not a crontab line: `send-mail`, `purge-log-files` and
`cleanup-temp-files` are not subcommands and a crontab that calls them fails
silently at every tick.

| Item | Where it lives |
|------|----------------|
| The runner | `ilias-cron` container, `cli/cron.php run-jobs root abs`, every 300 s |
| Per-job frequencies | Administration → Cron Jobs (database rows) |
| What it drives | notifications, digests, temp cleanup, log rotation, as configured there |

If the runner is not up, jobs back up and notifications do not send.

---

## Step 7 — Configure SSL / HTTPS

Traefik (Coolify) terminates SSL using the `letsencrypt` certificate resolver
already referenced in `docker-compose.yml` labels:

```yaml
- "traefik.http.routers.ilias-nginx.tls.certresolver=letsencrypt"
```

### Verify SSL

```bash
# Check certificate is valid
curl -I https://ecampus.abs-univ.com/ | grep -i strict-transport
# Should return HSTS header

# Check certificate details
echo | openssl s_client -connect ecampus.abs-univ.com:443 2>/dev/null | openssl x509 -noout -dates
```

If SSL is not provisioned, configure the `letsencrypt` resolver in Coolify's
Traefik dashboard (or via the `traefik.dynamic.conf` file).

On the live host the production router already claims
`www.ecampus.abs-univ.com`; this stack needs its own hostname unless it is
replacing production.

---

## Step 8 — Final smoke tests

Before opening to users, run these checks:

| # | Test | Command / Action | Pass criteria |
|---|------|-----------------|---------------|
| 1 | Homepage loads | `curl -f https://ecampus.abs-univ.com/` | HTTP 200 |
| 2 | Login page | Open login page in browser | Form renders, CSRF token present |
| 3 | Root login | Log in as `root` | Dashboard loads, password change forced |
| 4 | Admin access | Navigate to Administration | All sections listed above accessible |
| 5 | Course creation | Create a test course as `root` | Course appears in repository |
| 6 | User enrollment | Enroll a test user in the course | User appears in course participants |
| 7 | File upload | Upload a PDF to a course | File accessible after upload |
| 8 | Email | Send a test notification | SMTP relay receives it (MailHog only under `--profile dev`) |
| 9 | Backup | Run `docker compose exec ilias-backup /bin/sh /usr/local/bin/backup.sh` | Backup files written to `/backups/` |
| 10 | Healthcheck | `docker compose ps` | All services `healthy` or `running` |

If any test fails, see the Troubleshooting section below.

---

## Step 9 — Handoff to operations

Once all smoke tests pass:

1. Record the `root` and `coadmin` passwords in the operations vault (both were set here, not read from `.env`)
2. Document the ILIAS version and commit SHA in `ECAMPUS-ADMIN-CONFIG.md`
3. Schedule the first monthly disaster-recovery drill (see `DISASTER-RECOVERY.md`)
4. Remove the test course and test users created during smoke tests
5. Announce the eCampus launch to faculty and students

---

## Troubleshooting

| Symptom | Likely cause | Fix |
|---------|-------------|-----|
| Setup wizard 500 error | Database not reachable | Verify `mysql` container is `healthy`; check `ILIAS_DB_PASSWORD` |
| `client.ini.php` not found | Config not copied outside docroot | Run Step 1 again; ensure `/var/www/config/` exists |
| Login redirects loop | Cookie domain mismatch | Verify `http_path` in `client.ini.php` matches domain |
| Plugin missing | Plugin directory absent | Check `/var/www/ilias/public/Customizing/global/plugins/<Component>/<Module>/<Slot>/<name>/` exists |
| Cron not running | `ilias-cron` container crashed | `docker compose logs ilias-cron`; restart container |
| Email not sending | SMTP misconfigured | Check `mail_*` settings in `client.ini.php`; test with MailHog |
| File upload 413 | `client_max_body_size` too small | Check nginx config; default is 256M |
| Healthcheck `unhealthy` | database or PHP-FPM not reachable | Check `docker compose logs ilias-app`; verify `mysql` is healthy and PHP-FPM listens on 9000 |

---

## Related documents

- `DISASTER-RECOVERY.md` — restore from backups after failure
- `README-SETUP.md` — initial installation overview
- `README-COOLIFY.md` — Coolify deployment details
- `verify-config.sh` — pre-deploy config validation
- `ECAMPUS-ADMIN-CONFIG.md` — operations sheet (secrets, contacts, escalation)

---

*End of runbook. Version 2.0 — checklist for a stack built from this repository; production has its own panel history and its own restore path (`DISASTER-RECOVERY.md` Part B).*
