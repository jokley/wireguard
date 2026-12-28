# Code-Server als LOCAL/DEV und SSH-Arbeitsplatz

Code-Server ist der LOCAL/DEV-Arbeitsplatz für Next.js, React, Vite, Node.js
und Flask/Python. Das Image enthält nur die generische Toolchain; Frameworks
und Projektabhängigkeiten bleiben in den Workspace-Repositories.

## Development-Toolchain

| Werkzeug | Auswahl | Grundlage |
| --- | --- | --- |
| Node.js | 24.22.2 LTS | Incoming verlangt `>=22.6`; Node 24 ist eine unterstützte LTS-Linie. |
| npm | 11.19.1, mit Node gebündelt | Kein separater, ungepinnter npm-Upgrade. |
| pnpm | 10.30.3 | Incoming `packageManager` und Frontend-Dockerfile. |
| Python | 3.12.16 mit pip und venv | README empfiehlt 3.12+; bestehender Backend-Container verwendet 3.11. |

Analyse: Die lokalen `/home/Projects`-Checkouts waren hier nicht vorhanden.
Stattdessen wurden `jokley/incoming` auf `main` und `dev` geprüft:
[`frontend/package.json`](https://github.com/jokley/incoming/blob/dev/frontend/package.json),
`frontend/pnpm-lock.yaml`, Frontend-/Backend-Dockerfiles und
`backend/requirements.txt`. Beide Branches haben dieselben relevanten Deklarationen:
React 18.3.1, Vite 6.3.5, Node `>=22.6`, pnpm 10.30.3 und Lockfile-Format 9.0;
Frontend-Build auf Node 22, Backend auf Python 3.11, Flask 3.0.0,
NumPy 1.26.4 und pandas 2.2.2. Python 3.12 passt zur dokumentierten Empfehlung
und zu diesen Paketen; Python 3.13 ist wegen NumPy 1.26.4 nicht die gemeinsame
Basis. An Root/Frontend wurden keine `.nvmrc`/`.node-version` und an Root/Backend
keine `.python-version` bzw. Backend-`pyproject.toml` gefunden.
Eine konkrete zusätzliche Next.js-Codebasis konnte nicht verifiziert werden;
die Next.js-Eignung ist eine generische Node-LTS-Entscheidung, kein Projekttest.

Installation: Multi-Stage-COPY aus `node:24.22.2-trixie-slim` und
`python:3.12.16-slim-trixie` in das unveränderte Code-Server-4.139.1-Image.
Alle verwenden Debian 13; ein Build-Check lehnt eine abweichende Zielbasis ab.
Benötigte Python-Shared-Library-Pakete werden im Python-Stage per `ldd`/dpkg
ermittelt und über APT installiert, statt fremde Systembibliotheken zu kopieren.
Python enthält eigene Header, pip, ensurepip und `python3 -m venv` (entspricht
der benötigten venv-Funktion; kein zusätzliches Debian-`python3-venv` mit einem
zweiten Interpreter). `build-essential` liefert GCC, G++, Make und libc-Header,
`pkg-config` die native Library-Erkennung. Keine projektspezifischen DB-SDKs.

Nur pnpm wird global per npm mit fester Version installiert. Keine globalen
Next-/Vite-/React-/Flask-CLIs, keine Projektinstallation, kein Docker oder Socket.
APT-Listen und Installationscaches werden entfernt. Versions-Tags sind fest,
aber nicht per Digest unveränderlich; APT-Security-Pakete folgen Debian trixie.
Das ist keine Zusage bitidentischer Builds. Toolchain-Pins bei Updates bewusst
prüfen; bestehende Code-Server-Version, Auth, Route, Mounts und Rechte bleiben.

Projektabhängigkeiten erst im jeweiligen Workspace installieren, für Python
in einer projektlokalen `.venv` über `python3 -m venv .venv` und deren pip.
Frameworks über Projekt-Skripte aufrufen. Keine globalen pip-Installationen.
Der Image-Build prüft Versionen, wichtige Python-Module und venv/pip; diese
Smoke-Checks wurden in dieser Änderung nicht ausgeführt, da nur statisch
validiert und kein Image gebaut oder Container verändert wurde.

Die [Entwicklungs-/Test-Konventionen](../shared/development.md) unterscheiden
Server-/Docker-Projekte (lokale Prozesse im Code-Server, separater vollständiger
TEST-Stack) von Device-Projekten (SSH auf DEV-/QA-Geräte). Die oben beschriebene generische Toolchain wird bereitgestellt; keine SSH-Keys
oder Deployment-Werkzeuge werden installiert.

Code-Server konsumiert `edge-net`, `ops-net` und zusätzlich das von
[`infra/dev`](../dev/README.md) verwaltete externe `dev-net`. Keine statische
Dev-IP. `gw_priority: -1` verhindert, dass dev-net das Standardgateway übernimmt
(Compose >= 2.33.1 erforderlich). Owner-Netz vor einer späteren Code-Aktivierung
bereitstellen. Wrapper, Route `100.64.0.0/24 via 172.30.90.2`, User-Drop,
Authentifizierung, Mounts und Capabilities bleiben unverändert. Keine Host-Ports,
kein Docker-Socket, kein Docker-in-Docker und keine Host-Docker-Rechte.

Gitignored `runtime/ssh/` ist für spätere read-only Host-Keys/-Config reserviert;
`state/ssh/` für separat schreibbare known_hosts. Details und Rechte in der
[SSH-Strategie](../shared/development.md#zukünftige-ssh-einbindung). Es werden
noch keine SSH-Dateien erzeugt oder gemountet. Bestehende folgende Protokolle
sind historische Migrationsdokumentation.

> Aktueller Stand: Dieser Stack unter `infra/` ist produktiv. Die finale
> Struktur, Container-Namen, Domains und Netzwerke stehen in [der Übersicht](../README.md).
> Die nachfolgenden Migrations-/Testangaben dokumentieren frühere Schritte und
> sind keine aktuelle Deployment-Anweisung. Dieser Cleanup verändert keine Runtime.

# Code-Server-Stack: vorbereiteter Migrationskandidat

Dieser eigenständige Stack stellt später eine zentrale browserbasierte
Entwicklungs- und Admin-Oberfläche für Projekte unter `/home/Projects` bereit.
Er ist noch nicht deployt und verändert weder den produktiven Root-Stack noch
Docker-Netze, Host-Routen oder Projektdateien.

## Image und Build

Der Stack baut ein minimales abgeleitetes Image aus
`codercom/code-server:4.139.1`, dem laut offiziellem Changelog am 26.09.2026
veröffentlichten stabilen Release. Der feste aktuelle Release-Tag verhindert,
dass ein später verändertes `latest` unkontrolliert neue Software in den Stack
einführt. Das offizielle Image unterstützt sowohl `amd64` als auch `arm64`.

Vor einem produktiven Deployment muss der konkrete, zur Zielarchitektur
gehörende Image-Digest auf dem Zielserver ermittelt werden. Dieser Digest kann
und sollte nach erfolgreichem Test optional zusätzlich im `FROM` gepinnt werden,
damit auch der feste Tag nicht nachträglich auf andere Image-Inhalte zeigen kann.
Auf dem ARM64-Zielserver wurde für Version `4.139.1` folgender Basis-Digest
verifiziert:

```text
codercom/code-server@sha256:0c067c3cf09ed1830ce282387826be8feefef8a5828f462791c2df3f1007ee17
```

Der Dockerfile bleibt vorerst tag-basiert, damit die dokumentierte
Multi-Architektur-Nutzung nicht versehentlich auf ein architekturspezifisches
Manifest eingeschränkt wird.

Der ARM64-Build hat `/usr/sbin/ip`, `/usr/bin/ssh` und den ausführbaren
`/usr/bin/entrypoint.sh` bestätigt. Das kleine `Dockerfile` installiert
`openssh-client` und `iproute2` trotzdem explizit, damit diese Anforderungen
nicht von impliziten Upstream-Paketdetails abhängen. Zusätzlich wird nur `gosu`
als kleiner, zweckgebundener Privilege-Drop-Helfer installiert. Docker- oder
WireGuard-Werkzeuge werden nicht ergänzt.

## Workspace und Sicherheitswirkung

`${WORKSPACE_DIR:-/home/Projects}` wird schreibbar nach `/workspace` gebunden.
Damit kann code-server mehrere Repositories wie `incoming`, den aktuellen
Infra-Checkout und spätere Apps bearbeiten. Dieser Komfort bedeutet zugleich,
dass jeder Prozess oder kompromittierte Benutzer in code-server **alle** dort
gemounteten Projekte verändern kann — einschließlich versionierter
Infra-Konfigurationen.

Secrets dürfen daher nicht automatisch in den Workspace kopiert werden. Nicht
gemountet werden insbesondere `/root`, `/etc`, `/var/run/docker.sock`, anderer
Docker-Socket-Zugriff, WireGuard-State, Let's-Encrypt-State oder private
SSH-Schlüssel. `/var/run/docker.sock` würde code-server praktisch host-root-nahe
Kontrolle ermöglichen und bleibt deshalb ausdrücklich ausgeschlossen. Host- und
Container-Management muss später separat und bewusst entworfen werden.

Falls SSH-Keys benötigt werden, dürfen sie erst in einem späteren Schritt als
separate, explizite und möglichst read-only Bind-Mounts ergänzt werden. Dieses
Skeleton erzeugt oder kopiert keine Keys.

## Netzwerke und HTTP

Der Stack konsumiert ausschließlich zwei bereits vorhandene externe Netze:

- `edge-net` verbindet den internen HTTP-Port `8080` später mit Edge/Nginx.
- `ops-net` verbindet das Terminal mit dem WireGuard-Transit.

Beide Netzwerke sind mit `external: true` deklariert und werden von diesem Stack
nicht erzeugt oder verändert. Es gibt kein `ports`-Mapping; `expose: 8080`
dokumentiert nur den containerinternen HTTP-Endpunkt. Der geplante Zugriffsweg
lautet:

```text
Internet -> Edge/Nginx -> Authelia -> edge-net -> code-server:8080
```

## SSH und deklarative Route zu den Pis

Vor dem Start von code-server führt `route-entrypoint.sh` idempotent aus:

```text
ip -4 route replace 100.64.0.0/24 via 172.30.90.2
```

Danach gibt das Script seine root-Privilegien mit `gosu coder:coder` ab, setzt
`HOME=/home/coder`, `USER=coder` und `LOGNAME=coder` und ersetzt sich per `exec`
durch `dumb-init /usr/bin/code-server "$@"`. `dumb-init` bleibt damit für
Signalweitergabe und das Aufräumen von Kindprozessen erhalten. Es bleibt keine
root-Shell zurück; code-server und sein Terminal laufen als die auf ARM64
bestätigte UID/GID `1000:1000` und legen ihren Zustand nicht unter `/root` an.
Die Route wird ausschließlich im Netzwerk-Namespace des Containers gesetzt und
verschwindet mit dem Container. Am Host wird keine Route verändert.

Der originale `/usr/bin/entrypoint.sh` wird bewusst nicht mehr aufgerufen. Er
führt zuerst `eval "$(fixuid -q)"` aus. `fixuid` benötigt Root-/Setuid-Verhalten,
das nach unserem absichtlichen Privilege-Drop und mit `no-new-privileges` nicht
mehr verfügbar sein soll; der vorherige Startpfad erzeugte deshalb die Warnung
`fixuid: fixuid is not running as root`. Der anschließend relevante Teil des
Upstream-Entrypoints ist nachweislich nur
`exec dumb-init /usr/bin/code-server "$@"` und wird jetzt direkt ausgeführt.
Die optionalen Upstream-Mechanismen `DOCKER_USER` und `ENTRYPOINTD` werden in
diesem Stack nicht verwendet.

Der vollständige Pfad ist:

```text
code-server -> ops-net -> wg-easy 172.30.90.2 -> wg0 -> 100.64.0.x -> Pis
```

wg-easy übernimmt das Source-NAT von `172.30.90.0/24` nach `wg0`, sodass die Pis
keine Rückroute zum Docker-Netz benötigen. Der integrierte Terminalprozess kann
danach mit einem separat bereitgestellten SSH-Key Ziele wie `100.64.0.3` und
`100.64.0.4` erreichen.

Für `ip route replace` ist initial `NET_ADMIN` erforderlich. Die Capability gilt
nur im Container-Namespace, erlaubt dort aber weitreichende Änderungen an
Interfaces, Routen und Firewallzustand. `SETUID` und `SETGID` sind zusätzlich
notwendig, damit `gosu` vom root-Wrapper zuverlässig zu `coder:coder` wechseln
kann. Mit ausschließlich `NET_ADMIN` scheiterte dieser Wechsel auf dem echten
ARM64-Zielserver reproduzierbar mit `operation not permitted`.

`privileged: true` wird nicht verwendet. Compose verwirft zunächst alle
Capabilities und fügt ausschließlich `NET_ADMIN`, `SETUID` und `SETGID` hinzu;
`no-new-privileges` bleibt aktiviert. Der Wrapper setzt als root die Route und
startet anschließend `dumb-init` und code-server über `gosu` als `coder:coder`.
Der bewusst übersprungene Upstream-Entrypoint führt selbst keinen Benutzerwechsel
durch; ohne den expliziten `gosu`-Schritt würde code-server als root weiterlaufen.

Der Runtime-Test nach dem `gosu`-Wechsel bestätigte für den laufenden
code-server-Prozess:

```text
Uid:        1000 1000 1000 1000
Gid:        1000 1000 1000 1000
CapInh:     0000000000000000
CapPrm:     0000000000000000
CapEff:     0000000000000000
CapBnd:     00000000000010c0
NoNewPrivs: 1
```

Ein anschließendes `id` ergab `uid=1000(coder) gid=1000(coder)`. Ein als `coder`
ausgeführtes `ip route add 192.0.2.0/24 dev eth0` scheiterte korrekt mit
`RTNETLINK answers: Operation not permitted`. Damit sind `NET_ADMIN`, `SETUID`
und `SETGID` im laufenden code-server-Prozess nicht effektiv verfügbar.

Das Bounding Set `CapBnd=00000000000010c0` zeigt lediglich, welche Capabilities
ein Prozess grundsätzlich noch erhalten könnte. Ein Eintrag im Bounding Set
bedeutet nicht, dass der laufende Prozess diese Capability besitzt oder benutzen
kann. Für den geprüften code-server-Prozess sind die entscheidenden Werte
`CapPrm=0` und `CapEff=0`; es gibt dort weder erlaubte noch effektive
Capabilities. Die Minimierung des initialen root-/Capability-Fensters bleibt
dennoch ein möglicher späterer Hardening-Punkt.

## Authentifizierung

code-server startet mit der unterstützten Authentifizierungsart `password`. Das
Passwort kommt ausschließlich aus `CODE_SERVER_PASSWORD` in einer nicht
versionierten lokalen `.env`, die Compose über `env_file` lädt. Der
Route-Wrapper prüft die Variable, bildet sie erst im Containerprozess auf das
von code-server erwartete `PASSWORD` ab und entfernt anschließend den
anwendungsspezifischen Quellnamen. Dadurch steht in der versionierten
Compose-Datei keine passwordartige Wertzuweisung. Die Beispieldatei enthält für
den sensitiven Wert ausschließlich eine leere Zuweisung. `auth: none` wird nicht
aktiviert.

Später schützt zusätzlich Edge/Nginx mit Authelia den Zugriff. Erst nach einer
bewussten Sicherheitsfreigabe und bestätigter Netzwerkisolation kann entschieden
werden, ob die doppelte Authentifizierung bestehen bleibt oder code-server nur
dem Edge vertraut. Bis dahin bleibt die interne Passwortprüfung aktiv.

### Genau eine Passwortquelle

Die lokale, gitignored `.env` ist die einzige Passwortquelle. Der Wrapper mappt
`CODE_SERVER_PASSWORD` ausschließlich zur Laufzeit auf `PASSWORD`, entfernt den
Quellnamen sowie ein eventuell geerbtes `HASHED_PASSWORD` und `CODE_SERVER_CONFIG`.
Compose startet weiterhin mit `--auth password` und wählt explizit
`--config /etc/code-server/config.yaml`.

Die minimale versionierte `config.yaml` enthält nur Bind-Adresse, Auth-Modus und
`cert: false`, keinerlei Passwort oder Hash. Docker kopiert sie root-eigen mit
Modus 0644 in ein für coder nicht beschreibbares Verzeichnis. Fehlt sie, bricht
der Wrapper ab. Damit wird keine zweite Passwortquelle angelegt oder verwendet;
der persistente Benutzerdaten-Mount bleibt unverändert.

Im Quellcode von code-server 4.139.1 liest `entry.ts` zuerst die Config.
`cli.ts:readConfigFile` versucht bei fehlender Datei mit `wx` eine Default-Config
mit Zufallspasswort anzulegen, unabhängig von `PASSWORD`. Eine vorhandene Config
wird nicht überschrieben. Danach überschreibt `PASSWORD` das Klartextpasswort
aus der Config; ein `hashed-password` hat Vorrang. Die feste, bereits vorhandene
Config verhindert die automatische Secret-Datei; das entfernte `HASHED_PASSWORD`
verhindert eine konkurrierende Environment-Quelle. Eine alte Home-Config wird
nicht mehr gelesen. Eventuell bestehende Altdateien werden durch diese reine
Repo-Änderung nicht gelöscht; es findet keine Runtime-Bereinigung statt.

Quellen: [cli.ts (v4.139.1)](https://github.com/coder/code-server/blob/v4.139.1/src/node/cli.ts)
und [entry.ts (v4.139.1)](https://github.com/coder/code-server/blob/v4.139.1/src/node/entry.ts).
Ein gesetztes `PASSWORD` müsste laut `main.ts` als Environment-Quelle geloggt
werden. Die gemeldete Config-Logzeile ist daher durch die Dateierzeugung allein
nicht erklärt; das laufende Image wurde in diesem Schritt nicht untersucht.

## Config, Secrets und State

- **CONFIG:** `docker-compose.yml`, `Dockerfile`, `route-entrypoint.sh`, `config.yaml`, README
  sowie `.env.example` und `.gitignore` werden versioniert.
- **SECRETS:** code-server-Passwort und private SSH-Schlüssel gehören niemals ins
  Git. Es werden standardmäßig keine SSH-Schlüssel gemountet.
- **STATE:** Extensions, Benutzerdaten und Einstellungen liegen unter
  `/home/coder/.local/share/code-server` und werden später aus
  `${CODE_SERVER_STATE_DIR:-./state/code-server}` persistent eingebunden. Das
  Verzeichnis ist durch die übergeordnete `.gitignore` ausgeschlossen. Dieses
  Skeleton erzeugt oder verändert noch keinen Host-State.

### Lokales `.env`-Modell

Runtime-Konfiguration und code-server-Passwort liegen gemeinsam in
`infra/code/.env`. Diese Datei wird niemals versioniert; `.env.example`
enthält keine Secret-Werte und keine semantischen Fake-Secrets. Das vereinfachte
Modell ist eine bewusste Entscheidung für diesen einzelnen administrierten
Infrastrukturserver. Der Trade-off: Privilegierte Docker- beziehungsweise
root-Benutzer können Container-Environmentwerte weiterhin inspizieren. Die
lokale Datei benötigt daher restriktive Dateirechte und darf nicht in Logs,
Supportausgaben oder Backups ohne entsprechenden Schutz gelangen.

## Voraussetzungen für einen ersten Test

1. `edge-net` existiert und ist für den isolierten Test vorbereitet.
2. Das vom WireGuard-Stack erzeugte `ops-net` existiert als `172.30.90.0/24`.
3. wg-easy ist darin unter `172.30.90.2` erreichbar.
4. WireGuard-Routing und die ops-net-MASQUERADE-Regel sind aktiv.
5. Der dokumentierte ARM64-Digest des Tags `4.139.1` ist vor dem Build nochmals
   gegen die Registry geprüft.
6. Bei Änderungen am Startpfad bestätigt ein erneuter Laufzeittest Route,
   PID/Prozessbaum, UID/GID `1000:1000`, `HOME=/home/coder`, dass keine Config
   unter `/root` entsteht, den Listener auf `0.0.0.0:8080` und einen
   SSH-Client-Aufruf.
7. Bei Änderungen an Image, Entrypoint oder Capabilities wird erneut bestätigt,
   dass `CapPrm=0`, `CapEff=0`, `NoNewPrivs=1` gelten und `coder` keine Route
   verändern kann.
8. Ein starkes lokales `CODE_SERVER_PASSWORD` und ein beschreibbarer State-Pfad
   mit UID/GID `1000` sind vorbereitet.
9. Workspace-Umfang und Schreibberechtigungen sind ausdrücklich freigegeben.

Erst dann folgen in einem separaten Schritt Syntaxprüfung, Image-Build und ein
isolierter Funktionstest für HTTP, Persistenz, Route und SSH. Es findet jetzt
kein Deployment statt.

## Stand der isolierten Build-Verifikation

Der Build auf dem echten ARM64-Zielserver hat Architektur `arm64`, code-server
`4.139.1`, den Benutzer `coder` mit UID/GID `1000:1000`, `ip`, `ssh` sowie den
ausführbaren Upstream-Entrypoint bestätigt. Der Lauf als UID/GID `0:0` und mit
`HOME=/root` hat zugleich den jetzt behobenen Fehler im bisherigen Wrapper
aufgedeckt: Der Upstream-Entrypoint startet code-server für den aufrufenden
Benutzer und führt keinen eigenen Privilege-Drop aus.

Der überarbeitete `gosu`-Pfad ist mit den in Compose ergänzten Capabilities
`SETUID` und `SETGID` erfolgreich verifiziert. UID/GID, leere erlaubte und
effektive Capability-Sets, `NoNewPrivs=1` sowie das Verbot nachträglicher
Routenänderungen durch `coder` wurden auf dem Zielserver bestätigt. Der
End-to-End-Test bestätigte außerdem die Route `100.64.0.0/24 via 172.30.90.2`,
den Listener auf `0.0.0.0:8080` und den SSH-Verbindungsaufbau über
`ops-net -> wg-easy -> wg0` zu `100.64.0.3:22`. Das anschließende
`Permission denied` war wegen absichtlich ungültiger Credentials erwartet und
bestätigt für diesen Test die Netzwerk- und SSH-Erreichbarkeit, nicht eine
erfolgreiche Anmeldung.

Der jetzt vereinfachte direkte Start über `dumb-init` muss im nächsten isolierten
Test noch auf Warnungsfreiheit, Prozessbaum, Benutzer-/HOME-Werte und
Config-Ablage geprüft werden, bevor ein Deployment freigegeben wird.

## Rollback

Da dieser Schritt keine Runtime-Ressource erzeugt, besteht aktuell kein
Runtime-Rollback. Bei einem späteren Test wird ausschließlich der neue
Code-Stack entfernt; externe Netze, wg-easy, der produktive Root-Stack und die
Projekt-Repositories bleiben unangetastet. Vor einem Rückbau ist neu entstandener
State kontrolliert zu sichern oder bewusst zu verwerfen.

## Unabhängiger Betrieb

Im Verzeichnis infra/code für bestehende Container `docker compose start code-server`
bzw. `docker compose stop code-server`. Beim Erstellen benötigt die Basis kein
TEST-Volume. Für das lokale Incoming-Backend ist der gemeinsame Restore-Lock
weiterhin Pflicht. In diesem Fall vor einer Neuerstellung das bestehende Volume
prüfen und immer beide Dateien verwenden:

```sh
docker volume inspect incoming-test-postgres-backups >/dev/null &&
docker compose -f docker-compose.yml -f docker-compose.incoming.yml up -d code-server
```

Ohne diesen Read-only-Mount unter /backups kein lokales Incoming-Backend
starten. Der separate Incoming-TEST-Stack braucht diesen Code-Server nicht.
