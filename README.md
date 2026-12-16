# EVManager Monitoring

Docker- und Host-Monitoring für einen Dokploy-Host mit Grafana, Prometheus, cAdvisor und node-exporter.

## Einrichtung in Dokploy

1. Diesen Repository-Branch als Compose-Anwendung auswählen.
2. Das externe Docker-Netzwerk `dokploy-network` muss bereits existieren.
3. Die Variablen aus `.env.example` in Dokploy setzen. Ein starkes `GRAFANA_ADMIN_PASSWORD` und `GRAFANA_DOMAIN` ohne Protokoll oder Pfad sind verpflichtend.
4. DNS der Domain auf den Host richten. Die Traefik-Konfiguration erwartet den EntryPoint `websecure` und den Zertifikatsresolver `letsencrypt`.
5. Manuell deployen und Grafana unter `https://<GRAFANA_DOMAIN>` öffnen.

Grafana erfordert eine Anmeldung. Bei bestehenden Grafana-Daten ändern die Admin-Umgebungsvariablen das bereits gespeicherte Passwort nicht.

## Dashboards und Daten

- **Docker & Host Monitoring**: Container-Auslastung, Host-CPU, RAM, Dateisystem und I/O.
- **EVManager Monitoring**: zusätzliche Containeransichten und vorbereitete App-Panels.

Prometheus scrapt aktuell ausschließlich Prometheus, cAdvisor und node-exporter. App-Panels bleiben ohne zusätzliche Integration leer; das ist kein Nachweis eines App-Ausfalls. Für die Integration müssen der tatsächliche, erreichbare App-Service und Port in `monitoring/prometheus/prometheus.yml` ergänzt werden. Der Jobname muss zum Dashboard passen, etwa `evmanager`.

Die App muss dafür passende Metriken bereitstellen:
- `http_requests_total{route,method,status}`
- `http_request_duration_seconds_bucket{route,method,le}`

Die Containerfilter im EVManager-Dashboard erwarten Namen mit evmanager, frontend, backend bzw. dev/prod. Vor Nutzung gegen die tatsächlichen cAdvisor-Labels prüfen. Datenbankpanels zeigen Containerressourcen, keine Query-Metriken.

Alarmierung und zentrale Logs sind derzeit **nicht implementiert**.

## Betrieb

Metriken werden standardmäßig 15 Tage aufbewahrt; `PROMETHEUS_RETENTION` passt das Zeitfenster an. Den Speicherverbrauch zusätzlich überwachen.

Persistente Volumes heißen weiterhin `docker_prometheus_data` und `docker_grafana_data`. Vor Updates sichern; `docker compose down -v` löscht Daten. Die festen Container- und Netzwerknamen erlauben nur eine solche Installation pro Host.

Dashboard-Änderungen im Grafana-UI sind nicht automatisch im Repository gespeichert und können durch Provisionierung überschrieben werden. Dauerhafte Änderungen als JSON ins Repository übernehmen.

Grafana is pinned to `grafana/grafana:13.4.0`. The other services still use `latest`. Avoid pulling unrelated images during a Grafana upgrade. cAdvisor runs with privileged host access.

## Prüfung vor Deployment

Mit gesetzten Variablen bzw. einer lokalen `.env`:

```sh
docker compose config --quiet
docker compose run --rm --no-deps --entrypoint promtool prometheus check config /etc/prometheus/prometheus.yml
```

Nach Deployment in Grafana über Explore `up` abfragen: alle drei konfigurierten Targets sollten 1 liefern. Anschließend Hostwerte und Containernamen mit dem tatsächlichen Host vergleichen.

Es werden keine Hostports veröffentlicht; der Zugriff erfolgt über Traefik. Ein unverändertes lokales `docker compose up` ohne Dokploy-Netzwerk und Traefik ist daher kein vollständiges lokales Setup.

## Upgrade Grafana to 13.4.0

1. Record the current image ID, deployed Git revision and Grafana version. Save the Dokploy configuration securely. Confirm that Grafana uses the existing `docker_grafana_data` volume.
2. On the Docker host, run `sudo bash scripts/backup-grafana.sh` from this checkout. The script stops only Grafana, archives the volume under `/var/backups/evmanager`, verifies the archive and restarts Grafana. Copy the completed backup directory to independent storage and verify it there with `shasum -a 256 -c SHA256SUMS`. Keep the archive private.
3. Deploy the reviewed revision of `docker-compose.yml` in the existing Dokploy monitoring stack. Keep the existing volume and configuration. Do not remove volumes or force a refresh of unrelated images.
4. Check startup logs for migration or provisioning errors. Confirm that `/api/health` reports version `13.4.0` and database status `ok`. Sign in, open both dashboards and run `up` in Explore. Confirm that Prometheus, cAdvisor and node-exporter are healthy.

For rollback, stop Grafana and preserve the failed state. Restore the verified pre-upgrade data into a clean volume with the original ownership and permissions. Point the previous image and configuration at the restored volume. Verify health and dashboard access before retiring any backup.

[Docker image](https://grafana.com/grafana/download/13.4.0?edition=oss&platform=docker) · [Upgrade guide](https://grafana.com/docs/grafana/latest/upgrade-guide/upgrade-v13/upgrade-v13.4/)
