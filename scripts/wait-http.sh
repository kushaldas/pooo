#!/usr/bin/env bash
# Run on the VM after starting a loopback web service.
set -eu
url=${1:?Supply the HTTP URL}
for attempt in {1..10}; do
  if curl -fsS --max-time 2 "$url"; then exit 0; fi
  sleep 1
done
echo "HTTP check failed after 10 attempts: $url" >&2
exit 1
