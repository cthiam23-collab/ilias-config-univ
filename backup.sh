#!/bin/sh
# ===========================================================================
# backup.sh - one ILIAS backup run (database + both data trees)
# ---------------------------------------------------------------------------
# Run daily from the ilias-backup container, or by hand:
#   docker exec ilias-backup /bin/sh /usr/local/bin/backup.sh
#
# A usable restore needs all three pieces; the ILIAS 11 installation guide lists
# them explicitly, and a dump without public/data restores an installation that
# cannot boot because client.ini.php lives there:
#   1. the database dump,
#   2. public/data          - client.ini.php and error logs (inside the docroot),
#   3. the external data dir - uploaded files, certificates, exports.
#
# Exit codes: 0 a verified backup was written, 1 the run failed, 2 usage or a
# refusal to run (missing credential). No password is ever printed.
# ===========================================================================

set -eu

: "${MYSQL_HOST:=mysql}"
: "${MYSQL_PORT:=3306}"
: "${MYSQL_DATABASE:=ilias_abs}"
: "${MYSQL_USER:=ilias_abs}"
: "${BACKUP_DIR:=/backups}"
: "${BACKUP_KEEP:=7}"
: "${DATA_DIR:=/var/www/ilias-data}"
: "${PUBLIC_DATA_DIR:=/var/www/ilias/public/data}"

log() { printf '[backup] %s\n' "$*"; }
die() { printf '[backup] ERROR: %s\n' "$*" >&2; exit 1; }

[ -n "${MYSQL_PASSWORD:-}" ] || { printf '[backup] ERROR: MYSQL_PASSWORD is not set\n' >&2; exit 2; }
[ -d "$DATA_DIR" ] || die "data directory ${DATA_DIR} is not mounted"
[ -d "$PUBLIC_DATA_DIR" ] || die "public data directory ${PUBLIC_DATA_DIR} is not mounted"

mkdir -p "$BACKUP_DIR"
stamp="$(date -u +%Y%m%dT%H%M%SZ)"
dump="${BACKUP_DIR}/ilias-db-${stamp}.sql.gz"
data_archive="${BACKUP_DIR}/ilias-data-${stamp}.tar.gz"
public_archive="${BACKUP_DIR}/ilias-public-data-${stamp}.tar.gz"

cleanup_partial() {
    rm -f "$dump" "$data_archive" "$public_archive"
}
trap 'cleanup_partial' INT TERM

# --single-transaction keeps the dump consistent without locking the portal;
# --quick streams rows instead of buffering them. The password goes through the
# environment so it does not appear in `ps` or in this container's log.
log "dumping database ${MYSQL_DATABASE}"
if ! MYSQL_PWD="$MYSQL_PASSWORD" mysqldump \
        --host="$MYSQL_HOST" --port="$MYSQL_PORT" --user="$MYSQL_USER" \
        --single-transaction --quick --no-tablespaces \
        "$MYSQL_DATABASE" | gzip -c > "$dump"; then
    cleanup_partial
    die "mysqldump failed"
fi

log "archiving ${DATA_DIR}"
if ! tar -czf "$data_archive" -C "$(dirname "$DATA_DIR")" "$(basename "$DATA_DIR")"; then
    cleanup_partial
    die "archive of ${DATA_DIR} failed"
fi

log "archiving ${PUBLIC_DATA_DIR}"
if ! tar -czf "$public_archive" -C "$(dirname "$PUBLIC_DATA_DIR")" "$(basename "$PUBLIC_DATA_DIR")"; then
    cleanup_partial
    die "archive of ${PUBLIC_DATA_DIR} failed"
fi

# A gzip file that cannot be listed is a truncated backup, which looks like a
# backup until the day it is needed.
for archive in "$dump" "$data_archive" "$public_archive"; do
    if ! gzip -t "$archive"; then
        cleanup_partial
        die "${archive} is not a valid gzip archive"
    fi
done

log "wrote $(du -h "$dump" | cut -f1) $(basename "$dump"), $(du -h "$data_archive" | cut -f1) $(basename "$data_archive"), $(du -h "$public_archive" | cut -f1) $(basename "$public_archive")"

# Retention: keep the newest BACKUP_KEEP runs of each kind.
for prefix in ilias-db- ilias-data- ilias-public-data-; do
    ls -1t "${BACKUP_DIR}/${prefix}"* 2>/dev/null \
        | tail -n +"$((BACKUP_KEEP + 1))" \
        | while read -r old; do
              log "removing expired backup $(basename "$old")"
              rm -f "$old"
          done
done

log "done"
exit 0
