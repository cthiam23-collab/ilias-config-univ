#!/usr/bin/env bash
# ===========================================================================
# verify-config.sh - offline checks for the eCampus configuration files
# ---------------------------------------------------------------------------
# Run before a deploy and after any edit to a file in this repository:
#
#   ./verify-config.sh            # all checks, writes nothing
#   ./verify-config.sh --quiet    # failures only
#
# It answers "do these files agree with each other, with ILIAS 11, and with
# ECAMPUS-ADMIN-CONFIG.md" without a running container, a database or the
# network. Exit codes: 0 all checks passed, 1 at least one failed, 2 usage.
#
# What it cannot prove: that ILIAS boots, that a page renders, that a plugin
# activates. Those need a container (see README-COOLIFY.md, "Checks").
#
# One section runs code instead of reading it: set_ini_key is extracted from
# docker-entrypoint.sh and applied to a CRLF client.ini.php fixture, because the
# CRLF defect was invisible to every grep that looked for it.
# ===========================================================================

set -uo pipefail

QUIET=0
case "${1:-}" in
    --quiet) QUIET=1 ;;
    "") ;;
    -h|--help) sed -n '2,/^# ==========/p' "$0"; exit 0 ;;
    *) echo "usage: $0 [--quiet]" >&2; exit 2 ;;
esac

cd "$(dirname "$0")" || exit 2

FAILED=0
PASSED=0

ok()   { PASSED=$((PASSED + 1)); [ "$QUIET" -eq 1 ] || printf '[ OK ] %s\n' "$*"; }
bad()  { FAILED=$((FAILED + 1)); printf '[FAIL] %s\n' "$*"; }
warn() { [ "$QUIET" -eq 1 ] || printf '[WARN] %s\n' "$*"; }
skip() { [ "$QUIET" -eq 1 ] || printf '[SKIP] %s\n' "$*"; }
head_() { [ "$QUIET" -eq 1 ] || printf '\n== %s ==\n' "$*"; }

have() { command -v "$1" >/dev/null 2>&1; }

# ---------------------------------------------------------------------------
# 1. Files that must exist
# ---------------------------------------------------------------------------
head_ "files"
for f in Dockerfile docker-compose.yml docker-entrypoint.sh ilias.ini.php \
         client.ini.php minimal-config.json php.ini nginx.conf nginx-ilias.conf \
         healthcheck.sh backup.sh sync-plugins.sh plugins/plugins.tsv \
         plugins/README.md .env.example verify-config.sh; do
    if [ -f "$f" ]; then ok "$f"; else bad "$f is missing"; fi
done

# ---------------------------------------------------------------------------
# 2. Shell syntax
# ---------------------------------------------------------------------------
# Parse each script with the shell its shebang names. `sh -n` on a bash script
# is not a syntax check but a false failure: on Debian/Ubuntu sh is dash, which
# rejects the process substitution this file uses, while the bash-like sh in
# Git Bash accepts it - so the check passed locally and exited 126-then-1 in CI.
head_ "shell syntax"
interp_for() {
    case "$(head -1 "$1" 2>/dev/null)" in
        *bash*) printf 'bash' ;;
        *) printf 'sh' ;;
    esac
}
for s in docker-entrypoint.sh healthcheck.sh backup.sh sync-plugins.sh \
         verify-config.sh 01-create-directories.sh start-docker.sh; do
    [ -f "$s" ] || continue
    interp="$(interp_for "$s")"
    if ! have "$interp"; then skip "$s ($interp not available)"; continue; fi
    if "$interp" -n "$s" 2>/dev/null; then ok "$s parses ($interp -n)"; else
        bad "$s has a shell syntax error ($interp -n):"; "$interp" -n "$s" 2>&1 | sed 's/^/       /'
    fi
done
[ "$(head -1 docker-entrypoint.sh)" = "#!/bin/sh" ] \
    && ok "entrypoint declares /bin/sh" || bad "entrypoint does not declare #!/bin/sh"

# ---------------------------------------------------------------------------
# 3. JSON validity
# ---------------------------------------------------------------------------
head_ "json"
json_tool=""
if have python3; then json_tool="python3"; elif have python; then json_tool="python"; fi
for j in minimal-config.json coolify.json; do
    [ -f "$j" ] || continue
    if [ -n "$json_tool" ]; then
        if "$json_tool" -m json.tool "$j" >/dev/null 2>&1; then ok "$j is valid JSON"; else bad "$j is not valid JSON"; fi
    else
        skip "$j ($json_tool not available)"
    fi
