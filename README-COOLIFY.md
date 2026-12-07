# ILIAS 11.4 on Coolify — deployment guide

ABS University Business School · `www.ecampus.abs-univ.com`

This folder is the **configuration set** for the eCampus stack: the image, the
compose file, the two INI templates ILIAS reads, the PHP limits, nginx, the cron
and backup runners, and the plugin extension. Values come from
`ECAMPUS-ADMIN-CONFIG.md` in the operations repository; where the two disagreed,
the sheet wins and this file says why.

> This repository is not what the live instance runs. Production is image
> `xfim-ilias:2.0.0` on Coolify, built from `cthiam23-collab/ecampus.abs-univ.com`
> (`deploy/`). These files are the prepared configuration set; deploying them is
> an operator decision. The differences between the two stacks are listed under
> *This set vs. the live instance* below and repeated at the top of
> `docker-compose.yml`.

## What runs

The table describes `docker-compose.yml` in this repository — the stack this set
targets, not the live one (next section).

| Service | Image | Role |
| --- | --- | --- |
| `ilias-app` | built from `Dockerfile` | PHP 8.3 FPM + the ILIAS 11.4 code tree, port 9000 (no published port) |
| `ilias-nginx` | `nginx:1.27-alpine` | docroot + `fastcgi_pass ilias-app:9000`, Traefik labels |
| `mysql` | `mysql:8.0` | database, `utf8` / `utf8_general_ci` as ILIAS expects |
| `ilias-redis` | `redis:7-alpine` | PHP sessions only (`volatile-lru`, so live sessions are not evicted) |
| `ilias-cron` | same as `ilias-app` | `cli/cron.php run-jobs root abs` every 300 s |
| `ilias-backup` | `alpine:3.20` | database dump + the two data trees, daily, 7 kept |
| `mailhog` | `mailhog/mailhog` | **development only** (`--profile dev`); production uses the estate SMTP relay |

There is no Java RPC container: ILIAS 11 has no Lucene and the sheet keeps search
off (§18.1). The previous `ilias-rpc` service pointed at a jar path that does not
exist in an ILIAS 11 tree, so it could only crash-loop.

## What the files configure — and what they do not

Two files carry INI settings, and between them they hold **13 section blocks**,
which is all ILIAS 11 reads from them:

| File | Sections | Count |
| --- | --- | --- |
| `ilias.ini.php` | `[server]` `[clients]` `[tools]` `[log]` `[https]` | 5 |
| `client.ini.php` | `[server]` `[client]` `[db]` `[auth]` `[language]` `[layout]` `[session]` `[cache]` | 8 |

Everything under *Administration* — skills, competencies, certificates, mail,
cron, search, languages beyond the default, the lot — is **database rows** in the
ILIAS schema (`settings`, `usr_data`, …), written by the panel and by
`apply-ecampus-settings.sh` in the operations repository. No file here carries
them, and no INI section does either.

The 40 administration sections an operator works through are the checklist rows
1–40 of `INSTALLATION-RUNBOOK.md`. That is a to-do list for a running instance,
not configuration already present in this repository: the runbook says what to
set in the panel, and the panel is where it is stored. A summary that counts
"40 admin sections configured" in these files is counting the checklist.

`verify-config.sh` pins both section sets exactly, so adding or renaming an INI
section, or a document that quotes a different count, fails the check instead of
surviving as a claim.

## This set vs. the live instance

The live eCampus instance is a different stack on the same host, deployed by
Coolify from `deploy/docker-compose.yaml` in
`cthiam23-collab/ecampus.abs-univ.com` (application
`uukecqyq579nmhuet94gop2u`, branch `main`). Nothing in this repository produces
it, and `docker-compose.yml` here is not a drop-in replacement for it:

