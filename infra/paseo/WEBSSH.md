# WebSSH am Hetzner-Host

## A. Nur lesen, vor jeder Freigabe

In separater WebSSH-Sitzung am Host mit Docker-Rechten. Keine IDE-Shell.
Keine vollständigen Inspects, Logs oder Umgebungsdateien weitergeben.

```bash
uname -m
systemctl is-enabled docker
docker compose version
docker compose ls
docker ps -a --format '{{.Names}} {{.Status}} {{.Networks}}'
docker ps -aq | xargs -r docker inspect -f '{{.Name}} {{.HostConfig.RestartPolicy.Name}} {{index .Config.Labels "com.docker.compose.service"}} {{index .Config.Labels "com.docker.compose.project.working_dir"}}'
free -h
df -h / "$(docker info -f '{{.DockerRootDir}}')"
docker system df
docker stats --no-stream --format '{{.Name}} {{.CPUPerc}} {{.MemUsage}}'
```

Erst nach Namenabgleich folgende Befehle verwenden. Abweichungen vorab klären.

```bash
docker exec edge-nginx nginx -t
docker inspect edge-nginx -f '{{range .Mounts}}{{println .Source .Destination}}{{end}}'
docker exec edge-nginx grep -E 'proxy_pass|resolver' /etc/nginx/vhosts-enabled/{code,test.incoming}.jokley.at.conf
docker network inspect ops-net dev-net -f '{{.Name}} {{range .Containers}}{{.Name}}={{.IPv4Address}} {{end}}'
docker exec wg-easy ip -4 route
docker exec wg-easy iptables -t nat -S POSTROUTING | grep MASQUERADE
docker exec code-server ip -4 route
```

## B. Nur nach Freigabe, Bash auf dem Host

Kein Checkout im aktiven Deployment. Erst nach Abgleich der Repo- und
Mountpfade aus A. Bei Abweichungen oder Fehlern anhalten. Authelia-Login,
Frontend und erfolgreichen GET /api/… in beiden Umgebungen separat kontrollieren.

```bash
repo=/home/Projects/wireguard
stage=$(mktemp -d)
git -C "$repo" fetch origin feature/incoming-test-paseo &&
git -C "$repo" archive FETCH_HEAD infra/edge infra/paseo | tar -xC "$stage"
cd "$stage/infra/edge"
./check-test.sh
```

Nur bei erfolgreicher Baseline und unabhängiger WebSSH-Sitzung. Kein
automatischer Edge-Reload im Testfenster. Code wird beim Verlassen des
Subshells wieder gestartet. Wenn ein Fehler auftritt, erst auswerten.

```bash
(
  set -e
  trap 'docker start code-server' EXIT
  docker stop code-server
  ./check-test.sh
  sleep 30
  ./check-test.sh
  read -rp 'TEST und PROD im Browser geprüft? Enter startet Code wieder. '
)
```

Nur wenn statisches DNS als Ursache bestätigt ist, das betroffene VHost-File
ersetzen. Bei anderem Fehler hier stoppen. TEST-VHost nur bei eigenem
DNS-Problem analog übernehmen. Keine Änderungen an PROD-Dateien.

```bash
live=$(docker inspect edge-nginx -f '{{range .Mounts}}{{if eq .Destination "/etc/nginx/vhosts-available"}}{{.Source}}{{end}}{{end}}')
file=code.jokley.at.conf
test -n "$live" && test -f "$live/$file" && cp -p "$live/$file" "$stage/original"
diff -u "$stage/original" "nginx/vhosts-available/$file"
```

Diff manuell prüfen. Nur erwartete DNS-Änderung zulassen. Dann:

```bash
reload_edge() { docker exec edge-nginx nginx -t && docker exec edge-nginx nginx -s reload; }
rollback_edge() { docker start code-server && cp -p "$stage/original" "$live/$file" && reload_edge; }
test -s "$stage/original" && cmp "$stage/original" "$live/$file" &&
  cp "nginx/vhosts-available/$file" "$live/$file" && reload_edge
```

Bei Fehler sofort `rollback_edge`. Nach Erfolg den Stopptest wiederholen,
Code nach Start prüfen und ./check-test.sh wiederholen. Rollback im
freigegebenen Fenster mit laufendem Code über `rollback_edge` testen und
nach erfolgreicher Prüfung Korrektur erneut übernehmen. Verzeichnis und
Original bis Abnahme behalten. Bei nächstem regulären Boot erneut prüfen.

## C. Erst nach TEST-Abnahme und eigener Freigabe

Als root in derselben unabhängigen Sitzung. Vorhandene Installationen nicht
überschreiben. Privates Betriebsverzeichnis außerhalb des Code-Mounts.

```bash
mkdir -m 700 /etc/infra-paseo && cp -a "$stage/infra/paseo" /etc/infra-paseo/stack
cd /etc/infra-paseo/stack
cp -n .env.example .env
nano .env
./preflight.sh
```

Nur bei Bedarf und nach Freigabe `docker stop code-server`, TEST erneut
prüfen und Preflight wiederholen. Passwort aus Passwortmanager verdeckt setzen.

```bash
(umask 077; set -C; read -rsp 'Paseo-Passwort: ' pw; echo; test "${#pw}" -ge 20 && printf '%s\n' "$pw" > /etc/infra-paseo/password)
./preflight.sh && docker compose build && ./preflight.sh &&
docker compose up -d --no-build --wait --wait-timeout 90 && ./probe.sh
docker stats --no-stream
docker system df
```

Bei Fehler `docker compose stop && docker start code-server`. Nach Erfolg
[Login und Zugriff](README.md) testen. Erst Codex, ein kleines freigegebenes
Repo in /workspace klonen, eigenen Branch anlegen, README-Änderung lokal
prüfen (git diff --check), kein automatischer Push. CPU/RAM nochmals messen.
