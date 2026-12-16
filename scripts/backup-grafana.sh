#!/usr/bin/env bash
# Run on the Docker host before a Grafana upgrade.
set -euo pipefail
umask 077

volume=docker_grafana_data
container=$(docker inspect --type container --format '{{.Id}}' grafana)
mounted=$(docker inspect --format '{{range .Mounts}}{{if eq .Destination "/var/lib/grafana"}}{{.Name}}{{end}}{{end}}' "$container")
[[ "$mounted" == "$volume" ]] || { echo "Unexpected Grafana volume" >&2; exit 1; }
source_dir=$(docker volume inspect --format '{{.Mountpoint}}' "$volume")
[[ -s "$source_dir/grafana.db" ]] || { echo "Expected a local Grafana SQLite database" >&2; exit 1; }
[[ "$(docker inspect --format '{{.State.Running}}' "$container")" == true ]] || {
  echo "Grafana must be running before backup" >&2
  exit 1
}

mkdir -p /var/backups/evmanager
dest=$(mktemp -d "/var/backups/evmanager/grafana-$(date -u +%Y%m%dT%H%M%SZ)-XXXXXXXX")
docker inspect --format '{{.Config.Image}} {{.Image}}' "$container" > "$dest/image.txt"

restart() {
  docker start "$container" >/dev/null || {
    echo "Grafana failed to restart. Check the container immediately." >&2
    exit 1
  }
}
trap restart EXIT
docker stop --time 60 "$container" >/dev/null
[[ "$(docker inspect --format '{{.State.Running}}' "$container")" == false ]]
tar --numeric-owner -C "$source_dir" -czf "$dest/data.tar.gz" .
tar -tzf "$dest/data.tar.gz" > "$dest/contents.txt"
grep -Fxq './grafana.db' "$dest/contents.txt"
restart
trap - EXIT
cd "$dest"
sha256sum data.tar.gz image.txt contents.txt > SHA256SUMS
sha256sum --check SHA256SUMS
echo "Verified Grafana backup directory: $dest"
