#!/bin/sh
# ===========================================================================
# sync-plugins.sh - verify and install ILIAS 11 plugins from a manifest
# ---------------------------------------------------------------------------
# This is the live eCampus variant of ilias-setup/sync-plugins.sh. The live
# image keeps ILIAS at /var/www/html, has no git binary, and its composer
# post-autoload-dump hook (cli/setup.php build) fails on an unrelated Component
# objective. The live image therefore rebuilds only the classmap
# (`composer du --no-scripts`) and regenerates artifacts/plugin_data.php with
# the image's own plugin-artifacts.php.
#
#   sync-plugins.sh --check      read-only drift report; exit 1 on drift
#   sync-plugins.sh --ensure     rebuild classmap/artifact only when --check
#                                finds drift (safe at container start)
#   sync-plugins.sh --apply      install/upgrade manifest plugins, rebuild,
#                                verify. Add --with-setup-update for schemas.
#   sync-plugins.sh --status     print the ILIAS setup's plugin lines
#   sync-plugins.sh --list       list every installed plugin with its header
#
# Exit codes: 0 in sync/applied, 1 drift or failed run, 2 usage or refusal.
#
# --check validates the whole plugin tree, not only the manifest rows, because
# the live image ships 25 plugins and only the classmap/artifact decide whether
# ILIAS can see them. A volume that lost its contents, or a classmap left
# behind by a previous image, is drift even when the manifest is empty.
#
# Activation is deliberately not scripted. ILIAS installs a plugin without
# activating it on an existing installation, and the panel is the writer that
# keeps the component cache consistent.
# ===========================================================================

set -eu

APP_DIR="${ILIAS_APP_DIR:-/var/www/html}"
APP_DIR="${APP_DIR%/}"
DATA_DIR="${ILIAS_DATA_DIR:-${APP_DIR}/public/data}"
DATA_DIR="${DATA_DIR%/}"
CLIENT_ID="${ILIAS_CLIENT:-default}"
MANIFEST="${ILIAS_PLUGIN_MANIFEST:-/opt/ecampus/plugins.tsv}"
SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
LOCAL_DIR="${ILIAS_PLUGIN_LOCAL_DIR:-${SCRIPT_DIR}/local}"
# Keep these inside the client directory. ILIAS 11's ClientIdReadObjective
# treats every directory directly under public/data as a candidate client.
CACHE_DIR="${DATA_DIR}/${CLIENT_ID}/plugin-cache"
BACKUP_DIR="${DATA_DIR}/${CLIENT_ID}/plugin-backups"
PLUGIN_ROOT="${APP_DIR}/public/Customizing/global/plugins"
ARTIFACT_HELPER="${ILIAS_PLUGIN_ARTIFACT_HELPER:-/usr/local/share/ilias/init/plugin-artifacts.php}"
TAB="$(printf '\t')"

MODE=""
WITH_SETUP_UPDATE=0
DRIFT=0
PLUGIN_COUNT=0

usage() {
    cat <<'USAGE'
Usage: sync-plugins.sh --check | --ensure | --apply [--with-setup-update] | --status | --list

  --check              verify the tree and the manifest (writes nothing)
  --ensure             rebuild classmap and plugin_data only if --check drifts
  --apply              install/upgrade manifest plugins, then rebuild and verify
  --with-setup-update  with --apply: also run `php cli/setup.php update` (plugin schema)
  --status             print the ILIAS setup's plugin lines (read-only)
  --list               print every installed plugin and its version range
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
        --ensure) MODE="ensure" ;;
        --apply) MODE="apply" ;;
        --status) MODE="status" ;;
        --list) MODE="list" ;;
        --with-setup-update) WITH_SETUP_UPDATE=1 ;;
        -h|--help) usage; exit 0 ;;
        *) printf 'Unknown argument: %s\n' "$arg" >&2; usage >&2; exit 2 ;;
    esac
done
[ -n "$MODE" ] || { usage >&2; exit 2; }
if [ "$WITH_SETUP_UPDATE" = "1" ] && [ "$MODE" != "apply" ]; then
    die "--with-setup-update is only valid with --apply"
fi

# ---------------------------------------------------------------------------
# Manifest
# ---------------------------------------------------------------------------
manifest_rows() {
    [ -f "$MANIFEST" ] || return 0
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
# ILIAS tree helpers
# ---------------------------------------------------------------------------
# ILIAS 11 sets "config": {"vendor-dir": "./vendor/composer/vendor"}, so the
# classmap is not at vendor/composer/autoload_classmap.php. Read the vendor dir
# from composer.json instead of assuming either layout.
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
        fail "no composer classmap under ${APP_DIR} (config.vendor-dir included); run 'composer du --no-scripts'"
        return 1
    fi
    if ! grep -qF "$rel" "$cm"; then
        fail "${plugin}: not in ${cm#${APP_DIR}/} - ILIAS will not list it until the classmap is rebuilt"
        return 1
    fi
    return 0
}