| | this configuration set | live instance (`deploy/docker-compose.yaml`) |
| --- | --- | --- |
| web server | `nginx:1.27-alpine` sidecar proxying PHP-FPM | Apache + mod_php inside the application image, no proxy container |
| application image | `ilias-abs:11.4`, built from `Dockerfile` here (`php:8.3-fpm-alpine`) | `xfim-ilias:2.0.0`, built from the operations repository (`srsolutions/ilias:11.4-php8.4-apache`), `pull_policy: never` |
| PHP version | 8.3, FPM pool | 8.4, mod_php |
| document root | `/var/www/ilias/public` | `/var/www/html/public` |
| data directory | `/var/www/ilias-data` | `/var/iliasdata/ilias` |
| database | `mysql:8.0`, database and user `ilias_abs` | `mariadb:10.11` (digest-pinned), database and user `ilias` |
| database root secret | `MYSQL_ROOT_PASSWORD` | `MARIADB_ROOT_PASSWORD` |
| PHP sessions | `redis:7-alpine` (`volatile-lru`) | no Redis container; file sessions configured by `zz-ecampus-session.ini` mounted from `/opt/ecampus-live` |
| chat | none | `chat` service: Node chat server from the same image on port 8585, path-routed at `/socket.io` |
| plugins | `plugins/plugins.tsv` applied by `sync-plugins.sh` into a volume | suite baked into the image; 25 plugin trees in the `customizing` volume |
| installation | `ILIAS_AUTO_INSTALL=1` once, then `cli/setup.php install` | `ILIAS_AUTO_SETUP=0`; the image's baked init creates the installation |

**Why the divergence is left in place.** This repository is the *prepared* set:
the place where the image, both INI templates, nginx, the PHP limits and the
plugin manifest are reviewed together and checked offline by `verify-config.sh`.
Rebuilding it around Apache and MariaDB would duplicate `xfim-ilias`'s
`Dockerfile`, and none of that could be verified from here without a running
host, while the live compose is the layer that already has a documented rollback.
The honest state is therefore two stacks with one being production, and this
table saying so.

**What aligning would cost.** Deploying this set as it stands *replaces* the
stack rather than merging into it: it brings its own `mysql` service and its own
docroot layout, so the live MariaDB data would have to be exported and restored
into that service, and the `ilias` database and user renamed to `ilias_abs` (or
the compose defaults changed to match). The live `chat` service and the
`/opt/ecampus-live` overlay have no counterpart here. None of that is a
configuration change this repository can make on its own; it is an operator
decision, like any other deploy of this set.

## Deploy

```bash
cp .env.example .env && chmod 600 .env   # fill ILIAS_DB_PASSWORD, MYSQL_ROOT_PASSWORD
./verify-config.sh                       # offline checks; must exit 0
docker compose config -q                 # compose parses and interpolates
ILIAS_AUTO_INSTALL=1 docker compose up -d --build   # first start only
ILIAS_AUTO_INSTALL=0 docker compose up -d           # back to the default
docker compose logs -f ilias-app
```

**Installing is opt-in.** `ILIAS_AUTO_INSTALL` defaults to `0`, and with it off a
container that finds no `client.ini.php` starts without a site and logs why
instead of running `cli/setup.php install`. That is deliberate: a missing
`client.ini.php` is also what a restore from an older dump, a mis-pointed volume
or a half-finished migration looks like, and installing over that database is a
migration nobody asked for. Set it to `1` for the deploy that creates the
installation and set it back afterwards; it changes nothing once `client.ini.php`
exists. To install by hand instead, run `php cli/setup.php install <config>` in the
container (see `minimal-config.json`).

In Coolify: create a resource from this repository, set the same variable names
in the environment panel, set the domain to `www.ecampus.abs-univ.com`, deploy.

`ILIAS_DOMAIN` is the one hostname ILIAS builds its own links from (`http_path`
in `client.ini.php`), so it has to be the name the certificate covers and the one
users arrive on. For eCampus that is `www.ecampus.abs-univ.com` — checked against
the live host: both names resolve to `179.67.196.149`, the apex answers `308` to
`www`, and the running installation writes every absolute URL with `www`. The
Apache variant keeps the apex as a `ServerAlias`; under Coolify/Traefik add the
apex as a second domain in the panel and let it redirect to `www`, so nobody ends
up on a hostname ILIAS does not name.

