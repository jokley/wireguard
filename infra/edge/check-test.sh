#!/bin/sh
# Read-only. Run on the Docker host with the deployed container names.
set -eu
docker exec edge-nginx nginx -t
for c in incoming-test-frontend incoming-test-backend incoming-test-postgres incoming-test-backup incoming-test-nginx; do
  docker inspect -f '{{.Name}} {{.State.Status}} {{.HostConfig.RestartPolicy.Name}} {{range $n,$v := .NetworkSettings.Networks}}{{$n}} {{end}}' "$c"
  test "$(docker inspect -f '{{.State.Running}} {{.HostConfig.RestartPolicy.Name}}' "$c")" = 'true unless-stopped'
  if [ "$c" != incoming-test-nginx ]; then
    test "$(docker inspect -f '{{.State.Health.Status}}' "$c")" = healthy
  fi
done
docker exec incoming-test-postgres sh -ec 'psql -XAt -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "SELECT 1"' | grep -qx 1
docker exec incoming-test-nginx wget -T 5 -qO /dev/null http://127.0.0.1:8080/
docker exec incoming-test-nginx wget -T 5 -qO /dev/null http://backend:5000/health
for domain in test.incoming.jokley.at incoming.jokley.at; do
  status=$(curl --max-time 10 -sS -o /dev/null -w '%{http_code}' "https://$domain/")
  echo "$domain $status"
  case "$status" in 200|302|303|307|308) ;; *) exit 1;; esac
done
echo 'Login redirects are not application checks. Also test authenticated UI and API.'
