#!/bin/bash
# Usage Meter - statusLine script for Claude Code on macOS (bash 3.2+, needs jq and curl).
#
# Claude Code pipes session JSON to stdin. This script:
#   1. prints a one-line usage summary (shown in the Claude Code status line),
#   2. saves the latest rate-limit snapshot to ./state/usage.json,
#   3. starts push-usage.sh in the background when the snapshot should go to the relay,
#   4. runs the status line that was configured before Usage Meter (if install.sh saved one
#      as ./previous-statusline.sh) with the same input, and prints its output underneath.
#
# It never waits on the network, because Claude Code cancels slow status line scripts.
# Same behaviour as pc/statusline.ps1 on Windows.

# Dots as decimal separators regardless of the system language.
LC_ALL=C
export LC_ALL

MIN_ATTEMPT_GAP=60   # never try the relay more often than this (seconds)
HEARTBEAT=900        # re-push unchanged data this often so the watch knows it is fresh

dir="$(cd "$(dirname "$0")" && pwd)"
state="$dir/state"
input="$(cat)"

fmt_remaining() {
  local s=$1 m
  if [ "$s" -le 0 ]; then printf '0m'; return; fi
  m=$((s / 60))
  if [ "$m" -ge 1440 ]; then printf '%dd%dh' $((m / 1440)) $(((m % 1440) / 60))
  elif [ "$m" -ge 60 ]; then printf '%dh%02dm' $((m / 60)) $((m % 60))
  else printf '%dm' "$m"
  fi
}

# fmt_window LABEL PCT RESETS_AT NOW -> "5h 24% (2h12m)", or nothing when the window is unknown.
fmt_window() {
  if [ -z "$2" ]; then return 0; fi
  printf '%s %.0f%%' "$1" "$2"
  if [ -n "$3" ]; then printf ' (%s)' "$(fmt_remaining $(($3 - $4)))"; fi
}

whole() {
  if [ -n "$1" ]; then printf '%.0f' "$1"; fi
}

read_number() {
  local v
  v="$(cat "$1" 2>/dev/null)"
  case "$v" in
    ''|*[!0-9]*) printf '0' ;;
    *) printf '%s' "$v" ;;
  esac
}

# Prints the usage summary and, when due, starts the push to the relay.
usage_line() {
  local now payload fields h_pct h_reset d_pct d_reset part1 part2 sig pushed_sig pushed_at attempt_at

  if ! command -v jq >/dev/null 2>&1; then
    printf 'usage: jq not installed'
    return 0
  fi

  now="$(date +%s)"

  # Keep the rate_limits object exactly as Claude Code sent it (local file only, never pushed),
  # so new windows such as a per-model weekly limit can be spotted.
  local raw
  raw="$(printf '%s' "$input" | jq -c '.rate_limits // empty' 2>/dev/null)"
  if [ -n "$raw" ]; then
    mkdir -p "$state"
    printf '%s' "$raw" > "$state/rate-limits-raw.json"
  fi

  # Keep only what the watch reads. Prints nothing when there are no rate limits yet.
  payload="$(printf '%s' "$input" | jq -c --argjson now "$now" '
    def win(w):
      if (w | type) == "object" and (w | .used_percentage | type) == "number" then
        {pct: (((w | .used_percentage) * 10 | round) / 10)}
        + (if (w | .resets_at | type) == "number" then {resets_at: (w | .resets_at | floor)} else {} end)
      else null end;
    (.rate_limits // {}) as $r
    | win($r.five_hour) as $h
    | win($r.seven_day) as $d
    | if $h == null and $d == null then empty
      else {updated_at: $now}
           + (if $h != null then {five_hour: $h} else {} end)
           + (if $d != null then {seven_day: $d} else {} end)
      end
  ' 2>/dev/null)"

  if [ -z "$payload" ]; then
    printf 'usage: n/a'
    return 0
  fi

  # "|" (not a tab) so that empty fields stay in place when read splits the line.
  fields="$(printf '%s' "$payload" | jq -r '
    [.five_hour.pct, .five_hour.resets_at, .seven_day.pct, .seven_day.resets_at]
    | map(if . == null then "" else tostring end) | join("|")')"
  IFS='|' read -r h_pct h_reset d_pct d_reset <<EOF
$fields
EOF

  part1="$(fmt_window 5h "$h_pct" "$h_reset" "$now")"
  part2="$(fmt_window 7d "$d_pct" "$d_reset" "$now")"

  # Whole percents, so the relay is only written when the number on the watch would change.
  sig="$(whole "$h_pct")|$h_reset|$(whole "$d_pct")|$d_reset"

  mkdir -p "$state"
  printf '%s' "$payload" > "$state/usage.json"
  printf '%s' "$sig" > "$state/current.sig"

  pushed_sig="$(cat "$state/pushed.sig" 2>/dev/null)"
  pushed_at="$(read_number "$state/pushed.at")"
  attempt_at="$(read_number "$state/attempt.at")"

  if [ -f "$dir/config.json" ] && [ $((now - attempt_at)) -ge "$MIN_ATTEMPT_GAP" ]; then
    if [ "$sig" != "$pushed_sig" ] || [ $((now - pushed_at)) -ge "$HEARTBEAT" ]; then
      printf '%s' "$now" > "$state/attempt.at"
      nohup /bin/bash "$dir/push-usage.sh" </dev/null >/dev/null 2>&1 &
    fi
  fi

  if [ -n "$part1" ] && [ -n "$part2" ]; then printf '%s | %s' "$part1" "$part2"
  else printf '%s%s' "$part1" "$part2"
  fi
}

line="$(usage_line)"

# The status line command that was in settings.json before Usage Meter, if any.
previous="$dir/previous-statusline.sh"
other=""
if [ -s "$previous" ]; then
  other="$(printf '%s' "$input" | /bin/sh "$previous" 2>/dev/null)"
fi

if [ -n "$other" ]; then
  printf '%s\n%s' "$line" "$other"
else
  printf '%s' "$line"
fi
