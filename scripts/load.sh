#!/usr/bin/env bash
set -euo pipefail
base="${BASE_URL:-http://$(kubectl get nodes -o jsonpath='{.items[0].status.addresses[?(@.type=="InternalIP")].address}'):30080}"
mode="${1:-normal}"
count="${2:-300}"
for ((i=1; i<=count; i++)); do
  if [[ "$mode" == error ]]; then path=/error; else path=/work; fi
  # curl treats demo HTTP 500 responses as completed requests; network failures still fail.
  curl --max-time 5 -sS -o /dev/null "$base$path"
  sleep 0.2
done
echo "Generated $count requests in $mode mode."