done

# ---------------------------------------------------------------------------
# 4. INI files: duplicate sections, unknown keys, required keys
# ---------------------------------------------------------------------------
head_ "ini files"
check_ini_sections() {
    file="$1"; shift
    allowed=" $* "
    if grep -qE '^\[[^]]+\][[:space:]]*$' "$file"; then
        dups="$(grep -oE '^\[[^]]+\]' "$file" | sort | uniq -d)"
        if [ -n "$dups" ]; then
            bad "$file repeats section(s): $(printf '%s' "$dups" | tr '\n' ' ')"
        else
            ok "$file has no duplicate sections"
        fi
        unknown=""
        while read -r section; do
            name="${section#[}"; name="${name%]}"
            case "$allowed" in
                *" ${name} "*) ;;
                *) unknown="${unknown} ${name}" ;;
            esac
        done <<EOF
$(grep -oE '^\[[^]]+\]' "$file")
EOF
        if [ -n "$unknown" ]; then
            bad "$file has section(s) ILIAS 11 does not read:${unknown}"
        else
            ok "$file only uses documented ILIAS 11 sections"
        fi
    else
        bad "$file has no sections"
    fi
}

check_ini_sections ilias.ini.php server clients setup tools log https
check_ini_sections client.ini.php server client db auth language layout session cache security sso system log cache_activated_components

# These two counts are quoted in README-COOLIFY.md (5 and 8, "13 section blocks")
# and INSTALLATION-RUNBOOK.md. Pin the exact sets: a renamed or added block fails
# here rather than turning into a "40 admin sections configured" claim later.
# The 40 are runbook checklist rows - database rows an operator sets in the
# panel - not INI sections; nothing in these files carries an administration
# value.
exact_sections() {
    file="$1"; want="$2"
    [ -f "$file" ] || { bad "$file is missing"; return; }
    got="$(grep -oE '^\[[^]]+\]' "$file" | tr -d '[]' | sort | tr '\n' ' ' | sed 's/ $//')"
    n="$(grep -cE '^\[[^]]+\]' "$file")"
    if [ "$got" = "$want" ]; then
        ok "$file holds exactly ${n} sections, as documented"
    else
        bad "$file sections are '${got}', documented set is '${want}'"
    fi
}
exact_sections ilias.ini.php "clients https log server tools"
exact_sections client.ini.php "auth cache client db language layout security server session sso"

# The runbook claims 40 administration rows; count them from the table itself
# (the numbered smoke tests further down do not count), so a dropped row fails.
if [ -f INSTALLATION-RUNBOOK.md ] && have awk; then
    rows="$(awk -F'|' '/^## Step 4/ { exit } /^\| *[0-9]+ *\|/ { gsub(/[^0-9]/, "", $2); print $2 }' INSTALLATION-RUNBOOK.md \
        | tr '\n' ' ' | sed 's/ $//')"
    expect="$(seq 1 40 | tr '\n' ' ' | sed 's/ $//')"
    [ "$rows" = "$expect" ] \
        && ok "runbook lists administration sections 1-40, as documented" \
        || bad "runbook administration rows are '${rows}', expected '${expect}'"
fi

grep -q '^path = "public/data"' ilias.ini.php \
    && ok "ilias.ini.php points [clients] path at public/data (ILIAS 11 docroot layout)" \
    || bad "ilias.ini.php [clients] path is not public/data"

for key in host user pass name port; do
    grep -qE "^${key}[[:space:]]*=" client.ini.php \
        && ok "client.ini.php declares [db] ${key}" \
        || bad "client.ini.php is missing [db] ${key} - ILIAS cannot connect"
done
grep -q '^\[system\]' client.ini.php \
    && bad "client.ini.php template hardcodes a [system] block; setup owns those ids" \
    || ok "client.ini.php leaves the [system] block to setup"

