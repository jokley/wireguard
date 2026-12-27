# Portable Sicherung und Umzug

Im Projekt infra-paseo liegen alle Repos und Worktrees im Volume
infra-paseo_workspace (/workspace). infra-paseo_home (/home/paseo) enthält
.paseo, .codex, .claude, .config/opencode, .local/share/opencode,
.local/state, .config/gh, .ssh und Git-Konfiguration. Das gesamte Home
ist vertraulich. Das Passwort unter /etc/infra-paseo/password separat
im Passwortmanager verwahren. .env privat sichern. Keine Archive in Git.

Nur nach Freigabe mit gestopptem Paseo und als root auf verschlüsseltem
externem Speicher (Pfad anpassen). Vorher freien Platz prüfen.

```bash
set -eu
umask 077
dst=/mnt/encrypted/paseo
test -d "$dst"
docker compose stop paseo
for name in home workspace; do
  src=$(docker volume inspect -f '{{.Mountpoint}}' "infra-paseo_$name")
  test ! -e "$dst/$name.tar.gz"
  tar -C "$src" -czf "$dst/$name.tar.gz" .
  tar -tzf "$dst/$name.tar.gz" >/dev/null
done
```

Auf neuem Docker-Host erst Netzwerke, Passwort und .env prüfen. Dann
docker compose build und docker compose create. Bei gestopptem Ziel in
frische Volumes mit obiger src-Zuweisung je Archiv
`tar -C "$src" -xzf "$dst/$name.tar.gz"` ausführen. UID/GID 1000 prüfen.
Erst danach starten. Keine gleichzeitigen Schreibzugriffe beider Instanzen.

## Linux ohne Docker

1. Unprivilegierten Benutzer paseo, /home/paseo und /workspace anlegen.
   Archive als Zielbenutzer in die entsprechenden leeren Verzeichnisse
   entpacken. Absolute Pfade für Worktrees beibehalten. SSH-Rechte prüfen.
2. Node.js passend zur Paseo-Version, Git, gh, SSH und Python bereitstellen.
   Unter paseo mit benutzereigenem npm-Präfix installieren:
   `npm install -g @getpaseo/cli@0.22.4 @openai/codex@0.180.0 @anthropic-ai/claude-code@2.1.358 opencode-ai@1.19.6`.
3. Vor dem Start Passwort über `paseo daemon set-password` setzen.
   Systemd mit User=paseo, PASEO_HOME=/home/paseo/.paseo,
   PASEO_RELAY_ENABLED=false, PASEO_LISTEN=127.0.0.1:6767,
   MemoryMax=1G, CPUQuota=100% und absolutem Pfad zu `paseo daemon run`.
   [Offizielle Unit](https://paseo.sh/docs/server/running-the-daemon).
   Docker-Routen und Filter gelten hier nicht. Erst nach geprüfter privater
   WireGuard-Anbindung und Firewall für PC/Handy freigeben.
4. Repos, Worktrees, Provider und SSH-Hostschlüssel prüfen. Bei Bedarf neu
   anmelden. Alte Installation bis zur erfolgreichen Abnahme aufbewahren.
