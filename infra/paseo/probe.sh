#!/bin/sh
set -eu
docker compose exec -T -u paseo paseo bash -es -- "$@" <<'PROBE'
grep -Eq '^CapEff:[[:space:]]+0+$' /proc/self/status
for pi in $PIS; do
  ip -4 route get "$pi" | grep -F 'via 172.30.90.2 '
  timeout 5 bash -c 'exec 3<>/dev/tcp/$1/22; read -r banner <&3; [[ $banner == SSH-* ]]' check "$pi"
done
if [[ ${1:-} == --test ]]; then
python3 - <<'PY'
import urllib.request
with urllib.request.urlopen('http://incoming-test-nginx:8080/',timeout=5) as r:
    assert r.status==200 and b'<html' in r.read(4096).lower()
PY
fi
codex --version
claude --version
opencode --version
PROBE