# ---------------------------------------------------------------------------
# 5. Entrypoint: patching a client.ini.php with CRLF line endings
# ---------------------------------------------------------------------------
# ILIAS writes client.ini.php with CRLF. A patcher that treats the trailing CR
# as part of the section name never finds [db] and appends a fresh block, so the
# file ends up with two [db] sections and PHP reads the second one - empty user,
# no database, a container that starts and cannot connect. These checks run the
# function the image ships, extracted from docker-entrypoint.sh, rather than a
# re-typed copy of its logic.
head_ "entrypoint: CRLF ini patch"
ini_work="$(mktemp -d "${TMPDIR:-/tmp}/verify-ini.XXXXXX")"
trap 'rm -rf "$ini_work"' EXIT
sed -n '/^set_ini_key()/,/^}$/p' docker-entrypoint.sh > "${ini_work}/set_ini_key.sh"
grep -qF 'sub(/\r$/, "", line)' docker-entrypoint.sh \
    && ok "set_ini_key strips the CR before comparing section names" \
    || bad "set_ini_key compares section names with the CR attached; a CRLF client.ini.php then gets a second [db]"

if [ ! -s "${ini_work}/set_ini_key.sh" ]; then
    bad "could not extract set_ini_key from docker-entrypoint.sh"
else
    crlf_client="${ini_work}/client.ini.php"
    printf '[system]\r\nINST_ID = "4711"\r\n\r\n[db]\r\nhost = "old-host"\r\nuser = "old-user"\r\npass = "old-pass"\r\nname = "old-name"\r\n\r\n[client]\r\naccess = "0"\r\nlanguage = "en"\r\n' > "$crlf_client"
    (
        . "${ini_work}/set_ini_key.sh"
        set_ini_key "$crlf_client" db host "new-host" &&
        set_ini_key "$crlf_client" db user "new-user" &&
        set_ini_key "$crlf_client" client access "1" &&
        set_ini_key "$crlf_client" db pass "second-pass"
    ) || bad "set_ini_key returned non-zero on a CRLF client.ini.php"

    db_sections="$(grep -c '^\[db\]' "$crlf_client" || true)"
    [ "$db_sections" = "1" ] \
        && ok "set_ini_key patches a CRLF client.ini.php without adding a second [db]" \
        || bad "a CRLF client.ini.php now has ${db_sections} [db] sections; PHP reads the last, empty one"
    grep -q '^host = "new-host"' "$crlf_client" \
        && ok "set_ini_key replaces an existing key's value in a CRLF file" \
        || bad "set_ini_key did not replace [db] host in a CRLF file"
    grep -q 'old-host' "$crlf_client" \
        && bad "the old [db] host survived the patch" \
        || ok "the old [db] host is gone"
    grep -q '^pass = "second-pass"' "$crlf_client" \
        && ok "patching the same CRLF file again still leaves one value per key" \
        || bad "a second patch of the same CRLF file did not take"
    grep -q '^INST_ID = "4711"' "$crlf_client" && grep -q '^access = "1"' "$crlf_client" \
        && ok "sections and keys the entrypoint does not own are left alone" \
        || bad "set_ini_key damaged [system] or failed to patch [client]"

    # The other half of the same defect: a key whose section is the file's last
    # one has no following section to hang it on.
    crlf_tail="${ini_work}/client-tail.ini.php"
    printf '[db]\r\nhost = "only-host"\r\n\r\n[client]\r\naccess = "0"\r\n' > "$crlf_tail"
    (
        . "${ini_work}/set_ini_key.sh"
        set_ini_key "$crlf_tail" client session "3600"
    ) || bad "set_ini_key returned non-zero for a key in the last section"
    grep -q '^session = "3600"' "$crlf_tail" \
        && ok "set_ini_key adds a key to the last section of a CRLF file" \
        || bad "set_ini_key dropped a key whose section is the file's last one"
fi

# Placeholders must be provided by the environment, defaulted in the entrypoint,
# or set in the compose service. One pass over the three sources, then comm per
# template: three processes instead of three greps per variable.
head_ "placeholders"
PROVIDED="$( {
    grep -oE '^[A-Z_]+=' .env.example 2>/dev/null | tr -d '='
    grep -oE '\$\{[A-Z_][A-Z0-9_]*:=' docker-entrypoint.sh 2>/dev/null | sed 's/^\${//; s/:=$//'
    grep -oE '^[[:space:]]*[A-Z_]+:' docker-compose.yml 2>/dev/null | tr -d ' :'
} | sort -u)"
for tpl in ilias.ini.php client.ini.php minimal-config.json; do
    [ -f "$tpl" ] || continue
    used="$(grep -oE '\$\{[A-Z_][A-Z0-9_]*\}' "$tpl" | tr -d '${}' | sort -u)"
    missing="$(comm -23 <(printf '%s\n' "$used") <(printf '%s\n' "$PROVIDED") | tr '\n' ' ')"
    if [ -n "${missing// /}" ]; then
        bad "$tpl uses placeholder(s) nothing provides: ${missing}"
    else
        ok "$tpl placeholders are all provided"
    fi
