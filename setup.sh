#!/bin/bash

# Finish Power Tab setup in the terminal: install and enable the shell plugin
# if needed, append or update its marked trigger block in the user's Hyprland
# bindings, reload Hyprland, and show the setup-complete notification.
# Run with --uninstall to remove the trigger block again.

set -euo pipefail

PLUGIN_ID="io.github.yuiitsu0.power-tab"
REPO_URL="https://github.com/yuiitsu0/omarchy-power-tab.git"
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
LUA_FILE="$SCRIPT_DIR/power-tab.lua"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"
PLUGINS_DIR="$CONFIG_DIR/omarchy/plugins"
INSTALLED_DIR="$PLUGINS_DIR/$PLUGIN_ID"
BINDINGS_FILE="$CONFIG_DIR/hypr/bindings.lua"
MARKER_START="-- >>> $PLUGIN_ID >>>"
MARKER_END="-- <<< $PLUGIN_ID <<<"

UNINSTALL=0

usage() {
  cat <<USAGE
Usage: setup.sh [--uninstall]

With no arguments, installs and enables $PLUGIN_ID when missing, appends or
updates its marked trigger block in ~/.config/hypr/bindings.lua, reloads
Hyprland, and sends a setup-complete notification.

  --uninstall   Remove the marked trigger block from ~/.config/hypr/bindings.lua
                and reload Hyprland. The plugin itself is removed separately with
                omarchy plugin remove $PLUGIN_ID.
  -h, --help    Show this help.
USAGE
}

fail() {
  echo "setup.sh: $*" >&2
  exit 1
}

