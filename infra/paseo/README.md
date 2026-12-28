# Paseo Pilot auf ARM64

Nur nach Freigabe und erfolgreicher [TEST-Abnahme](../edge/TEST.md).
Keine automatische Umschaltung. Alle Compose-Befehle aus infra/paseo.
Ein langlebiger Agentenserver je Anbieter, keine parallelen Builds,
kein Docker-Socket, keine Host-Checkouts.
Home und Workspace sind persistente projektgebundene Docker-Volumes.
Docker-Admins können alle darin enthaltenen Zugangsdaten lesen.

## Vorbereitung

1. .env aus .env.example lokal ausfüllen. OPS_IP muss auf ops-net frei
   und dauerhaft reservierbar sein. CLIENTS enthält PC und Smartphone,
   PIS nur freigegebene DEV-Pis, jeweils einzelne 100.64.0.x mit einem
   Leerzeichen als Trenner. Keine Netzbereiche. Für Wiederholbarkeit
   PASEO_TAG auf 0.22.4 belassen. ARM64-Manifest geprüft (161 MiB komprimiert ohne Zusatztools).
2. Vor Pull oder Build ./preflight.sh auf dem Zielhost ausführen.
   Die 8 GiB freie Platte und 1,5 GiB MemAvailable sind Pilot-Schwellen,
   keine Verbrauchsgarantie. Bei separatem containerd-Speicher dort ebenfalls
   prüfen. SSD nach Build und regelmäßig prüfen. Bei Engpass abbrechen.
   Build zählt nicht zum Laufzeitlimit. Möglichst extern auf ARM64 bauen.
   Prüfen, dass 172.30.90.2 wg-easy gehört, 100.64.0.0/24 über wg0
   läuft und ops-net Richtung wg0 maskiert wird. Bei abweichenden Namen
   erst Skripte abgleichen. Compose >= 2.33.1 für gw_priority.
3. Separates zufälliges Passwort (mindestens 20 Zeichen, eine Zeile)
   unter /etc/infra-paseo/password als root mit Modus 0600 bereitstellen.
   Nie in Git, CLI-Argumenten oder Diagnoseausgaben ablegen.
4. PC und Handy müssen OPS_IP/32 über ihren bestehenden WireGuard-Peer
   routen. Bestehende AllowedIPs bewahren. Keine Freigabe des gesamten
   ops-net. WG muss beim Forwarding zum ops-net die Peer-IP erhalten.
   Prüfen, ob eth0 im wg-easy-Container tatsächlich das Default-Netz ist.
   Bei SNAT zum ops-net bleibt der Zugang gesperrt. Keine Freigabe der
   gemeinsamen Gateway-IP als Ersatz für die Geräteprüfung.

## Start und Wechsel

Nach Abnahme und separater Stoppfreigabe bei Bedarf docker stop code-server.
Danach erneut ./preflight.sh und erst bei ausreichender Reserve:

    ./preflight.sh && docker compose build
    ./preflight.sh && docker compose up -d --no-build --wait --wait-timeout 90
    ./probe.sh
    docker stats --no-stream

Bei Fehler sofort wie unten zurückschalten. Keine Automatik nach Reboot.
Das Image startet als root nur für die Route und nftables im eigenen
Namespace. gosu startet das offizielle Entrypoint-Skript als paseo.
Kein Host-Port und kein Relay. Die integrierte Web-UI ist für den getrennt freizugebenden HTTPS-Edge-Weg aktiviert. Native Apps über private Verbindung mit OPS_IP:6767
und Passwort verbinden. Falsches Passwort, fremden Peer und Verbindung
ohne VPN negativ testen. Ohne Authelia-Redirect Zugriff auf TEST prüfen.
Bei späterem TEST-Start siehe unten.
Bei mangelnder Kernelunterstützung für nftables bleibt der Start gesperrt.

    docker compose exec -u paseo paseo codex login --device-auth
    docker compose exec -u paseo paseo gh auth login --web --git-protocol https
    docker compose exec -u paseo paseo gh auth setup-git
    docker compose exec -u paseo paseo bash

Nur projektbeschränkte GitHub-Rechte, Git über HTTPS. In /workspace eigene
Klone für Home Assistant, Python, Dockerfiles und IoT. Python via venv.
Je Pi eigenen Ed25519-Schlüssel unter ~/.ssh mit Modus 0600, IdentityFile
und IdentitiesOnly yes konfigurieren. Host-Fingerprints unabhängig prüfen.
Nur DEV-Benutzer freigeben, danach ssh mit BatchMode und StrictHostKeyChecking
testen. Das Prüfskript prüft Route und SSH-Banner, keine Anmeldung.
Claude Code und OpenCode sind installiert. Anmeldung erst bei Bedarf.

