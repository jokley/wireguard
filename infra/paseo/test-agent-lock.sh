#!/bin/sh
# Exercise the wrapper with temporary lock paths and fake provider binaries.
set -eu
script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
work=$(mktemp -d)
holder_pid=
cleanup() {
  : > "$work/release" 2>/dev/null || true
  if [ -n "${holder_pid:-}" ]; then
    kill "$holder_pid" 2>/dev/null || true
    wait "$holder_pid" 2>/dev/null || true
  fi
  rm -rf "$work"
}
trap cleanup EXIT HUP INT TERM

fail() {
  printf 'FAIL: %s\n' "$*" >&2
  exit 1
}

wait_for() {
  path=$1
  i=0
  while [ ! -e "$path" ]; do
    i=$((i + 1))
    [ "$i" -lt 100 ] || fail "timeout waiting for $path"
    sleep 0.05
  done
}

mkdir -p "$work/bin" "$work/real" "$work/locks"
sed -e "s|/usr/local/bin|$work/real|g" \
  -e "s|/tmp/paseo-agent|$work/locks/paseo-agent|g" \
  "$script_dir/agent" > "$work/bin/agent"
chmod 755 "$work/bin/agent"
ln -s agent "$work/bin/codex"
ln -s agent "$work/bin/opencode"

cat > "$work/real/opencode" <<'EOF'
#!/bin/sh
case "${1:-}" in
  --version|-V|--help|-h)
    printf 'opencode %s\n' "${1:-}"
    exit 0
    ;;
  hold)
    : > "$2"
    while [ ! -e "$3" ]; do sleep 0.05; done
    exit 0
    ;;
  *)
    printf 'opencode %s\n' "$*"
    ;;
esac
EOF
cat > "$work/real/codex" <<'EOF'
#!/bin/sh
printf 'codex %s\n' "$*"
EOF
chmod 755 "$work/real/opencode" "$work/real/codex"

"$work/bin/opencode" hold "$work/opencode-started" "$work/release" &
holder_pid=$!
wait_for "$work/opencode-started"

if ! "$work/bin/codex" cross > "$work/codex.out" 2> "$work/codex.err"; then
  cat "$work/codex.err" >&2
  fail "codex was blocked by a running opencode"
fi
grep -qx 'codex cross' "$work/codex.out" ||
  fail "codex did not receive its expected arguments"

set +e
"$work/bin/opencode" blocked > "$work/blocked.out" 2> "$work/blocked.err"
status=$?
set -e
[ "$status" -eq 75 ] || fail "same provider exited with $status instead of 75"
[ ! -s "$work/blocked.out" ] ||
  fail "same provider ran while its lock was held"

"$work/bin/opencode" --version > "$work/version.out"
grep -qx 'opencode --version' "$work/version.out" ||
  fail "discovery probe did not bypass the lock"

: > "$work/release"
wait "$holder_pid"
holder_pid=

"$work/bin/opencode" after > "$work/after.out"
grep -qx 'opencode after' "$work/after.out" ||
  fail "same provider did not start after the lock was released"

printf 'PASS: per-provider agent locks\n'