while (( $# > 0 )); do
  case "$1" in
    --uninstall)
      UNINSTALL=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      fail "unknown option: $1"
      ;;
  esac
done

[[ -f "$LUA_FILE" ]] || fail "missing trigger block: $LUA_FILE"

LAST_BACKUP=""

backup_bindings() {
  local base backup n
  base="$BINDINGS_FILE.bak.$(date -u +%Y%m%d%H%M%S)"
  backup="$base"
  n=1
  while [[ -e "$backup" ]]; do
    backup="$base-$n"
    n=$((n + 1))
  done
  cp -p "$BINDINGS_FILE" "$backup"
  LAST_BACKUP="$backup"
  echo "Backed up bindings to $backup"
}

restore_bindings() {
  if [[ -n "${LAST_BACKUP:-}" && -f "$LAST_BACKUP" ]]; then
    cp -p "$LAST_BACKUP" "$BINDINGS_FILE"
    echo "Restored original bindings from $LAST_BACKUP" >&2
  fi
}

reload_hyprland() {
  if command -v hyprctl >/dev/null 2>&1; then
    if ! hyprctl reload >/dev/null 2>&1; then
      echo "Hyprland reload failed." >&2
      return 1
    fi
    local errors
    errors=$(hyprctl configerrors 2>/dev/null || true)
    if [[ -n "$errors" ]]; then
      echo "Hyprland reported configuration errors after reload:" >&2
      echo "$errors" >&2
      return 1
    fi
  fi
}

validate_markers() {
  [[ -f "$BINDINGS_FILE" ]] || return 0
  awk -v start="$MARKER_START" -v end="$MARKER_END" '
    $0 == start { start_count++; if (in_block) bad = 1; in_block = 1; next }
    $0 == end {
      end_count++
      if (!in_block) bad = 1
      in_block = 0
      next
    }
    END {
      if (in_block || bad || start_count != end_count || start_count > 1) exit 1
      exit 0
    }
  ' "$BINDINGS_FILE"
}

strip_marked_block() {
  awk -v start="$MARKER_START" -v end="$MARKER_END" '
    $0 == start { skipping = 1; next }
    skipping && $0 == end { skipping = 0; next }
    !skipping { print }
  ' "$BINDINGS_FILE"
}

if (( UNINSTALL )); then
  if [[ ! -f "$BINDINGS_FILE" ]]; then
    echo "Power Tab trigger block is not present in $BINDINGS_FILE"
    exit 0
  fi
  if grep -Fqx -- "$MARKER_START" "$BINDINGS_FILE" || grep -Fqx -- "$MARKER_END" "$BINDINGS_FILE"; then
    validate_markers || fail "malformed Power Tab marker block in $BINDINGS_FILE; refusing to modify it"
    backup_bindings
    tmp="$(mktemp "${BINDINGS_FILE}.tmp.XXXXXX")"
    trap 'rm -f "$tmp"' EXIT
    strip_marked_block >"$tmp"
    mv "$tmp" "$BINDINGS_FILE"
    trap - EXIT
    if ! reload_hyprland; then
      restore_bindings
      exit 1
    fi
    echo "Removed Power Tab trigger block from $BINDINGS_FILE"
  else
    echo "Power Tab trigger block is not present in $BINDINGS_FILE"
  fi
  echo "Remove the plugin with: omarchy plugin remove $PLUGIN_ID"
  exit 0
fi

if [[ ! -f "$INSTALLED_DIR/manifest.json" ]]; then
  command -v omarchy >/dev/null 2>&1 || fail "omarchy command not found"
  echo "Installing $PLUGIN_ID from $REPO_URL"
  omarchy plugin add "$REPO_URL" --enable --yes
fi

if ! omarchy plugin list --json 2>/dev/null \
  | jq -e --arg id "$PLUGIN_ID" 'any(.[]; .id == $id and .enabled)' >/dev/null 2>&1; then
  omarchy plugin enable "$PLUGIN_ID"
fi

mkdir -p "${BINDINGS_FILE%/*}"
CHANGED=0
CREATED=0
if [[ -f "$BINDINGS_FILE" ]]; then
  validate_markers || fail "malformed Power Tab marker block in $BINDINGS_FILE; refusing to modify it"
  tmp="$(mktemp "${BINDINGS_FILE}.tmp.XXXXXX")"
  trap 'rm -f "$tmp"' EXIT
  strip_marked_block >"$tmp"
  # Keep exactly one newline between the user's existing content and the block.
  if [[ -s "$tmp" ]] && [[ -n "$(tail -c 1 "$tmp" | tr -d '\n')" ]]; then
    printf '\n' >>"$tmp"
  fi
  cat "$LUA_FILE" >>"$tmp"
  if cmp -s "$tmp" "$BINDINGS_FILE"; then
    rm -f "$tmp"
    trap - EXIT
    echo "Power Tab trigger block is already up to date in $BINDINGS_FILE"
  else
    backup_bindings
    mv "$tmp" "$BINDINGS_FILE"
    trap - EXIT
    CHANGED=1
    echo "Updated Power Tab trigger block in $BINDINGS_FILE"
  fi
else
  cp "$LUA_FILE" "$BINDINGS_FILE"
  CREATED=1
  CHANGED=1
  echo "Created $BINDINGS_FILE with the Power Tab trigger block"
fi

if (( CHANGED )); then
  if ! reload_hyprland; then
    if (( CREATED )); then
      rm -f "$BINDINGS_FILE"
      echo "Removed newly created $BINDINGS_FILE after failed Hyprland reload/config check." >&2
    else
      restore_bindings
    fi
    exit 1
  fi
fi

if command -v omarchy-notification-send >/dev/null 2>&1; then
  omarchy-notification-send --app-name "Power Tab" -g "󰐥" -u normal \
    "Power Tab" \
    "Power Tab has been set up. Try it out by holding Super for 3 seconds or pressing Super 3 times to start." \
    || echo "Power Tab is set up, but the notification could not be sent." >&2
else
  echo "Power Tab is set up; omarchy-notification-send is unavailable, so no notification was sent."
fi

echo "Power Tab trigger installed in $BINDINGS_FILE"
echo "Try it out by holding Super for 3 seconds or pressing Super 3 times."