# A real ILIAS plugin.php is a list of assignments - $id, $version,
# $ilias_min_version, $ilias_max_version - and defines no class at all.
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
    php_file="${target}/plugin.php"
    if [ ! -d "$target" ]; then
        fail "${plugin}: missing directory ${target}"
        return 1
    fi
    if [ ! -f "$php_file" ]; then
        fail "${plugin}: no plugin.php in ${target}"
        return 1
    fi
    plugin_id="$(plugin_var "$php_file" id)"
    if [ -z "$plugin_id" ]; then
        fail "${plugin}: plugin.php declares no \$id; it is not an ILIAS plugin"
        return 1
    fi
    version="$(plugin_var "$php_file" version)"
    min_v="$(plugin_var "$php_file" ilias_min_version)"
    max_v="$(plugin_var "$php_file" ilias_max_version)"
    [ -n "$version" ] || warn "${plugin}: plugin.php declares no \$version"
    log "${plugin}: id ${plugin_id}, version ${version:-?}, ILIAS ${min_v:-?} - ${max_v:-?}"
    check_classmap_entry "$target" "$plugin" || return 1
    return 0
}

plugin_data_check() {
    [ -f "$ARTIFACT_HELPER" ] || { note "plugin artifact helper not present; skipping plugin_data check"; return 0; }
    output="$(php "$ARTIFACT_HELPER" --check 2>&1)" || {
        fail "plugin_data is stale: $(printf '%s\n' "$output" | tail -1)"
        return 1
    }
    return 0
}

check_all_plugins() {
    PLUGIN_COUNT=0
    seen=""
    files="$(find "$PLUGIN_ROOT" -type f -name plugin.php -print 2>/dev/null | sort)"
    if [ -z "$files" ]; then
        fail "no plugin.php under ${PLUGIN_ROOT} (is the Customizing volume mounted?)"
        return 1
    fi
    while IFS= read -r php_file; do
        [ -n "$php_file" ] || continue
        target="$(dirname "$php_file")"
        plugin="$(basename "$target")"
        PLUGIN_COUNT=$((PLUGIN_COUNT + 1))
        case " ${seen} " in
            *" ${plugin} "*) fail "duplicate plugin name '${plugin}' in the tree" ;;
        esac
        seen="${seen} ${plugin}"
        check_plugin "$target" "$plugin" || true
    done <<EOF
$files
EOF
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

    check_all_plugins

    rows="$(manifest_rows)"
    if [ -n "$rows" ]; then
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
    else
        log "manifest lists no additional plugins; checking the installed tree only"
    fi

    plugin_data_check || true

    if [ "$DRIFT" -gt 0 ]; then
        log "${DRIFT} drift(s) found"
        return 1
    fi
    log "every one of the ${PLUGIN_COUNT} installed plugin(s) declares an \$id and is in the classmap and plugin_data"
    return 0
}

# ---------------------------------------------------------------------------
# Rebuild
# ---------------------------------------------------------------------------
rebuild_artifacts() {
    [ -f "${APP_DIR}/composer.json" ] || die "no composer.json in ${APP_DIR}; cannot rebuild the classmap"
    command -v composer >/dev/null 2>&1 || die "composer not found; it ships with the application image"

    COMPOSER_ALLOW_SUPERUSER=1
    export COMPOSER_ALLOW_SUPERUSER
    composer_bin="$(command -v composer)"
    log "rebuilding the classmap (composer du --no-scripts)"
    # The image's Dockerfile runs the build-time rebuild as
    # `php -d memory_limit=8G /usr/local/bin/composer ...`; the ILIAS classmap
    # over 25 plugins does not fit in the 512M web limit.
    if ! ( cd "$APP_DIR" && php -d memory_limit=8G "$composer_bin" du --no-scripts --no-interaction --quiet ); then
        return 1
    fi

    if [ -f "$ARTIFACT_HELPER" ]; then
        log "regenerating artifacts/plugin_data.php"
        if ! php "$ARTIFACT_HELPER"; then
            return 1
        fi
    else
        warn "plugin artifact helper not present; classmap rebuilt, plugin_data untouched"
    fi
    return 0
}

