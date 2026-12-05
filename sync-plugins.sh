#!/bin/sh
# ===========================================================================
# sync-plugins.sh - install, verify and upgrade ILIAS 11 plugins from a manifest
# ---------------------------------------------------------------------------
# Runs inside the application container (php and composer are in the image) or
# on any host that has the ILIAS tree and composer:
#
#   docker exec ilias-app /opt/ecampus/sync-plugins.sh --check
#   docker exec ilias-app /opt/ecampus/sync-plugins.sh --apply
#   docker exec ilias-app /opt/ecampus/sync-plugins.sh --status
#
# --check    writes nothing; exits 1 on any drift (missing directory, missing
#            plugin.php, plugin absent from the composer classmap, duplicate
#            name, malformed manifest row).
# --apply    backs up every plugin directory it replaces, copies the manifest's
#            plugins into public/Customizing/global/plugins, rebuilds the
#            classmap and re-reads the result. On a classmap failure it restores
#            the backups and exits 1.
#            Add --with-setup-update to also run `cli/setup.php update`, which
#            installs or updates the plugins' database schema. Opt-in, because
#            that command can also run core database update steps.
# --status   read-only: prints the setup's own plugin lines, which is where an
#            incompatibility with the running ILIAS version shows up.
#
# Exit codes: 0 in sync / applied, 1 drift or failed run, 2 usage or refusal.
#
# Activation is deliberately not scripted. ILIAS installs a plugin without
# activating it on an existing installation, and the panel is the only writer
# that keeps the component cache consistent. --apply prints the plugins that
# still need that click.
#
# Why the classmap: ILIAS 11's composer.json has
#   "classmap": ["./public/Customizing/global/plugins", ...]
# and a post-autoload-dump hook that runs `cli/setup.php build --yes`.
# A plugin copied in by hand is therefore invisible - no error, no entry in the
# panel - until `composer du` runs. That is the failure --check catches.
# ===========================================================================

set -eu

APP_DIR="${ILIAS_APP_DIR:-/var/www/ilias}"
DATA_DIR="${ILIAS_DATA_DIR:-/var/www/ilias-data}"
MANIFEST="${ILIAS_PLUGIN_MANIFEST:-/opt/ecampus/plugins/plugins.tsv}"
SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
CACHE_DIR="${DATA_DIR}/plugin-cache"
BACKUP_DIR="${DATA_DIR}/plugin-backups"
PLUGIN_ROOT="${APP_DIR}/public/Customizing/global/plugins"
TAB="$(printf '\t')"

MODE=""
WITH_SETUP_UPDATE=0
DRIFT=0

usage() {
    cat <<'USAGE'
Usage: sync-plugins.sh --check | --apply [--with-setup-update] | --status

  --check                 verify the manifest against the installed tree (writes nothing)
  --apply                 install/upgrade plugins from the manifest and rebuild the classmap
  --with-setup-update     with --apply: also run `php cli/setup.php update` (plugin DB schema)
  --status                print the ILIAS setup's plugin lines (read-only)
USAGE
}

log()  { printf '[plugins] %s\n' "$*"; }
note() { printf '[plugins] %s\n' "$*" >&2; }
warn() { printf '[plugins] WARNING: %s\n' "$*" >&2; }
fail() { printf '[plugins] DRIFT: %s\n' "$*"; DRIFT=$((DRIFT + 1)); }
die()  { printf '[plugins] ERROR: %s\n' "$*" >&2; exit 2; }

for arg in "$@"; do
    case "$arg" in
        --check) MODE="check" ;;
        --apply) MODE="apply" ;;
        --status) MODE="status" ;;
        --with-setup-update) WITH_SETUP_UPDATE=1 ;;
        -h|--help) usage; exit 0 ;;
        *) printf 'Unknown argument: %s\n' "$arg" >&2; usage >&2; exit 2 ;;
    esac
done
[ -n "$MODE" ] || { usage >&2; exit 2; }

# ---------------------------------------------------------------------------
# Manifest
# ---------------------------------------------------------------------------
manifest_rows() {
    [ -f "$MANIFEST" ] || die "manifest not found at ${MANIFEST}"
    awk -F'\t' '
        { gsub(/\r$/, "") }
        /^[[:space:]]*#/ { next }
        /^[[:space:]]*$/ { next }
        $1 == "component" { header_seen = 1; next }
        header_seen { print }
    ' "$MANIFEST"
}

