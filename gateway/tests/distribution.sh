#!/bin/sh
# Checks that Kong spreads requests across all four backends roughly evenly (`make test-distribution`).
# Uses 40 requests: under the 60/minute rate limit, but don't run it right after another heavy run.
set -eu

BASE_URL="${BASE_URL:-http://localhost:8000}"
API_KEY="${API_KEY:-demo-api-key}"
REQUESTS="${REQUESTS:-40}"
MIN_SHARE="${MIN_SHARE:-5}" # each backend must answer at least this many of the requests

results=""
i=0
while [ "$i" -lt "$REQUESTS" ]; do
  backend=$(curl -s -o /dev/null -D - -H "X-API-Key: $API_KEY" "$BASE_URL/api/v1/todos?pageSize=1" \
    | tr -d '\r' | awk -F': ' 'tolower($1) == "x-backend" { print $2 }')
  results="$results ${backend:-none}"
  i=$((i + 1))
done

echo "Requests per backend ($REQUESTS total):"
failed=0
for name in dotnet node go rust; do
  count=$(printf '%s\n' $results | grep -cx "$name" || true)
  printf '  %-7s %s\n' "$name" "$count"
  [ "$count" -ge "$MIN_SHARE" ] || failed=1
done
others=$(printf '%s\n' $results | grep -cvxE 'dotnet|node|go|rust' || true)
[ "$others" -eq 0 ] || { echo "  $others responses without a known X-Backend"; failed=1; }

if [ "$failed" -ne 0 ]; then
  echo "FAIL: requests are not spread across all four backends (each needs >= $MIN_SHARE)."
  exit 1
fi
echo "OK: every backend answered at least $MIN_SHARE requests."