run_ensure() {
    if run_check; then
        log "plugin tree is consistent; nothing rebuilt"
        return 0
    fi
    warn "drift found; rebuilding classmap and plugin_data (no plugin code is changed)"
    if ! rebuild_artifacts; then
        warn "rebuild failed; the plugin tree is unchanged"
        return 1
    fi
    if ! run_check; then
        warn "drift remains: a manifest plugin may be missing; run --apply"
        return 1
    fi
    log "plugin tree repaired"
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
    if ! tar -czf "$archive" -C "$(dirname "$target")" "$(basename "$target")"; then
        die "could not back up ${plugin} to ${archive}"
    fi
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
            command -v git >/dev/null 2>&1 || die \
                "git is not installed in this image; use a local source under ${LOCAL_DIR} or rebuild the image with git"
            cache="${CACHE_DIR}/${plugin}"
            mkdir -p "$CACHE_DIR"
            case "$ref" in
                [0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]*)
                    rm -rf "$cache"
                    mkdir -p "$cache"
                    note "${plugin}: initializing repository for pinned commit ${ref}"
                    git -C "$cache" init -q || die "git init failed for ${plugin}"
                    git -C "$cache" remote add origin "$source" || die "git remote add failed for ${plugin}"
                    git -C "$cache" fetch --depth 1 origin "$ref" >/dev/null 2>&1 \
                        || die "git fetch failed for ${plugin} (${ref})"
                    git -C "$cache" checkout -q FETCH_HEAD || die "git checkout failed for ${plugin} (${ref})"
                    ;;
                HEAD)
                    rm -rf "$cache"
                    git clone --depth 1 "$source" "$cache" >/dev/null 2>&1 \
                        || die "git clone failed for ${plugin} (${source})"
                    ;;
                *)
                    if [ -d "${cache}/.git" ]; then
                        note "${plugin}: updating cached clone to ${ref}"
                        git -C "$cache" fetch --depth 1 origin "$ref" >/dev/null 2>&1 \
                            || die "git fetch failed for ${plugin} (${ref})"
                        git -C "$cache" checkout -q FETCH_HEAD || die "git checkout failed for ${plugin} (${ref})"
                    else
                        rm -rf "$cache"
                        note "${plugin}: cloning ${source} at ${ref}"
                        git clone --depth 1 --branch "$ref" "$source" "$cache" >/dev/null 2>&1 \
                            || die "git clone failed for ${plugin} (${source} ${ref})"
                    fi
                    ;;
            esac
            SOURCE_DIR="$cache"
            ;;
        local/*)
            SOURCE_DIR="${LOCAL_DIR}/${source#local/}"
            [ -d "$SOURCE_DIR" ] || die "local source for ${plugin} not found: ${SOURCE_DIR}"
            ;;
        /*)
            SOURCE_DIR="$source"
            [ -d "$SOURCE_DIR" ] || die "local source for ${plugin} not found: ${SOURCE_DIR}"
            ;;
        *)
            SOURCE_DIR="${SCRIPT_DIR}/../${source}"
            [ -d "$SOURCE_DIR" ] || die "local source for ${plugin} not found: ${SOURCE_DIR}"
            ;;
    esac
}

copy_plugin() {
    plugin="$1"; source_dir="$2"; target="$3"
    mkdir -p "$(dirname "$target")"
    [ -d "$target" ] && rm -rf "$target"
    mkdir -p "$target"
    if ! tar -C "$source_dir" --exclude='.git' -cf - . | tar -C "$target" -xf -; then
        die "could not copy ${plugin} into ${target}"
    fi
    chown -R www-data:www-data "$target" 2>/dev/null \
        || chown -R root:root "$target" 2>/dev/null || true
    chmod -R u+rwX,go+rX "$target"
    log "${plugin}: installed into ${target#${APP_DIR}/}"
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
    rebuild_artifacts || warn "rebuild failed after rollback; run 'composer du --no-scripts' and the artifact helper by hand"
}

run_apply() {
    [ -d "$PLUGIN_ROOT" ] || die "plugin root ${PLUGIN_ROOT} does not exist"
    rows="$(manifest_rows)"
    if [ -z "$rows" ]; then
        log "manifest lists no plugins; ensuring the installed tree is consistent"
        run_ensure
        return $?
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

    if ! rebuild_artifacts; then
        restore_backups
        die "classmap/artifact rebuild failed; plugin directories were rolled back"
    fi

    if [ "$WITH_SETUP_UPDATE" = "1" ]; then
        log "running cli/setup.php update (installs/updates plugin database schema)"
        if ! ( cd "$APP_DIR" && php "${APP_DIR}/cli/setup.php" update --yes ); then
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
    output="$(cd "$APP_DIR" && timeout 120 php -d 'error_reporting=E_ALL & ~E_DEPRECATED' "${APP_DIR}/cli/setup.php" status 2>&1)" || true
    printf '%s\n' "$output" | grep -i 'plugin' || note "the setup status reported no plugin lines"
    log "activation state and incompatibility flags: Administration -> Extending ILIAS -> Plugins"
}

run_list() {
    [ -d "$PLUGIN_ROOT" ] || die "plugin root ${PLUGIN_ROOT} does not exist"
    find "$PLUGIN_ROOT" -type f -name plugin.php -print 2>/dev/null | sort | while IFS= read -r php_file; do
        target="$(dirname "$php_file")"
        plugin="$(basename "$target")"
        id="$(plugin_var "$php_file" id)"
        version="$(plugin_var "$php_file" version)"
        min_v="$(plugin_var "$php_file" ilias_min_version)"
        max_v="$(plugin_var "$php_file" ilias_max_version)"
        printf '%s\t%s\t%s\t%s\t%s\n' "$plugin" "${id:-?}" "${version:-?}" "${min_v:-?}" "${max_v:-?}"
    done
}

case "$MODE" in
    check)  if run_check; then exit 0; else exit 1; fi ;;
    ensure) if run_ensure; then exit 0; else exit 1; fi ;;
    apply)  if run_apply; then exit 0; else exit 1; fi ;;
    status) run_status; exit 0 ;;
    list)   run_list; exit 0 ;;
esac
