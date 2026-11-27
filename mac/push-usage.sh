#!/bin/bash
# Usage Meter - sends the latest usage snapshot to the relay (macOS).
# Started in the background by statusline.sh; can also be run by hand to test the relay.

LC_ALL=C
export LC_ALL

dir="$(cd "$(dirname "$0")" && pwd)"
state="$dir/state"
log="$state/push.log"
stamp="$(date '+%Y-%m-%dT%H:%M:%S')"

mkdir -p "$state"
url="$(jq -r '.relayUrl // empty' "$dir/config.json" 2>/dev/null)"
token="$(jq -r '.writeToken // empty' "$dir/config.json" 2>/dev/null)"
sig="$(cat "$state/current.sig" 2>/dev/null)"

if [ -z "$url" ] || [ -z "$token" ] || [ ! -f "$state/usage.json" ]; then
  echo "$stamp FAILED config.json or state/usage.json is missing" > "$log"
  exit 1
fi
url="${url%/}"

# The source label tells the relay (and the watch) which computer / Claude account this is.
source_label="$(jq -r '.source // empty' "$dir/config.json" 2>/dev/null)"
if [ -z "$source_label" ]; then source_label="MAC"; fi
body="$state/push-body.json"
if ! jq -c --arg s "$source_label" '. + {source: $s}' "$state/usage.json" > "$body" 2>/dev/null; then
  echo "$stamp FAILED state/usage.json is not valid JSON" > "$log"
  exit 1
fi

# The header comes from stdin so the token never appears in the process list.
if printf 'Authorization: Bearer %s\n' "$token" | curl -fsS -m 10 -X PUT \
    -H @- -H 'Content-Type: application/json' \
    --data-binary "@$body" "$url/v1/usage" >/dev/null 2>"$state/push.err"; then
  printf '%s' "$sig" > "$state/pushed.sig"
  date +%s > "$state/pushed.at"
  echo "$stamp OK $url/v1/usage" > "$log"
else
  echo "$stamp FAILED $(cat "$state/push.err" 2>/dev/null)" > "$log"
  exit 1
fi
