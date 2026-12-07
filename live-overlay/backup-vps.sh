#!/usr/bin/env bash
# ===========================================================================
# ecampus-backup.sh - live Coolify eCampus backup (one run)
# ---------------------------------------------------------------------------
# Installed as /usr/local/sbin/ecampus-backup.sh and run by
# ecampus-backup.service / ecampus-backup.timer.
#
# A restore of this ILIAS installation needs four pieces:
#   1. the MariaDB dump (all databases; ilias is the one that matters),
#   2. /var/iliasdata/ilias (uploaded files, certificates, exports, chat cfg),
#   3. /var/www/html/public/data (client.ini.php, error logs, global.php),
#   4. /var/www/html/public/Customizing (the 25 plugins plus any added later).
# The fourth was missing from the first run; without it a restore loses every
# plugin that was added through the ILIAS panel after the image was built.
# ===========================================================================
set -euo pipefail

project="${1:?usage: ecampus-backup.sh <coolify-compose-project> [backup-root]}"
backup_root="${2:-/var/backups/ecampus}"
retention_days="${BACKUP_RETENTION_DAYS:-14}"

if [[ ! "$project" =~ ^[a-zA-Z0-9][a-zA-Z0-9_.-]+$ ]]; then
  echo "Invalid compose project name." >&2
  exit 2
fi
if [[ "$backup_root" != /var/backups/* || "$backup_root" == /var/backups/ ]]; then
  echo "Backup root must be a dedicated directory below /var/backups." >&2
  exit 2
fi
if [[ ! "$retention_days" =~ ^[0-9]+$ ]] || (( retention_days < 7 )); then
  echo "BACKUP_RETENTION_DAYS must be an integer of at least 7." >&2
  exit 2
fi

container_for() {
  docker ps \
    --filter "label=com.docker.compose.project=${project}" \
    --filter "label=com.docker.compose.service=$1" \
    --format '{{.Names}}' | head -n 1
}

db_container="$(container_for db)"
ilias_container="$(container_for ilias)"
if [[ -z "$db_container" || -z "$ilias_container" ]]; then
  echo "Could not find running db and ilias containers for ${project}." >&2
  exit 1
fi

stamp="$(date -u +%Y%m%dT%H%M%SZ)"
commit="$(docker inspect --format '{{ index .Config.Labels "com.docker.compose.project.config_files" }}' "$ilias_container" 2>/dev/null || true)"
destination="${backup_root}/${stamp}"
mkdir -p "$destination"
umask 077

docker exec "$db_container" sh -lc \
  'exec mariadb-dump -uroot -p"$MARIADB_ROOT_PASSWORD" --all-databases --single-transaction --routines --events' \
  | gzip -9 > "${destination}/mariadb-all.sql.gz"
docker exec "$ilias_container" tar -C /var/iliasdata/ilias -czf - . \
  > "${destination}/iliasdata.tar.gz"
docker exec "$ilias_container" tar -C /var/www/html/public/data -czf - . \
  > "${destination}/public-data.tar.gz"
docker exec "$ilias_container" tar -C /var/www/html/public/Customizing -czf - . \
  > "${destination}/customizing.tar.gz"

cat > "${destination}/manifest.txt" <<EOF
created_utc=${stamp}
compose_project=${project}
ilias_container=${ilias_container}
db_container=${db_container}
compose_config=${commit}
EOF

(
  cd "$destination"
  gzip -t mariadb-all.sql.gz
  tar -tzf iliasdata.tar.gz >/dev/null
  tar -tzf public-data.tar.gz >/dev/null
  tar -tzf customizing.tar.gz >/dev/null
  sha256sum mariadb-all.sql.gz iliasdata.tar.gz public-data.tar.gz customizing.tar.gz manifest.txt > SHA256SUMS
  sha256sum -c SHA256SUMS
)

find "$backup_root" -mindepth 1 -maxdepth 1 -type d -mtime "+${retention_days}" -exec rm -rf -- {} +
echo "$destination"