Bei laufendem TEST intern über http://incoming-test-nginx:8080/ erreichbar. Keine DB-,
Backup- oder direkten Backend-Freigaben. Geschützte API über bestehende
TEST-URL mit normaler Anmeldung testen. Keine Edge-Secrets kopieren.
Öffentliches HTTP(S) bleibt für GitHub, Pakete und Agenten offen, damit
auch reguläre öffentliche PROD-URLs. Keine PROD-Credentials bereitstellen.
Die Filter ersetzen keine VM-Isolation. Agenten teilen sich Benutzer und
Zugangsdaten. Nur vertrauenswürdige Projekte ausführen.

## Stopp, Rückkehr und Rückbau

    docker compose stop
    docker start code-server
    ../edge/check-test.sh

Für erneuten Start nach Freigabe und Kapazitätsprüfung wieder up wie oben.
Für vollständigen Container-Rückbau nur hier docker compose down ohne -v.
Volumes bleiben bestehen. Keine Prune-Befehle. Edge-Fix unabhängig behalten.

## Agentensperren und Ressourcen

Der PATH-Wrapper `/opt/pilot/agent` serialisiert CLI-Starts je Anbieter über
eine eigene `flock`-Datei `/tmp/paseo-agent-<name>.lock` (Exit 75 bei Belegung).
Ein langlebiger Server eines Anbieters blockiert damit keinen anderen Anbieter:
OpenCode kann als Koordinator einen Codex-Subagenten starten, ohne dass die
laufende OpenCode-Sitzung den Codex-App-Server am Start hindert. Innerhalb
eines Anbieters bleibt es bei einem Server- oder CLI-Prozess; Versions- und
Hilfsabfragen umgehen die Sperre weiterhin.

Es gibt weiterhin keine globale Sitzungsgarantie. Mehrere Aufgaben im selben
Serverprozess, mehrere Anbieter gleichzeitig oder direkte Binärpfade sind nicht
durch den Wrapper begrenzt. Die übrigen Ressourcengrenzen des Containers
bleiben unverändert: 1 CPU und 256 Prozesse; der Speicher ist auf 1536 MiB RAM
und 2048 MiB Memory+Swap begrenzt. Da sich alle Agenten diese Grenzen teilen,
nur bewusst benötigte Subagenten starten und keine
unnötigen parallelen Tasks oder Automationen ausführen. Kein externer
Agentendienst nötig. Bei Exit 137 zuerst OOMKilled und Kernel-Logs prüfen,
keine automatische Limiterhöhung. Messwerte im Leerlauf und während eines
Auftrags mit `docker stats --no-stream` und `docker system df` protokollieren.
Die Sperrlogik wird mit `sh infra/paseo/test-agent-lock.sh` getestet.