### Required variables

Only two values have no default, on purpose — a password with a fallback in a
repository is a published password:

| Variable | Notes |
| --- | --- |
| `ILIAS_DB_PASSWORD` | also used as the `ilias_abs` MySQL user password |
| `MYSQL_ROOT_PASSWORD` | MySQL root |

Everything else is documented in `.env.example` with the value compose uses.
`verify-config.sh` fails when a variable is read by compose but missing from the
template, and when the template documents a variable nothing reads.

SMTP, the ILIAS log level stored in the database, upload policies, trash handling
and every other panel setting are **not** environment variables: they live in
ILIAS (`settings` rows or the admin UI) and are written by the panel or by
`apply-ecampus-settings.sh` in the operations repository.

## First start

`docker-entrypoint.sh`:

1. waits for MySQL (120 s budget, then exits with a message);
2. creates the data trees and the plugin root;
3. renders `ilias.ini.php` from `ilias.ini.php` and keeps any existing `[setup]`
   block, because the setup program owns that hash;
4. creates `public/data/abs/client.ini.php` on first start, and afterwards only
   patches `[db]`, `[client] access`, `[language] default` and `[session]` — the
   `[system]` ids ILIAS wrote during setup are never regenerated;
5. runs `php cli/setup.php install <config>` as `www-data` when no client
   configuration exists;
6. writes the PHP limits of sheet §7.1 to `conf.d/zz-ecampus.ini` and the FPM
   pool settings;
7. starts the requested command.

ILIAS creates its root account during setup with its own default password and
forces a change at first login. **Log in immediately** and change it; this stack
does not set that password, because writing a foreign hash format is worse than a
documented first-login step.

## Checks

| What | Command | Expected |
| --- | --- | --- |
| configuration consistency | `./verify-config.sh` | exit 0, every `[ OK ]` |
| compose | `docker compose config -q` | exit 0 |
| container health | `docker compose ps` | `ilias-app` healthy |
| application health | `docker compose exec ilias-app /healthcheck.sh` | `OK: php-fpm, docroot, database and disk` |
| ILIAS installation state | `docker compose exec ilias-app php cli/setup.php status` | `installed: true`, no pending update |
| plugins | `docker compose exec ilias-app /opt/ecampus/sync-plugins.sh --check` | exit 0 (empty manifest = nothing to check) |
| login page | `curl -sSI https://www.ecampus.abs-univ.com/login.php` | `200` or `302`, never `502` |

That last row needs the right `Host` header. ILIAS 11 rejects a request whose
`HTTP_HOST` is not the host in `http_path`, the SOAP host, or `localhost`: it
answers `302` to `error.php` and writes `Request rejected, the given HTTP host is
not in the "allowed_hosts" list` to `public/data/<client>/php-errors.log`. So
`curl -H 'Host: www.ecampus.abs-univ.com' http://127.0.0.1:8080/login.php` answers
from inside the host, while a plain `curl http://127.0.0.1:8080/login.php` looks
broken for a reason that has nothing to do with nginx or PHP-FPM. Configure
extra hostnames in `ilias.ini.php` under `[http]` as a list (`allowed_hosts[]`).

`verify-config.sh` is static: it proves the files agree with each other and with
ILIAS 11's expectations, not that a page renders.

## Continuous integration

`.github/workflows/ci.yml` runs on every push and pull request to `main`, in two
jobs. **Verify configuration** runs `./verify-config.sh`, relaxed `yamllint` on
both compose files, `docker compose config -q` for the production file and the
staging overlay (with placeholder passwords), and a syntax parse of every shell
script with the interpreter its shebang names (`sh` for dash scripts, `bash`
for the two that use it). **Build image** builds the `Dockerfile` with
`docker/build-push-action` and `push: false`, `load: false` — the job exists to
prove the pinned ILIAS release asset still resolves, and its result stays in the
actions cache.

