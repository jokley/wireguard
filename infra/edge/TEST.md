# Incoming TEST vor Paseo prüfen

Abgleich mit incoming/main, docker-compose.yml + docker-compose.test.yml.
Backend wartet auf gesunde DB und Backup, Frontend hat eigenen Prozess (5173),
Test-Nginx leitet /api/ an backend:5000 und / an frontend:5173.
Kein Code-Portforwarding in diesem Pfad. ETL bleibt optional. Code konsumiert
das externe Backup-Volume nur lesend. Der TEST-Stack besitzt incoming-test-net,
infra/dev besitzt dev-net, Edge besitzt edge-net. Code konsumiert beide extern.
Keine Änderung an Projektnamen, Datenpfaden, Volumes oder PROD.

Der statische Code-Upstream kann nginx -t und einen Kaltstart ohne Code
blockieren. Fehlgeschlagene Reloads lassen die alte Konfiguration aktiv.
Die zwei variablen Ziele verwenden Docker-DNS im Edge-Namespace, ohne URI-Suffix.
So bleiben Pfade, Query, Auth, Header und WebSockets erhalten. Andere statische
Ziele wie Authelia und Incoming PROD müssen weiterhin auflösbar sein.

## Ablauf erst nach Freigabe

1. Auf dem Host mit docker compose ls und docker ps Namen abgleichen.
   Vor Änderungen ./check-test.sh ausführen. Docker-Autostart mit
   systemctl is-enabled docker prüfen. Bei abweichenden Namen Skript anpassen.
   Prüfen, ob wirklich test.incoming.jokley.at statt eines IDE-Ports verwendet
   wird. Im Browser nach Login eine Liste laden und erfolgreichen GET /api/…
   mit echten Daten prüfen. PROD separat lesend vergleichen.
2. Ursprüngliches Verhalten im freigegebenen Zeitfenster reproduzieren.
   docker stop code-server allein, niemals compose down. Sofort und nach 30 s
   ./check-test.sh und Browserprüfung wiederholen. Bei nginx -t Fehler
   auf den genannten Host achten. Bei unmittelbarem Ausfall trotz laufendem
   Edge die einzelnen Checks separat ausführen und tatsächliche URL, DNS,
   Containerstatus und Mounts prüfen. Code mit docker start code-server
   zurückholen. Keine weiteren Schritte bei ungeklärtem Fehler.
3. Nur die beiden vhosts-available-Dateien sichern und aktualisieren.
   Der gemeinsame Edge lädt alle sechs Stunden selbst neu. Kontrolliert mit
   docker exec edge-nginx nginx -t prüfen, erst bei Erfolg nach Freigabe
   docker exec edge-nginx nginx -s reload. Kein Edge-Neustart.
4. Schritte 1 und 2 wiederholen. Ohne Code muss auch nginx -t funktionieren.
   Nach Code-Start DNS-Cache abwarten, Code-WebSocket, TEST-UI, API, DB
   und PROD erneut prüfen. Erst nach Erfolg Paseo zulassen.
5. Beim nächsten geplanten Boot alle Prüfungen wiederholen. unless-stopped
   setzt voraus, dass TEST nicht zuvor manuell gestoppt wurde. Compose
   depends_on garantiert beim Docker-Neustart keine Startreihenfolge.
6. Rückbau mit laufendem Code und TEST beide gesicherten Dateien wiederherstellen,
   nginx -t und kontrollierter Reload. Keine Daten oder Netzwerke entfernen.
