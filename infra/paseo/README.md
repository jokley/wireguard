# Paseo Pilot auf ARM64

Nur nach Freigabe und erfolgreicher [TEST-Abnahme](../edge/TEST.md).
Keine automatische Umschaltung. Alle Compose-Befehle aus infra/paseo.
Ein Agent, keine parallelen Builds, kein Docker-Socket, keine Host-Checkouts.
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
Kein Host-Port, kein Relay, keine Web-UI. Native Apps mit OPS_IP:6767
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

## Nur ein aktiver Auftrag

Nur einen Chat aktiv halten, zuerst ausschließlich Codex anmelden. Keine
parallelen Tasks, Subagenten oder Automationen. Der PATH-Wrapper serialisiert
CLI-Starts über flock (Exit 75 bei Belegung). Versionsabfragen bleiben möglich.
Ein noch offener Provider-Server kann die Sperre halten. Vor Anbieterwechsel
Sitzung beenden und bei Bedarf nur Paseo neu starten. Mehrere Aufgaben in
demselben Serverprozess oder direkte Binärpfade sind damit nicht blockiert.
Keine Garantie für ein globales Sitzungslimit. Kein externer Agentendienst nötig.
Bei Exit 137 zuerst OOMKilled und Kernel-Logs prüfen, keine automatische
Limiterhöhung. Messwerte im Leerlauf und während eines einzelnen Auftrags
mit docker stats --no-stream und docker system df protokollieren.

Windows Desktop und iOS/Android über manuelle direkte Verbindung zur
OPS_IP:6767 mit Passwort. Kein Pairing über Relay. SSH für Pis, nicht als
Mobiltransport. Home Assistant zunächst per Git oder freigegebenem SSH-Ziel.
[Offizielle Clients](https://paseo.sh/docs/installation) und Provider
[Codex](https://paseo.sh/docs/providers/codex),
[Claude](https://paseo.sh/docs/providers/claude-code),
[OpenCode](https://paseo.sh/docs/providers/opencode).
Weitere CLIs ins Dockerfile aufnehmen und ggf. in den Wrapper eintragen.

Siehe [WebSSH](WEBSSH.md) und [Migration](MIGRATION.md).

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