done

# ---------------------------------------------------------------------------
# 6. Compose
# ---------------------------------------------------------------------------
head_ "compose"
if have docker && docker compose version >/dev/null 2>&1; then
    if ILIAS_DB_PASSWORD=placeholder MYSQL_ROOT_PASSWORD=placeholder \
        docker compose config -q >/dev/null 2>&1; then
        ok "docker compose config parses"
    else
        bad "docker compose config failed:"; ILIAS_DB_PASSWORD=placeholder MYSQL_ROOT_PASSWORD=placeholder \
            docker compose config 2>&1 | sed 's/^/       /' | head -12
    fi
else
    skip "docker compose not available"
fi

# Every ${VAR} the compose file reads must be declared in .env.example,
# otherwise a variable silently stays empty at deploy time.
missing_env=""
for var in $(grep -oE '\$\{[A-Z_][A-Z0-9_]*' docker-compose.yml | tr -d '${' | sort -u); do
    grep -qE "^${var}=" .env.example || missing_env="${missing_env} ${var}"
done
[ -z "$missing_env" ] && ok "compose variables all documented in .env.example" \
    || bad "compose reads variables missing from .env.example:${missing_env}"

# And the other direction: a documented variable that nothing reads is a lie.
DOCUMENTED="$(grep -oE '^[A-Z_]+=' .env.example | tr -d '=' | sort -u)"
CONSUMED="$( {
    grep -oE '\$\{[A-Z_][A-Z0-9_]*' docker-compose.yml | tr -d '${'
    grep -hoE '[A-Z][A-Z0-9_]{2,}' docker-entrypoint.sh Dockerfile
} | sort -u)"
dead_env="$(comm -23 <(printf '%s\n' "$DOCUMENTED") <(printf '%s\n' "$CONSUMED") | tr '\n' ' ')"
[ -z "${dead_env// /}" ] && ok ".env.example documents no dead variable" \
    || bad ".env.example documents variables nothing reads: ${dead_env}"

# No password may have a default value anywhere in the stack.
if grep -nE '(PASSWORD|_PASS)[^:]*:[[:space:]]*"\$\{[A-Z_]+:-' docker-compose.yml >/dev/null 2>&1; then
    bad "docker-compose.yml gives a password variable a default value"
else
    ok "no password variable has a default in docker-compose.yml"
fi

grep -qE 'set \$php_upstream ilias-app:9000' nginx-ilias.conf \
    && ok "nginx proxies PHP to ilias-app:9000 and re-resolves it through Docker DNS" \
    || bad "nginx does not resolve ilias-app:9000 through a variable (stale IP after a redeploy)"
grep -q 'resolver 127.0.0.11' nginx-ilias.conf \
    && ok "nginx uses Docker's embedded DNS" \
    || bad "nginx sets a variable upstream without a resolver; nginx fails to start"
grep -q 'limit_req_zone' nginx-ilias.conf \
    && bad "nginx-ilias.conf declares limit_req_zone (http-context only; nginx fails to load)" \
    || ok "limit_req_zone stays in the http context"
grep -q 'root  */var/www/ilias/public' nginx-ilias.conf \
    && ok "nginx docroot is the ILIAS 11 public/ tree" \
    || bad "nginx docroot is not /var/www/ilias/public"

# ---------------------------------------------------------------------------
# 7. Cron and database writes
# ---------------------------------------------------------------------------
head_ "cli usage"
for f in docker-compose.yml ilias-crontab ilias-cron.service; do
    [ -f "$f" ] || continue
    if grep -qE 'cli/cron\.php (send-mail|purge-log-files|cleanup-temp-files|check-external-links|check-web-links)' "$f"; then
        bad "$f calls a cron subcommand ILIAS 11 does not have"
    else
        ok "$f uses only cli/cron.php run-jobs"
    fi
done
grep -qE 'cli/user-admin\.php' docker-entrypoint.sh \
    && bad "entrypoint calls cli/user-admin.php, which ILIAS 11 does not ship" \
    || ok "entrypoint does not call a non-existent user-admin CLI"
