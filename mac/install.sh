#!/bin/bash
# Usage Meter - installer for macOS. Run it from the unzipped folder:
#
#   bash install.sh
#
# Copies the scripts and config.json to ~/.claude/usage-meter and points Claude Code's
# statusLine at them. A status line that is already configured keeps working: its command
# is saved as previous-statusline.sh and Usage Meter runs it after its own line.
# The original settings are kept in ~/.claude/settings.json.bak. Safe to run again.

src="$(cd "$(dirname "$0")" && pwd)"
dest="$HOME/.claude/usage-meter"
settings="$HOME/.claude/settings.json"
previous="$dest/previous-statusline.sh"

# Run the script through /bin/bash instead of executing it directly: files that arrived in a
# downloaded zip carry macOS's quarantine flag, and executing one fails with
# "bad interpreter: Operation not permitted".
cmd="/bin/bash $dest/statusline.sh"

if ! command -v jq >/dev/null 2>&1; then
  echo "jq is required but not installed. Install it with:  brew install jq"
  exit 1
fi
if ! command -v curl >/dev/null 2>&1; then
  echo "curl is required but not installed."
  exit 1
fi
for f in statusline.sh push-usage.sh config.json; do
  if [ ! -f "$src/$f" ]; then
    echo "$f is missing next to install.sh"
    exit 1
  fi
done
if ! jq -e '.relayUrl and .writeToken' "$src/config.json" >/dev/null 2>&1; then
  echo "config.json must contain relayUrl and writeToken"
  exit 1
fi

mkdir -p "$dest" || exit 1
cp "$src/statusline.sh" "$src/push-usage.sh" "$src/config.json" "$dest/" || exit 1
chmod 700 "$dest"
chmod 600 "$dest/config.json"      # holds the relay tokens
chmod 755 "$dest/statusline.sh" "$dest/push-usage.sh"
echo "Installed scripts to $dest"

if [ ! -f "$settings" ]; then
  if jq -n --arg c "$cmd" '{statusLine: {type: "command", command: $c}}' > "$settings"; then
    echo "Created $settings"
  else
    echo "Could not write $settings"
    exit 1
  fi
elif ! jq -e . "$settings" >/dev/null 2>&1; then
  echo "$settings is not plain JSON, so it was left unchanged."
  echo "Set its statusLine command by hand to:  $cmd"
else
  current="$(jq -r '.statusLine.command // empty' "$settings")"
  case "$current" in
    *usage-meter/statusline.sh*)
      echo "statusLine already points to Usage Meter."
      ;;
    *)
      if [ -n "$current" ]; then
        printf '%s\n' "$current" > "$previous"
        chmod 600 "$previous"
        echo "Saved the existing status line command to $previous"
      fi
      tmp="$(mktemp)"
      # Keeps any other statusLine options (padding, refreshInterval) and all other settings.
      if jq --arg c "$cmd" '.statusLine = ((.statusLine // {}) + {type: "command", command: $c})' "$settings" > "$tmp"; then
        cp "$settings" "$settings.bak"
        mv "$tmp" "$settings"
        echo "Pointed statusLine at Usage Meter (original settings: $settings.bak)"
      else
        rm -f "$tmp"
        echo "Could not update $settings; it was left unchanged."
        exit 1
      fi
      ;;
  esac
fi

if [ -s "$previous" ]; then
  echo "The previous status line still runs, underneath the Usage Meter line."
fi

# Smoke test with no rate limits: the first line must be "usage: n/a"; nothing is sent to the relay.
result="$(printf '{}' | /bin/bash "$dest/statusline.sh" | head -n 1)"
echo "Self-test output: $result"
if [ "$result" = "usage: n/a" ]; then
  echo "Done. Start claude, send a message, and the status line will show your usage."
else
  echo "Unexpected self-test output; check that jq works:  jq --version"
fi