The pipeline deliberately does **not**:

- push an image to a registry. There are no registry credentials in this
  repository and no `packages: write` permission in the workflow, so a push step
  would fail;
- deploy to the host or to staging, and does not notify staging. Deployment is
  the manual step under *Deploy* above, or a Coolify resource an operator
  creates — which is what the note at the top means by "not what the live
  instance runs".

A green run therefore says the configuration files agree with each other; it says
nothing about a running server. Publishing an image would be a deliberate change
(add `permissions: packages: write`, a registry login step, `push: true`/`load:
true`, and a read credential on the consuming host) and is not part of this
workflow today.

## Plugins

The plugin tree is `<ILIAS>/public/Customizing/global/plugins/<Component>/<Module>/<Slot>/<Name>`
and it lives on its own volume, so plugins survive a redeploy and never need an
image rebuild.

```bash
# 1. add a row to plugins/plugins.tsv (slot path, source, pinned ref, owner)
# 2. then, inside the container:
docker compose exec ilias-app /opt/ecampus/sync-plugins.sh --check
docker compose exec ilias-app /opt/ecampus/sync-plugins.sh --apply
docker compose exec ilias-app /opt/ecampus/sync-plugins.sh --apply --with-setup-update
# 3. activate in Administration -> Extending ILIAS -> Plugins
```

`--apply` backs up every directory it replaces, copies the plugin in, runs
`composer du` (which rebuilds the classmap **and** the ILIAS artifacts) and
re-checks; on a classmap failure it restores the backups and exits 1. See
`plugins/README.md` for adding many plugins, upgrading and removing one.

## Operations

```bash
docker compose logs -f ilias-app            # setup, config rendering, warnings
docker compose logs --since 30m ilias-cron  # each run prints when it starts
docker compose exec ilias-app php -i | grep -E 'memory_limit|upload_max_filesize|post_max_size'
docker compose exec ilias-app php /var/www/ilias/cli/setup.php status
docker compose exec ilias-app /healthcheck.sh
docker compose exec ilias-backup /bin/sh /usr/local/bin/backup.sh
```

A backup needs all three pieces — database, `public/data` (holds
`client.ini.php`) and the external data directory — which is what `backup.sh`
writes. Restoring a dump without `public/data` produces an installation that
cannot boot.

## Upgrading ILIAS

1. Change `ILIAS_VERSION` (and `ILIAS_SHA256`) in the environment.
2. `docker compose up -d --build`.
3. `docker compose exec ilias-app php /var/www/ilias/cli/setup.php status` — a
   pending database update is visible here, safely, from the CLI.
4. `docker compose exec ilias-app php /var/www/ilias/cli/setup.php update`.
5. `docker compose exec ilias-app /opt/ecampus/sync-plugins.sh --status`, then
   open *Plugins* and deactivate anything flagged incompatible.

Do not use *Administration → Server → Installation Status* to discover whether an
update is pending: that page runs the update inside a web request with a stripped
DI container, and a failed update leaves the page as the error.

## Bare-metal alternative

`apache-virtualhost.conf`, `php.ini`, `ilias.ini.php` (after substituting its
placeholders), `ilias-cron.service` + `ilias-cron.timer` and
`01-create-directories.sh` describe the Apache/systemd path. Use the container or
the bare-metal install, not both: two cron runners double-run every job.

## Secrets

No password is committed here. `ilias.env` and `.env.example` carry
placeholders; `ilias-rest-bridge-jwt.php` refuses to answer unless
`ILIAS_REST_API_KEY` and `ILIAS_DB_PASSWORD` are set, instead of falling back to
a value from this repository. Earlier revisions of this documentation did contain
working passwords — if you are reading this after pulling them, treat them as
disclosed and rotate them (the procedure is `SECRETS.md` in the operations
repository: rotate first, purge history second).
