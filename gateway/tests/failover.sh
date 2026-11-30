#!/bin/sh
# Stops one backend and checks that consumers keep getting successful answers through Kong, then
# starts it again and checks it rejoins the rotation (`make test-failover BACKEND=rust`).
# Uses about 40 requests in total: under the 60/minute rate limit on its own.
set -eu

BASE_URL="${BASE_URL:-http://localhost:8000}"
API_KEY="${API_KEY:-demo-api-key}"
BACKEND="${BACKEND:-rust}"
COMPOSE="${COMPOSE:-docker compose}"

call() {
  # prints "<status> <x-backend>"
  curl -s -o /dev/null -D - -H "X-API-Key: $API_KEY" "$BASE_URL/api/v1/todos?pageSize=1" | tr -d '\r' \
    | awk -F': ' 'NR == 1 { status = $0; sub(/^HTTP\/[0-9.]+ /, "", status); sub(/ .*/, "", status) }
                  tolower($1) == "x-backend" { backend = $2 }
                  END { print status, (backend == "" ? "none" : backend) }'
}

echo "Stopping $BACKEND..."
$COMPOSE stop "$BACKEND" >/dev/null 2>&1
trap '$COMPOSE start "$BACKEND" >/dev/null 2>&1 || true' EXIT

failed=0
i=0
while [ "$i" -lt 20 ]; do
  set -- $(call)
  if [ "$1" != "200" ] || [ "$2" = "$BACKEND" ]; then
    echo "  request $((i + 1)): status $1 from $2"
    failed=1
  fi
  i=$((i + 1))
done
[ "$failed" -eq 0 ] && echo "  20/20 requests succeeded without $BACKEND."

echo "Starting $BACKEND again and waiting for it to rejoin..."
$COMPOSE up -d --wait "$BACKEND" >/dev/null 2>&1
trap - EXIT
rejoined=0
i=0
while [ "$i" -lt 20 ] && [ "$rejoined" -eq 0 ]; do
  sleep 1
  set -- $(call)
  [ "$2" = "$BACKEND" ] && rejoined=1
  i=$((i + 1))
done
if [ "$rejoined" -eq 1 ]; then echo "  $BACKEND is answering again."; else echo "  $BACKEND did not rejoin."; failed=1; fi

if [ "$failed" -ne 0 ]; then
  echo "FAIL"
  exit 1
fi
echo "OK: no consumer-visible errors while $BACKEND was down, and it rejoined."