Windows Desktop und iOS/Android über manuelle direkte Verbindung zur
OPS_IP:6767 mit Passwort. Kein Pairing über Relay. SSH für Pis, nicht als
Mobiltransport. Home Assistant zunächst per Git oder freigegebenem SSH-Ziel.
[Offizielle Clients](https://paseo.sh/docs/installation) und Provider
[Codex](https://paseo.sh/docs/providers/codex),
[Claude](https://paseo.sh/docs/providers/claude-code),
[OpenCode](https://paseo.sh/docs/providers/opencode).
Weitere CLIs ins Dockerfile aufnehmen und ggf. in den Wrapper eintragen.

Siehe [WebSSH](WEBSSH.md) und [Migration](MIGRATION.md).

## Optionale öffentliche HTTPS-Weboberfläche (separater PR)

Die integrierte Paseo-Weboberfläche wird über `PASEO_WEB_UI_ENABLED=true`
aktiviert. Das normale Agenten-API und WebSocket benötigen weiterhin das
separate Paseo-Passwort. Öffentlich wird **nur** der vorhandene Edge-Nginx auf
443 betrieben; kein Host-Port 6767 und kein Paseo-Relay.

Der vorbereitete, **nicht aktivierte** VHost liegt unter
`../edge/nginx/vhosts-available/paseo.jokley.at.conf`. Er verwendet HTTPS,
Authelia und WebSocket-Forwarding zu `172.30.90.10:6767`.
Die Container-Firewall akzeptiert dafür ausschließlich die Edge-Quell-IP
`172.30.90.4` aus ops-net. Zusätzliche private WireGuard-Clients in
`CLIENTS` bleiben optional. `PIS` enthält nur ausdrücklich freigegebene
Pi-IP-Adressen und steuert ausgehendes SSH; keine Zugriffsfreigabe für PROD.

Vor dem Aktivieren auf dem Hetzner-Host **zwingend**:

1. In `ops-net` sicherstellen, dass Edge exakt `172.30.90.4` verwendet und
   die reservierte Paseo-IP `172.30.90.10` noch frei ist. Diese Werte ändern
   sich bei späterem Container-Recreate unter Umständen. Wenn abweichend:
   **nicht freigeben**, Konfiguration erst anpassen.
2. DNS `paseo.jokley.at` auf den vorhandenen Edge prüfen, Zertifikat dafür
   mit dem bestehenden Certbot-/ACME-Verfahren ausstellen. Kein Zertifikat und
   keine Zugangsdaten in Git speichern.
3. Authelia-Zugriffsregel für `paseo.jokley.at` ausdrücklich prüfen:
   **deny by default** bis zur autorisierten Freigabe. Ein unbekannter Host
   darf nicht versehentlich durch eine allgemeine Domain-Regel erlaubt werden.
4. Compose-Syntax und Paseo-`start.sh` (einschließlich nftables)
   prüfen; ARM64-Build und `./preflight.sh` erfolgreich absolvieren.
   Das bisher nötige eigene Passwort mit mindestens 20 Zeichen unter
   `/etc/infra-paseo/password` (0600) bereitstellen.
5. Erst nach gültigem Zertifikat und erfolgreicher Kontrolle einen relativen
   Symlink von `vhosts-enabled/paseo.jokley.at.conf` auf
   `../vhosts-available/paseo.jokley.at.conf` anlegen. Nginx mit
   `nginx -t` validieren, dann gezielt reloaden. Andere VHosts unangetastet.
6. Im Browser **mit und ohne** Authelia-Sitzung prüfen: Nicht angemeldet
   darf keine Agenten-API/WebSocket öffnen. Mit Anmeldung folgt das separate
   Paseo-Passwort. WebSocket, längere Sessions, Upload und HTTPS-Header
   gegenprüfen; insbesondere `wss://` statt `ws://`.
7. Native Smartphone-App **separat testen**. Der Authelia-Cookie-/Redirect-
   Ablauf kann eine native Paseo-Verbindung behindern; keine Umgehung durch
   Abschalten von Authelia oder Passwortschutz. Browser ist der primäre
   öffentliche Zugriffsweg.

Kein Autostart-/Deployment-Umbau. Bei Fehler: VHost-Symlink deaktivieren,
`nginx -t` und reload; Paseo wieder stoppen. Keine PROD-Änderungen.
Die Edge-Freigabe ersetzt keine vollständige Sicherheitsisolation: Agents
können die im Container vorhandenen Zugänge nutzen; nur vertrauenswürdige
Repositories und projektbeschränkte Zugangsdaten bereitstellen.

## Einzelbetrieb nach Einrichtung

Im eingerichteten Paseo-Verzeichnis (WebSSH-Installation unter
/etc/infra-paseo/stack) mit `docker compose start paseo` starten und mit
`docker compose stop paseo` stoppen. Der Wechsel zu Code ist optional.
[Code-Server](../code/README.md) und [Incoming TEST](https://github.com/jokley/incoming/pull/539)
werden in ihren eigenen Compose-Projekten bedient. Gemeinsame externe Netze
bestehen lassen. Keine dieser Aktionen erfordert einen Edge-Reload.

Paseo startet auch bei fehlendem TEST-DNS. Die interne Freigabe bleibt
dann leer. Vor einem geplanten TEST-Stopp bei laufendem Paseo die alte
Adresse entfernen, damit sie bei Wiedervergabe nicht freigegeben bleibt:

```sh
docker compose exec -T -u root paseo nft flush set inet paseo test_targets
```

Wenn TEST später startet oder die IP wechselt, bei Bedarf im Paseo-Verzeichnis:

```sh
docker compose exec -T -u root paseo /usr/local/bin/paseo-network --refresh-test
./probe.sh --test
```

Das aktualisiert nur die Freigabe im Container. Die normale Probe ohne
--test benötigt kein Incoming. Keine automatische Überwachung.
