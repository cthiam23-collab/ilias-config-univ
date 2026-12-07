# ILIAS 11.4 on Coolify — deployment guide

ABS University Business School · `www.ecampus.abs-univ.com`

This folder is the **configuration set** for the eCampus stack: the image, the
compose file, the two INI templates ILIAS reads, the PHP limits, nginx, the cron
and backup runners, and the plugin extension. Values come from
`ECAMPUS-ADMIN-CONFIG.md` in the operations repository; where the two disagreed,
the sheet wins and this file says why.

> This repository is not what the live instance runs. Production is image
> `xfim-ilias` on Coolify, built from `cthiam23-collab/ecampus.abs-univ.com`
> (`deploy/`). These files are the prepared configuration set; deploying them is
> an operator decision.
>
> **Live implementation (2026-12-06).** The settings from this set that apply to
> the live image were ported to `live-overlay/` and applied: the Customizing
> named volume, the manifest/classmap verifier, the French client and 3600 s
> session, Africa/Algiers, the 5-minute cron, the PHP session ini, and a daily
> backup timer. A Coolify deployment **re-reads the compose from Git** and
> overwrites the database/rendered compose; the overlay is now committed and
> pushed on `origin/main` (`f779eaa`, runbook `757dfc8`, rollback fix `8f4fb95`,
> path move `4f0187b`). The runtime overlay is at `/opt/ecampus-live`; two full
> deployments have been verified. See `live-overlay/README.md` for the
> exact state, the deploy incident, the restore command and the rollback. The
> prepared nginx/FPM compose in this repository is still not deployed, because
> replacing the image would drop the 25 plugins, the chat server, OIDC and the
> branding.

## What runs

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
| ILIAS installation state | `docker compose exec ilias-app php cli/setup.php status` | no pending update (see the `is_installed` caveat below) |
| plugins | `docker compose exec ilias-app /opt/ecampus/sync-plugins.sh --check` | exit 0 (empty manifest = nothing to check) |
| login page | `curl -sSI https://www.ecampus.abs-univ.com/login.php` | `200` or `302`, never `502` |

`is_installed` is a weak signal, not a health check: ILIAS 11's
`class.ilSetupMetricsCollectedObjective` reports it true only when both INI
resources load, and `ClientIdReadObjective` counts every directory under
`public/data` as a candidate client. A normal installation has `default/` and
`config/` there, so the flag reads `false` while the site works. Treat a pending
update line, a failed database query or a broken login page as the real signal.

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

## Plugins

The plugin tree is `<ILIAS>/public/Customizing/global/plugins/<Component>/<Module>/<Slot>/<Name>`
and it lives on its own volume, so plugin data survives container recreation and
never needs an image rebuild. A Coolify deploy only keeps that volume mounted if
the repository compose carries the overlay; see `live-overlay/README.md`.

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