grep -qiE 'INSERT INTO settings|froname' docker-entrypoint.sh \
    && bad "entrypoint writes ILIAS settings rows (guesswork; the panel or apply-ecampus-settings.sh owns them)" \
    || ok "entrypoint issues no SQL against ILIAS"
grep -qE 'E_USER|settings.*froname' ilias-setup-roles.sql 2>/dev/null \
    && bad "ilias-setup-roles.sql writes settings/froname columns" \
    || ok "no setup SQL writes a settings column"

# ---------------------------------------------------------------------------
# 8. PHP configuration
# ---------------------------------------------------------------------------
head_ "php"
for directive in session.hash_function session.trans_sid_modes session.save_handler; do
    case "$directive" in
        session.save_handler) grep -qE "^${directive}" php.ini && ok "php.ini keeps ${directive}" || skip "php.ini omits ${directive}" ;;
        *) grep -qE "^${directive}" php.ini \
               && bad "php.ini sets ${directive}, which PHP 8 removed" \
               || ok "php.ini omits ${directive} (removed in PHP 7.1)" ;;
    esac
done

for pair in "memory_limit:512M" "upload_max_filesize:200M" "post_max_size:210M" "max_execution_time:120" "max_input_vars:10000"; do
    key="${pair%%:*}"; want="${pair##*:}"
    got="$(grep -E "^${key}[[:space:]]*=" php.ini | head -1 | sed 's/.*=[[:space:]]*//' | tr -d ' ')"
    [ "$got" = "$want" ] && ok "php.ini ${key} = ${want} (sheet 7.1)" \
        || bad "php.ini ${key} = '${got}', sheet 7.1 says ${want}"
done

up="$(grep -E '^PHP_UPLOAD_MAX_FILESIZE=' .env.example | cut -d= -f2 | tr -d 'M')"
post="$(grep -E '^PHP_POST_MAX_SIZE=' .env.example | cut -d= -f2 | tr -d 'M')"
if [ -n "$up" ] && [ -n "$post" ] && [ "$post" -gt "$up" ]; then
    ok "post_max_size (${post}M) exceeds upload_max_filesize (${up}M)"
else
    bad "post_max_size must exceed upload_max_filesize in .env.example"
fi

# ---------------------------------------------------------------------------
# 9. Plugin manifest
# ---------------------------------------------------------------------------
head_ "plugins"
manifest="plugins/plugins.tsv"
if [ -f "$manifest" ]; then
    header="$(grep -m1 '^component' "$manifest" || true)"
    [ -n "$header" ] && ok "manifest has a header row" || bad "manifest has no 'component' header row"
    fields="$(printf '%s' "$header" | awk -F'\t' '{ print NF }')"
    [ "$fields" = "7" ] && ok "manifest header has 7 tab-separated columns" \
        || bad "manifest header has ${fields} tab-separated columns, expected 7"
    if have awk; then
        rows_bad="$(awk -F'\t' '
            { gsub(/\r$/, "") }
            /^#/ || /^[[:space:]]*$/ { next }
            $1 == "component" { header = 1; next }
            header && (NF != 7 || $1 == "" || $2 == "" || $3 == "" || $4 == "" || $5 == "" || $6 == "" || $7 == "") {
                print NR; next
            }
            $3 ~ /[^A-Za-z0-9._-]/ { print NR; next }
        ' "$manifest")"
        if [ -n "$rows_bad" ]; then
            bad "manifest has malformed row(s): ${rows_bad//$'\n'/, }"
        else
            ok "manifest rows are well formed"
        fi
    fi
    grep -q 'public/Customizing/global/plugins' plugins/README.md \
        && ok "plugin documentation names the ILIAS 11 plugin root" \
        || bad "plugins/README.md does not name public/Customizing/global/plugins"
    grep -q 'composer du' sync-plugins.sh \
        && ok "sync-plugins.sh rebuilds the classmap" \
        || bad "sync-plugins.sh never runs composer du; plugins would stay invisible"
    grep -q 'vendor-dir' sync-plugins.sh \
        && ok "sync-plugins.sh reads config.vendor-dir instead of assuming the classmap path" \
        || bad "sync-plugins.sh hardcodes vendor/composer/autoload_classmap.php; ILIAS 11 writes vendor/composer/vendor/composer/autoload_classmap.php"
    grep -q 'ilias_max_version' sync-plugins.sh \
        && ok "sync-plugins.sh reads plugin.php as ILIAS defines it (\$id/\$version/\$ilias_max_version)" \
        || bad "sync-plugins.sh does not read plugin.php's ILIAS metadata"
    # The volume name is duplicated in the compose file and the plugin README.
    # When they drift, the operator mounts one volume and documents another.
    if grep -q 'ilias-customizing:/var/www/ilias/public/Customizing' docker-compose.yml \
        && grep -q '`ilias-customizing`' plugins/README.md; then
        ok "compose and plugin documentation name the same Customizing volume"
    else
        bad "docker-compose.yml and plugins/README.md disagree on the Customizing volume name"
    fi
