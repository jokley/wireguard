#!/bin/sh
# Read-only on target, no build/pull/start.
set -eu
[ "$(uname -m)" = aarch64 ] || { echo "Expected ARM64 target"; exit 1; }
root=$(docker info --format '{{.DockerRootDir}}')
df -h "$root" .
docker system df
free -h
docker stats --no-stream --format '{{.Name}} {{.MemUsage}} {{.CPUPerc}}'
docker network inspect ops-net dev-net -f '{{.Name}} {{range .IPAM.Config}}{{.Subnet}}{{end}} {{range .Containers}}{{.Name}}={{.IPv4Address}} {{end}}'
docker exec wg-easy ip -4 route
docker exec wg-easy sysctl net.ipv4.ip_forward
docker exec wg-easy iptables -S FORWARD | grep -E 'wg0|^-P' | sed 's@ -m comment .*@@'
docker exec wg-easy iptables -t nat -S POSTROUTING | grep MASQUERADE
if [ "$(docker inspect -f '{{.State.Running}}' code-server)" = true ]; then
  docker exec code-server ip -4 route
fi
[ "$(df -Pk "$root" | awk 'END {print $4}')" -ge 8388608 ] || { echo 'Less than 8 GiB free'; exit 1; }
[ "$(awk '/^MemAvailable:/ {print $2}' /proc/meminfo)" -ge 1572864 ] || { echo 'Less than 1.5 GiB available'; exit 1; }
docker compose config -q
