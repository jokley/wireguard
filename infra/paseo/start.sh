#!/bin/bash
set -euo pipefail
export PASEO_PASSWORD="$(cat /run/secrets/password)"
[[ ${#PASEO_PASSWORD} -ge 20 ]] || exit 1
export LC_ALL=C
valid_ip() {
  [[ $1 =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]] || exit 1
  ip -4 route get "$1" >/dev/null
}
# An absent TEST stack leaves the allowlist empty. No background watcher.
refresh_test() {
  nft flush set inet paseo test_targets
  local ip
  ip=$(getent ahostsv4 incoming-test-nginx | awk 'NR==1 {print $1}') || return 0
  [[ -n $ip ]] || return 0
  valid_ip "$ip"
  [[ $ip =~ ^(10\.|172\.(1[6-9]|2[0-9]|3[01])\.|192\.168\.) ]] || exit 1
  [[ $ip != 172.30.90.* ]] || exit 1
  nft add element inet paseo test_targets "{ $ip }"
}
if [[ ${1:-} == --refresh-test ]]; then
  refresh_test
  exit 0
fi
valid_ip "$OPS_IP"
[[ $OPS_IP == 172.30.90.* && $OPS_IP != 172.30.90.2 ]]
ip -4 route replace 100.64.0.0/24 via 172.30.90.2 src "$OPS_IP"
for peer in $CLIENTS $PIS; do
  valid_ip "$peer"
  [[ $peer == 100.64.0.* ]]
done
# Optional private clients; public HTTPS enters only via the verified Edge ops-net IP.
client_input_rule=""
if [[ -n ${CLIENTS//[[:space:]]/} ]]; then
  client_input_rule="ip saddr { ${CLIENTS// /,} } ip daddr $OPS_IP tcp dport 6767 accept"
fi
# Namespace-local only. Fail closed if netfilter is unavailable.
nft -f - <<RULES
add table inet paseo
flush table inet paseo
table inet paseo {
 set test_targets { type ipv4_addr; }
 chain input {
  type filter hook input priority filter; policy drop;
  iifname "lo" accept
  ct state established,related accept
  ip saddr 172.30.90.4 ip daddr $OPS_IP tcp dport 6767 accept
  $client_input_rule
 }
 chain output {
  type filter hook output priority filter; policy drop;
  oifname "lo" accept
  ct state established,related accept
  ip daddr { ${PIS// /,} } tcp dport 22 accept
  ip daddr @test_targets tcp dport 8080 accept
  ip daddr { 10.0.0.0/8, 100.64.0.0/10, 169.254.0.0/16, 172.16.0.0/12, 192.168.0.0/16 } drop
  meta nfproto ipv4 tcp dport { 80, 443 } accept
 }
}
RULES
refresh_test
exec gosu paseo /usr/local/bin/paseo-docker-entrypoint
