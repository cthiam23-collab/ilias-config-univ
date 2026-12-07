# live-overlay — what actually runs on ecampus.abs-univ.com

This directory is the bridge between the prepared configuration set in
`ilias-setup/` and the live Coolify application
`uukecqyq579nmhuet94gop2u` (`xfim-ilias:2.0.0`, Apache + PHP 8.4, ILIAS 11.4).
It exists because the live stack is **not** the nginx/FPM/MySQL compose in this
repository: replacing it would drop the 25 plugins, the chat server, OIDC and
the branding that the live image already carries.

The overlay adds the parts of the prepared set that the live image lacks,
without rebuilding the image:

| Prepared set intends | Live before | Overlay |
| --- | --- | --- |
| plugin tree persists in a named volume (`ilias-customizing`) | plugins only in the image layer | named volume `uukecqyq579nmhuet94gop2u_customizing`, mounted only while the overlay compose is active |
| manifest + `sync-plugins.sh` for many plugins | no manifest, no classmap check | `plugins.tsv` + `sync-plugins.sh --check/--ensure/--apply` |
| default language `fr`, session `3600` | entrypoint hardcodes `en` / `1800` | `configure-client.php` runs after the entrypoint |
| client name and description | `name = "default"`, empty description | `ABS University Business School - eCampus` |
| setup CLI reads live values | stale setup `client.ini` (host `localhost`, user `root`) | setup copy synced; `is_installed` is separately unreliable (see caveat) |
| timezone `Africa/Algiers` | `Europe/Berlin` | `ILIAS_TIMEZONE` in the overlay |
| cron every 300 s | `*/10` | `start-cron.sh` rewrites the tick |
| PHP session >= ILIAS session | `session.gc_maxlifetime=1800` | `zz-ecampus-session.ini` |
| backups | no timer | `ecampus-backup.timer` (database + both data trees) |
| image install is opt-in | `ILIAS_AUTO_SETUP=1` | `ILIAS_AUTO_SETUP=0` |

## Files

| File | Role |
| --- | --- |
| `ecampus-overlay.yaml` | compose override: volume, bind mount, wrappers, env |
| `start.sh` | app command: client.ini, baked init, plugin ensure, Apache |
| `start-cron.sh` | cron command: client.ini, 5-minute tick, plugin ensure, cron |
| `configure-client.php` | idempotent client.ini normaliser (`--check` for drift) |
| `sync-plugins.sh` | tree/manifest verifier and installer (see `--help`) |
| `plugins.tsv` | manifest of *additional* plugins; the 25 baked ones are the baseline |
| `zz-ecampus-session.ini` | PHP session GC lifetime 3600 |
| `systemd/ecampus-backup.service` | oneshot backup unit (MariaDB + both data trees) |
| `systemd/ecampus-backup.timer` | daily 03:30 UTC, `Persistent=true`, 7-day retention |
| `verify-live.sh` | read-only 22-check end-to-end proof (exit 0 only when everything passes) |

## Install

The overlay is already installed at
`/opt/ecampus-live/` and applied with
the override. On a fresh host (or after restoring this directory):

```bash
install -d -m 0750 /opt/ecampus-live
# copy the files above into it
cp /data/coolify/applications/uukecqyq579nmhuet94gop2u/docker-compose.yaml \
   /data/coolify/applications/uukecqyq579nmhuet94gop2u/docker-compose.yaml.bak-$(date -u +%Y%m%dT%H%M%SZ)
cd /data/coolify/applications/uukecqyq579nmhuet94gop2u
docker compose -f docker-compose.yaml -f /opt/ecampus-live/ecampus-overlay.yaml config -q
docker compose -f docker-compose.yaml -f /opt/ecampus-live/ecampus-overlay.yaml up -d --no-build
bash /opt/ecampus-live/verify-live.sh
```

The first `up -d` creates the `Customizing` volume. Docker seeds it from the
image, so the 25 plugins already in `xfim-ilias:2.0.0` are preserved; only
plugins added *after* that point live solely in the volume.

## Rollback

Rollback depends on which compose is deployed.

For a deployment whose `docker-compose.yaml` is the **pre-overlay** file (the
historical state), remove `ecampus-overlay.yaml` and recreate:

```bash
cd /data/coolify/applications/uukecqyq579nmhuet94gop2u
docker compose -f docker-compose.yaml up -d --no-build
```

Once the repository's main compose is deployed, the volume and the bind mount
are part of `docker-compose.yaml`; using that file alone does **not** remove
them. Deploy the previous repository commit (or a saved pre-overlay compose),
then recreate. In both cases the rollback does not delete the volume or the
host directory; delete them deliberately only after confirming the plugins are
back in the image.

## Adding a plugin (the workflow this exists for)

```bash
# 1. put the ILIAS 11 tree on the host (no git in the container):
install -d /opt/ecampus-live/local
git clone --depth 1 --branch v1.2.3 https://github.com/owner/Plugin.git \
  /opt/ecampus-live/local/Plugin

# 2. append a row to plugins.tsv:
#    Services<TAB>UIComponent<TAB>UserInterfaceHook<TAB>Plugin<TAB>local/Plugin<TAB>HEAD<TAB>owner

# 3. check, apply, optionally update the schema:
docker exec ilias-uukecqyq579nmhuet94gop2u-20261203T173316 /opt/ecampus/sync-plugins.sh --check
docker exec ilias-uukecqyq579nmhuet94gop2u-20261203T173316 /opt/ecampus/sync-plugins.sh --apply
docker exec ilias-uukecqyq579nmhuet94gop2u-20261203T173316 /opt/ecampus/sync-plugins.sh --apply --with-setup-update

# 4. activate in Administration -> Extending ILIAS -> Plugins
```

