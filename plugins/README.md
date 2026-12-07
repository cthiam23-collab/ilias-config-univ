# Plugins: where they go, how many fit, how they survive an upgrade

ILIAS 11 scans one directory for plugins:

```
<ILIAS>/public/Customizing/global/plugins/<Component>/<Module>/<Slot>/<PluginName>
```

`public/` is the docroot since ILIAS 10, and `composer.json` in the ILIAS release
names `./public/Customizing/global/plugins` in its `autoload.classmap`, so a
plugin is only real once the classmap has been rebuilt. That is the whole
mechanism this folder wraps.

In this stack the directory is a volume (`ilias-customizing`), so plugin code is not
part of the image: a redeploy replaces ILIAS and keeps the plugins, and a plugin
removal never needs an image rebuild.

## What is here

| File | What it is |
| --- | --- |
| `plugins.tsv` | the manifest: one row per plugin, with its slot path, source, pinned ref and owner |
| `../sync-plugins.sh` | `--check` (read-only drift report), `--apply` (install/upgrade + classmap + verify), `--status` (the setup's own plugin report) |

`sync-plugins.sh` is copied into the image at `/opt/ecampus/sync-plugins.sh` and
the manifest to `/opt/ecampus/plugins/plugins.tsv`. Compose also mounts
`./plugins` over `/opt/ecampus/plugins` read-only, so a row you add to
`plugins/plugins.tsv` is what `--check` and `--apply` read on the next command —
no rebuild in between.

## Adding a plugin

1. **Check it supports ILIAS 11.** The plugin's repository must say so; a
   plugin written for 9 or 10 loads classes that no longer exist and takes the
   whole installation down, not just its own screen. There is no safe guess
   here.
2. **Find its slot.** The plugin's README states it, e.g.
   `Services/UIComponent/UserInterfaceHook` for most UI hooks,
   `Services/Repository/RepositoryObject` for repository object plugins,
   `Modules/Exercise/AssignmentHook` for exercise hooks.
3. **Append a row** to `plugins.tsv`:

   ```
   Services	UIComponent	UserInterfaceHook	AIChat	https://github.com/surlabs/AIChatForILIAS.git	2519056a8dd6f6304ec135c16db858582905bb40	e-learning
   ```

   Pin a tag or commit in `ref`, not a branch. Name an owner: the person who
   will upgrade or remove it when it breaks (ECAMPUS-ADMIN-CONFIG.md §19.6).
4. **Check, then apply:**

   ```bash
   docker exec ilias-app /opt/ecampus/sync-plugins.sh --check   # exit 1: not deployed yet
   docker exec ilias-app /opt/ecampus/sync-plugins.sh --apply
   docker exec ilias-app /opt/ecampus/sync-plugins.sh --apply --with-setup-update
   ```

   `--apply` backs up any plugin directory it replaces to
   `$ILIAS_DATA_DIR/plugin-backups/`, copies the plugin in, runs `composer du`
   and re-checks. If the classmap cannot be rebuilt, it restores the backups and
   exits 1.
5. **Activate it** in *Administration → Extending ILIAS → Plugins*. ILIAS
   installs a plugin without activating it on an existing installation.
   Activation is deliberately not scripted: the panel is the writer that keeps
   the component cache consistent.
6. **Write the removal note.** One line in the host notes: what the plugin does,
   who asked for it, and what to check before deleting it. A plugin nobody can
   justify is a plugin nobody dares remove.

Many plugins are fine: each row is independent, and `--check` reports every row
in one pass. What does not scale is a plugin without an owner — after an image
update, an incompatible plugin is what turns "ILIAS is down" into a support
incident.

## Why `composer du` is not optional

ILIAS's `composer.json` has:

* `autoload.classmap` → `./public/Customizing/global/plugins` (the plugin classes)
* a `post-autoload-dump` script that rebuilds the setup bootstrap and runs
  `php cli/setup.php build --yes` (the control structure and other artifacts)

So a plugin copied into the tree but not classmap-dumped is invisible: the panel
lists nothing and no error is printed. `--check` therefore fails when a manifest
plugin is missing from ILIAS's classmap, which is exactly the state a hand-copied
plugin is in.

The classmap is not at `vendor/composer/autoload_classmap.php`: ILIAS 11 sets
`config.vendor-dir` to `./vendor/composer/vendor`, so it lands in
`vendor/composer/vendor/composer/autoload_classmap.php`. `sync-plugins.sh` reads
the vendor dir out of `composer.json` rather than assuming either path.

`--check` also reads `plugin.php` the way ILIAS defines it - the assignments
`$id`, `$version`, `$ilias_min_version` and `$ilias_max_version`, with no class
inside the file - and prints them, so an incompatible plugin shows up as its
version range rather than as a mystery in the panel.

## Upgrading

**A new ILIAS image** (`ILIAS_VERSION` in the Dockerfile): plugins were written
against the old class names. After the redeploy:

```bash
docker exec ilias-app /opt/ecampus/sync-plugins.sh --status
docker exec ilias-app /opt/ecampus/sync-plugins.sh --check
```

Then open *Administration → Extending ILIAS → Plugins*. Anything the panel flags
as incompatible gets deactivated before it is used, and its manifest row is
either updated to a ref that supports the new version or removed. The image
update is the moment a plugin breaks, so it is also the moment to read the
manifest.

**A new plugin version**: change `ref` in the manifest and run `--apply`. The old
directory is backed up first; roll back by restoring the archive named in the
output and running `composer du`.

## Removing a plugin

1. Deactivate it in the panel, then uninstall it there (this drops its tables).
2. Delete its directory under
   `public/Customizing/global/plugins/<Component>/<Module>/<Slot>/<PluginName>`.
3. Delete its row from `plugins.tsv`.
4. `composer du`, then `--check` (expect exit 0).

Deleting the row while the plugin is still installed leaves the manifest and the
tree disagreeing, which is what `--check` reports.

## What is deliberately not here

* **No default plugins.** `ECAMPUS-ADMIN-CONFIG.md` §19.6 targets an empty list;
  the manifest ships with the header and three commented examples.
* **No plugin database writes by hand.** Plugin tables belong to the plugin's own
  update steps, run by `cli/setup.php update`.
* **No core patches in `Customizing/`.** A patched core file is invisible to the
  next update; patches live in `ilias-oidc-ops/patches/` with a REVERT note.