validate_row() {
    component="$1"; module="$2"; slot="$3"; plugin="$4"; source="$5"; ref="$6"; owner="$7"
    for field in "$component" "$module" "$slot" "$plugin" "$source" "$ref" "$owner"; do
        [ -n "$field" ] || { fail "manifest row for '${plugin:-?}' has an empty field"; return 1; }
    done
    case "$component" in
        Services|Modules) ;;
        *) fail "component must be Services or Modules, got '${component}' (${plugin})"; return 1 ;;
    esac
    for name in "$module" "$slot" "$plugin"; do
        case "$name" in
            *[!A-Za-z0-9._-]*) fail "invalid directory name '${name}' in row ${plugin}"; return 1 ;;
        esac
    done
    return 0
}

plugin_target() {
    printf '%s/%s/%s/%s/%s' "$PLUGIN_ROOT" "$1" "$2" "$3" "$4"
}

# ---------------------------------------------------------------------------
# Checks
# ---------------------------------------------------------------------------
# ILIAS 11 sets "config": {"vendor-dir": "./vendor/composer/vendor"}, so the
# classmap is not at vendor/composer/autoload_classmap.php. Read the vendor dir
# from composer.json instead of assuming the default layout.
classmap_path() {
    cm=""
    if [ -f "${APP_DIR}/composer.json" ]; then
        vendor_dir="$(sed -n 's/.*"vendor-dir"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' \
            "${APP_DIR}/composer.json" | head -1)"
        if [ -n "$vendor_dir" ]; then
            case "$vendor_dir" in
                /*) cm="${vendor_dir%/}/composer/autoload_classmap.php" ;;
                *)  cm="${APP_DIR}/${vendor_dir#./}"
                    cm="${cm%/}/composer/autoload_classmap.php" ;;
            esac
        fi
    fi
    if [ -z "$cm" ] || [ ! -f "$cm" ]; then
        for candidate in \
            "${APP_DIR}/vendor/composer/autoload_classmap.php" \
            "${APP_DIR}/vendor/autoload_classmap.php"; do
            if [ -f "$candidate" ]; then cm="$candidate"; break; fi
        done
    fi
    if [ -n "$cm" ] && [ -f "$cm" ]; then printf '%s\n' "$cm"; fi
    return 0
}

check_classmap_entry() {
    target="$1"; plugin="$2"
    rel="${target#${APP_DIR}/}"
    cm="$(classmap_path)"
    if [ -z "$cm" ]; then
        fail "no composer classmap under ${APP_DIR} (config.vendor-dir included); run 'composer du'"
        return 1
    fi
    if ! grep -qF "$rel" "$cm"; then
        fail "${plugin}: not in ${cm#${APP_DIR}/} - ILIAS will not list it until 'composer du' runs"
        return 1
    fi
    return 0
}

# A real ILIAS plugin.php is a list of assignments - $id, $version,
# $ilias_min_version, $ilias_max_version, optionally $plugin_name - and defines
# no class at all. Looking for getPluginName() in it rejected every real plugin.
plugin_var() {
    awk -v name="$2" '
        $0 ~ "^[[:space:]]*[$]" name "[[:space:]]*=" {
            line = $0
            sub(/^[^=]*=/, "", line)
            sub(/;.*$/, "", line)
            gsub(/["\047[:space:]]/, "", line)
            print line
            exit
        }' "$1"
}

check_plugin() {
    target="$1"; plugin="$2"
    php="${target}/plugin.php"
    if [ ! -d "$target" ]; then
        fail "${plugin}: missing directory ${target}"
        return 1
    fi
    if [ ! -f "$php" ]; then
        fail "${plugin}: no plugin.php in ${target}"
        return 1
    fi
    plugin_id="$(plugin_var "$php" id)"
    if [ -z "$plugin_id" ]; then
        fail "${plugin}: plugin.php declares no \$id; it is not an ILIAS plugin"
        return 1
    fi
    version="$(plugin_var "$php" version)"
    min_v="$(plugin_var "$php" ilias_min_version)"
    max_v="$(plugin_var "$php" ilias_max_version)"
    [ -n "$version" ] || warn "${plugin}: plugin.php declares no \$version"
    log "${plugin}: id ${plugin_id}, version ${version:-?}, ILIAS ${min_v:-?} - ${max_v:-?}"
    check_classmap_entry "$target" "$plugin" || return 1
    return 0
}

run_check() {
    DRIFT=0
    log "manifest: ${MANIFEST}"
    log "plugin root: ${PLUGIN_ROOT}"
    if [ ! -d "$PLUGIN_ROOT" ]; then
        fail "plugin root ${PLUGIN_ROOT} does not exist (is the ILIAS tree mounted?)"
        log "${DRIFT} drift(s) found"
        return 1
    fi

    rows="$(manifest_rows)"
    if [ -z "$rows" ]; then
        log "manifest lists no plugins; nothing to check (ECAMPUS-ADMIN-CONFIG.md section 19.6 targets an empty list)"
        return 0
    fi

    seen=""
    while IFS="$TAB" read -r component module slot plugin source ref owner; do
        [ -n "${component:-}" ] || continue
        validate_row "$component" "$module" "$slot" "$plugin" "$source" "$ref" "$owner" || continue
        case " ${seen} " in
            *" ${plugin} "*) fail "duplicate plugin name '${plugin}' in the manifest" ;;
        esac
        seen="${seen} ${plugin}"
        check_plugin "$(plugin_target "$component" "$module" "$slot" "$plugin")" "$plugin" || true
    done <<EOF
$rows
EOF

    if [ "$DRIFT" -gt 0 ]; then
        log "${DRIFT} drift(s) found"
        return 1
    fi
    log "every manifest plugin is present, declares an \$id and is in the classmap"
    return 0
}

# ---------------------------------------------------------------------------
# Apply
# ---------------------------------------------------------------------------
BACKUPS=""

backup_plugin() {
    target="$1"; plugin="$2"
    [ -d "$target" ] || return 0
    mkdir -p "$BACKUP_DIR"
    stamp="$(date -u +%Y%m%dT%H%M%SZ)"
    archive="${BACKUP_DIR}/${plugin}-${stamp}.tar.gz"
    tar -czf "$archive" -C "$(dirname "$target")" "$(basename "$target")"
    BACKUPS="${BACKUPS}
${target}|${archive}"
    log "${plugin}: previous version backed up to ${archive}"
}

# Sets SOURCE_DIR. Values are returned through a variable, not stdout, so that
# progress lines cannot be mistaken for a path.
obtain_source() {
    plugin="$1"; source="$2"; ref="$3"
    case "$source" in
        http*|git@*|ssh://*)
            cache="${CACHE_DIR}/${plugin}"
            mkdir -p "$CACHE_DIR"
            # A pinned commit (a hex SHA) must not use `clone --branch`, which only
            # accepts branches/tags. Init an empty repo and fetch the exact SHA so
            # the installed tree cannot drift when a branch moves.
            case "$ref" in
                [0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]*)
                    rm -rf "$cache"
                    mkdir -p "$cache"
                    note "${plugin}: initializing repository for pinned commit ${ref}"
                    git -C "$cache" init -q || die "git init failed for ${plugin}"
                    git -C "$cache" remote add origin "$source" || die "git remote add failed for ${plugin}"
                    git -C "$cache" fetch --depth 1 origin "$ref" >/dev/null 2>&1                         || die "git fetch failed for ${plugin} (${ref})"
                    git -C "$cache" checkout -q FETCH_HEAD || die "git checkout failed for ${plugin} (${ref})"
                    ;;
                *)
                    if [ -d "${cache}/.git" ]; then
                        note "${plugin}: updating cached clone to ${ref}"
                        git -C "$cache" fetch --depth 1 origin "$ref" >/dev/null 2>&1                             || die "git fetch failed for ${plugin} (${ref})"
                        git -C "$cache" checkout -q FETCH_HEAD || die "git checkout failed for ${plugin} (${ref})"
                    else
                        rm -rf "$cache"
                        note "${plugin}: cloning ${source} at ${ref}"
                        git clone --depth 1 --branch "$ref" "$source" "$cache" >/dev/null 2>&1                             || die "git clone failed for ${plugin} (${source} ${ref})"
                    fi
                    ;;
            esac
            SOURCE_DIR="$cache"
            ;;
        *)
            case "$source" in
                /*) SOURCE_DIR="$source" ;;
                *)  SOURCE_DIR="${SCRIPT_DIR}/../${source}" ;;
            esac
            [ -d "$SOURCE_DIR" ] || die "local source for ${plugin} not found: ${SOURCE_DIR}"
            ;;
    esac
}

copy_plugin() {
    plugin="$1"; source_dir="$2"; target="$3"
    mkdir -p "$(dirname "$target")"
    [ -d "$target" ] && rm -rf "$target"
    mkdir -p "$target"
    tar -C "$source_dir" --exclude='.git' -cf - . \
        | tar -C "$target" -xf -
    chown -R root:root "$target"
    chmod -R u+rwX,go+rX "$target"
    log "${plugin}: installed into ${target#${APP_DIR}/}"
}

rebuild_classmap() {
    [ -f "${APP_DIR}/composer.json" ] || die "no composer.json in ${APP_DIR}; cannot rebuild the classmap"
    command -v composer >/dev/null 2>&1 || die "composer not found; it ships with the application image"
    # composer refuses to run as root without this, and a container runs as root.
    COMPOSER_ALLOW_SUPERUSER=1
    export COMPOSER_ALLOW_SUPERUSER
    log "rebuilding classmap and artifacts (composer du)"
    if ! ( cd "$APP_DIR" && composer du --no-interaction --quiet ); then
        return 1
    fi
    return 0
}

restore_backups() {
    [ -n "$BACKUPS" ] || return 0
    warn "restoring this run's backups"
    printf '%s\n' "$BACKUPS" | while IFS='|' read -r target archive; do
        [ -n "${target:-}" ] || continue
        [ -f "$archive" ] || continue
        rm -rf "$target"
        mkdir -p "$(dirname "$target")"
        tar -xzf "$archive" -C "$(dirname "$target")"
        warn "restored ${target#${APP_DIR}/}"
    done
    rebuild_classmap || warn "classmap rebuild failed after rollback; run 'composer du' by hand"
}

run_apply() {
    [ -d "$PLUGIN_ROOT" ] || die "plugin root ${PLUGIN_ROOT} does not exist"
    rows="$(manifest_rows)"
    if [ -z "$rows" ]; then
        log "manifest lists no plugins; nothing to apply"
        return 0
    fi

    installed=""
    while IFS="$TAB" read -r component module slot plugin source ref owner; do
        [ -n "${component:-}" ] || continue
        validate_row "$component" "$module" "$slot" "$plugin" "$source" "$ref" "$owner" || exit 2
        target="$(plugin_target "$component" "$module" "$slot" "$plugin")"
        [ -f "${target}/plugin.php" ] && log "${plugin}: refreshing from ${source}@${ref}"
        obtain_source "$plugin" "$source" "$ref"
        backup_plugin "$target" "$plugin"
        copy_plugin "$plugin" "$SOURCE_DIR" "$target"
        installed="${installed} ${plugin}"
    done <<EOF
$rows
EOF

    if ! rebuild_classmap; then
        restore_backups
        die "composer du failed; plugin directories were rolled back"
    fi

    if [ "$WITH_SETUP_UPDATE" = "1" ]; then
        log "running cli/setup.php update (installs/updates plugin database schema)"
        if ! php "${APP_DIR}/cli/setup.php" update --yes; then
            warn "cli/setup.php update failed: plugin code is in place, plugin installation is not"
            return 1
        fi
    fi

    if ! run_check; then
        warn "post-apply check found drift (see above)"
        return 1
    fi

    log "applied:${installed}"
    if [ "$WITH_SETUP_UPDATE" = "0" ]; then
        log "next: --apply --with-setup-update installs the plugin schema, then activate in"
    fi
    log "      Administration -> Extending ILIAS -> Plugins (activation is not scripted on purpose)"
    return 0
}

run_status() {
    [ -f "${APP_DIR}/cli/setup.php" ] || die "cli/setup.php not found in ${APP_DIR}"
    php "${APP_DIR}/cli/setup.php" status 2>&1 | grep -i 'plugin' || note "the setup status reported no plugin lines"
    log "activation state and incompatibility flags: Administration -> Extending ILIAS -> Plugins"
}

case "$MODE" in
    check)  if run_check; then exit 0; else exit 1; fi ;;
    apply)  if run_apply; then exit 0; else exit 1; fi ;;
    status) run_status; exit 0 ;;
esac