fi

# ---------------------------------------------------------------------------
# 10. Secrets
# ---------------------------------------------------------------------------
head_ "secrets"
# The question is what reached the repository, so this scans files git tracks.
# A local .env is supposed to hold real values and is reported separately.
SECRET_RE='AbsUni(Db|Root|Coadmin|Mail|RestBridge|2025)[A-Za-z0-9!]*'
# Report the files, never the matched line: a check that prints the credential it
# found puts it in the CI log, which is the same leak with extra steps.
if git rev-parse --git-dir >/dev/null 2>&1; then
    leaked="$(git grep -lE "$SECRET_RE" -- . ':!verify-config.sh' 2>/dev/null | sort -u || true)"
else
    leaked="$(grep -rlE "$SECRET_RE" --include='*.md' --include='*.sh' \
                --include='*.env' --include='*.json' --include='*.yml' --include='*.php' \
                --include='*.sql' --exclude='.env' --exclude='verify-config.sh' . 2>/dev/null \
                | sed 's|^\./||' | sort -u || true)"
fi
if [ -n "$leaked" ]; then
    bad "a literal credential is committed in the repository (file names only):"
    printf '%s\n' "$leaked" | sed 's/^/       /'
else
    ok "no known estate credential appears in a tracked file"
fi
if [ -f .env ] && grep -qE "$SECRET_RE" .env 2>/dev/null; then
    warn ".env (untracked) still holds credentials this repository used to publish — rotate them, do not just edit the file"
fi
grep -q '^\[TEMPLATE\]' .env.example 2>/dev/null \
    && bad ".env.example starts with a [TEMPLATE] line, which dotenv reads as a key" \
    || ok ".env.example is a valid dotenv file"

# ---------------------------------------------------------------------------
# 11. Image
# ---------------------------------------------------------------------------
head_ "image"
count_health="$(grep -c '^HEALTHCHECK' Dockerfile || true)"
[ "$count_health" = "1" ] && ok "Dockerfile has exactly one HEALTHCHECK" \
    || bad "Dockerfile has ${count_health} HEALTHCHECK instructions (the last one silently wins)"
grep -q 'cli/setup.php' Dockerfile \
    && ok "image build verifies it downloaded an ILIAS tree with cli/setup.php" \
    || bad "Dockerfile does not verify the ILIAS download"
grep -q 'public/Customizing/global/plugins' Dockerfile \
    && ok "image creates the plugin root" \
    || bad "image does not create public/Customizing/global/plugins"
grep -q 'addgroup -g 1000 www-data' Dockerfile \
    && bad "Dockerfile recreates www-data, which the PHP base image already provides" \
    || ok "Dockerfile reuses the base image's www-data user"

# ---------------------------------------------------------------------------
# 12. Health check
# ---------------------------------------------------------------------------
# The probe has to speak MySQL 8's default authentication. Alpine's mysql client
# is MariaDB's and cannot (caching_sha2_password), so it reported a healthy
# database as down and marked every container unhealthy.
head_ "healthcheck"
grep -q 'new PDO' healthcheck.sh \
    && ok "healthcheck.sh probes the database through PHP's PDO" \
    || bad "healthcheck.sh has no PDO probe; the health check must use the driver that serves the pages"
if grep -vE '^[[:space:]]*#' healthcheck.sh | grep -qE '(^|[[:space:];&|(])(mysql|mysqladmin)[[:space:]]'; then
    bad "healthcheck.sh invokes the mysql client, which cannot authenticate against MySQL 8's caching_sha2_password"
else
    ok "healthcheck.sh does not shell out to the mysql client"
fi

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
printf '\n%d check(s) passed, %d failed\n' "$PASSED" "$FAILED"
[ "$FAILED" -eq 0 ] || exit 1
exit 0