`--apply` backs up every directory it replaces to
`public/data/default/plugin-backups/` (inside the client, so ILIAS does not
count it as another client directory), rebuilds the classmap with
`composer du --no-scripts` (the image's full `composer du` runs a setup build
that fails on an unrelated Component objective), regenerates
`artifacts/plugin_data.php`, and re-checks. If the rebuild fails it restores the
backups and exits non-zero.

## Coolify deploy behaviour (corrected 2026-12-06)

A Coolify deployment **re-reads `deploy/docker-compose.yaml` from Git** and
overwrites the application's `docker_compose_raw`, `docker_compose` and the
rendered file before starting containers. Patching the Coolify database alone is
not durable. On 2026-12-06 a deploy of the unchanged GitHub repository reverted
all three layers: `ILIAS_AUTO_SETUP` returned to `1`, the `Customizing` volume
and `/opt/ecampus` mounts disappeared, and the client/session settings reverted.
The live overlay was restored and `verify-live.sh` passed again (22/22); the
current raw, parsed and rendered compose agree on the overlay-critical fields
(commands, mounts, environment, session and timezone).

The durable change is now on `origin/main`: commit `f779eaa` adds the patched
`deploy/docker-compose.yaml` and `deploy/ecampus/`; commit `757dfc8` adds the
full `deploy/ecampus/README.md` runbook; commit `8f4fb95` corrects the rollback
section; commit `4f0187b` moves the runtime path to `/opt/ecampus-live`. The
remote branch points at `4f0187b`.

The move has been proven end to end. A full Coolify deployment recreated the
stack on `20261206T223957` with `/opt/ecampus-live` mounted; after the old
application-directory copy was archived, a second full redeploy recreated it on
`20261206T224241`. `verify-live.sh` passed 22/22 after both, including the
post-deploy backup `20261206T224457Z` with 25 `plugin.php` files. The
application directory no longer contains an overlay; the archived copy is under
`/var/backups/ecampus-overlay/`.

If a deployment from an older commit (or a failed deploy) drops the overlay,
restore the containers with the override at `/opt/ecampus-live/ecampus-overlay.yaml`:

```bash
APP=/data/coolify/applications/uukecqyq579nmhuet94gop2u
chmod 600 "$APP/.env"
docker compose --project-directory "$APP" \
  -f docker-compose.yaml -f /opt/ecampus-live/ecampus-overlay.yaml up -d --no-build
bash /opt/ecampus-live/verify-live.sh
```

The override restores the running containers; it does not change the database
`docker_compose_raw`. Re-patching the raw/parsed fields after every deploy is
only a stopgap. The absolute mount paths under
`/opt/ecampus-live` must stay valid on
a host move.

## Backups (installed)

`/usr/local/sbin/ecampus-backup.sh` dumps all MariaDB databases, `iliasdata`,
the public data tree and the `Customizing` plugin volume into
`/var/backups/ecampus/<UTC timestamp>/`, with SHA-256 sums and a manifest. The
plugin volume was missing from the first run; the current script includes it and
`verify-live.sh` requires at least 25 `plugin.php` files in
`customizing.tar.gz`. `ecampus-backup.timer` runs it daily at 03:30 UTC with a
300 s random delay, `Persistent=true`, and 7-day retention. Run it manually with
`systemctl start ecampus-backup.service`; verify the newest directory with
`sha256sum -c SHA256SUMS` and `tar -tzf customizing.tar.gz | grep -c '/plugin.php$'`.
The initial run on 2026-12-06 produced `20261206T214752Z` (without the plugin
archive); the pre-deploy run `20261206T223907Z` and post-deploy run
`20261206T224457Z` are complete. The verifier checks the latest timestamped
backup, `20261206T224457Z`, which contains 25 `plugin.php` files. Keep the old
app-directory overlay archive outside `/var/backups/ecampus`; the backup root is
reserved for timestamped backups.

## Known diagnostic caveat: `cli/setup.php status` says `is_installed: false`

ILIAS 11's `ClientIdReadObjective` treats every directory under `public/data`
as a candidate client. A normal installation has both `default/` (the client)
and `config/` (which holds `global.php`), so the objective throws "more than one
directory" and the metrics report `is_installed: false` even though the site,
the database and all 25 plugins work. The overlay does not patch core for this;
it keeps its backups inside `default/` so it does not add a third directory.
Use `SELECT COUNT(*) FROM usr_data`, the login page and the plugin check as the
real signals. `--status` still prints any pending-update/plugin lines it can.
It also prints a `BigBlueButton/guest.php` warning about
`./Services/Context/classes/class.ilContext.php`; that file is a legacy
standalone guest-link entry point, the warning is non-fatal, and neither the
site nor the cron uses it. Do not patch it in `Customizing/` - a plugin update
would overwrite the patch.

## What is deliberately not scripted

- **Activation.** The ILIAS panel is the only writer that keeps the component
  cache consistent; `--apply` prints the plugins that still need the click.
- **Removal.** Deactivate and uninstall in the panel, delete the directory,
  delete the manifest row, rebuild. A deleted row with the plugin still on disk
  is drift, which `--check` reports.
- **Core patches.** They belong in `ilias-oidc-ops/patches/` with a REVERT note,
  not in `Customizing/`.

## Security note

The live image history contains the database/root passwords and the SAML SP
private key as build-argument values. Anything with root on the VPS can read
them with `docker history`. Rotate those values (database users, ILIAS root
account, SAML key) and rebuild the image without passing secrets as build args;
`SECRETS.md` in the operations repository is the procedure. The overlay does not
add any secret to a file.
