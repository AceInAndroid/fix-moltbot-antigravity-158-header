#!/usr/bin/env bash
set -euo pipefail

NO_RESTART="false"
if [[ "${1:-}" == "--no-restart" ]]; then
  NO_RESTART="true"
fi

log() { printf '%s\n' "[$(date +'%Y-%m-%d %H:%M:%S')] $*"; }
die() { printf '%s\n' "ERROR: $*" >&2; exit 1; }

# --- Detect Antigravity.app path ---
AG_APP="${AG_APP:-}"
if [[ -z "$AG_APP" ]]; then
  if [[ -d "/Applications/Antigravity.app" ]]; then
    AG_APP="/Applications/Antigravity.app"
  elif [[ -d "$HOME/Applications/Antigravity.app" ]]; then
    AG_APP="$HOME/Applications/Antigravity.app"
  fi
fi

[[ -n "$AG_APP" ]] || die "Antigravity.app not found in /Applications or ~/Applications. Set AG_APP=/path/to/Antigravity.app"
[[ -d "$AG_APP" ]] || die "AG_APP does not exist: $AG_APP"

INFO_PLIST="$AG_APP/Contents/Info.plist"
[[ -f "$INFO_PLIST" ]] || die "Info.plist not found: $INFO_PLIST"

AG_VER="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$INFO_PLIST" 2>/dev/null || true)"
[[ -n "$AG_VER" ]] || die "Failed to read CFBundleShortVersionString from $INFO_PLIST"

ARCH="$(uname -m)"

log "Detected Antigravity.app: $AG_APP"
log "Detected Antigravity version: $AG_VER"
log "Detected arch: $ARCH"

command -v npm >/dev/null 2>&1 || die "npm not found. Make sure your nvm environment is loaded."
NPM_ROOT="$(npm root -g 2>/dev/null || true)"
[[ -n "$NPM_ROOT" ]] || die "Failed to get npm root -g."

CLAW_DIR="$NPM_ROOT/clawdbot"
[[ -d "$CLAW_DIR" ]] || die "clawdbot not found at $CLAW_DIR (npm root -g = $NPM_ROOT)."

log "clawdbot directory: $CLAW_DIR"

FILES=(
  "$CLAW_DIR/dist/infra/provider-usage.fetch.antigravity.js"
  "$CLAW_DIR/dist/commands/antigravity-oauth.js"
  "$CLAW_DIR/node_modules/@mariozechner/pi-ai/dist/providers/google-gemini-cli.js"
  "$CLAW_DIR/node_modules/@mariozechner/pi-ai/dist/utils/oauth/google-antigravity.js"
)

EXISTING_FILES=()
for f in "${FILES[@]}"; do
  if [[ -f "$f" ]]; then
    EXISTING_FILES+=("$f")
  else
    log "WARN: file not found (skipping): $f"
  fi
done
[[ ${#EXISTING_FILES[@]} -gt 0 ]] || die "None of the expected files were found. clawdbot package layout may have changed."

BACKUP_DIR="$HOME/.clawdbot/patch-backups/antigravity-$(date +'%Y%m%d-%H%M%S')"
mkdir -p "$BACKUP_DIR"
log "Backup dir: $BACKUP_DIR"

# Replacement strings:
# - X-Goog-Api-Client: keep a literal ${...} in JS string, so we must not let bash/perl expand it.
# - We will write it as a NORMAL JS STRING (double quotes), not template literal, to avoid any shell quoting issues.
XGOOG_REPL="gl-node/\${process.version.replace(/^v/, '')} antigravity/${AG_VER}"
UA_REPL="antigravity/${AG_VER} darwin/${ARCH}"

patch_one() {
  local file="$1"
  log "Patching: $file"

  # Backup original file bytes
  cp -p "$file" "$BACKUP_DIR/$(basename "$file").orig"

  # Do edits into a temp file then atomic move (avoid partial corruption)
  local tmp="${file}.patched.$$"
  cp -p "$file" "$tmp"

  # 1) Replace deprecated X-Goog-Api-Client value
  # 2) Replace fixed gl-node/x.y.z value (if present) to dynamic format
  # 3) Replace User-Agent antigravity/<ver> darwin/<arch>
  /usr/bin/perl -0777 -i -pe '
    my $xgoog = $ENV{XGOOG_REPL};
    my $ua    = $ENV{UA_REPL};

    s/("X-Goog-Api-Client"\s*:\s*)"google-cloud-sdk vscode_cloudshelleditor\/0\.1"/$1"$xgoog"/g;
    s/("X-Goog-Api-Client"\s*:\s*)"gl-node\/\d+\.\d+\.\d+"/$1"$xgoog"/g;

    s/("User-Agent"\s*:\s*)"antigravity\/[^\s"]+\s+darwin\/[^\s"]+"/$1"$ua"/g;
  ' "$tmp"

  # Sanity check: don't allow broken JS syntax like `"X-Goog-Api-Client": ,`
  if grep -n "\"X-Goog-Api-Client\": ," "$tmp" >/dev/null 2>&1; then
    rm -f "$tmp"
    die "Patch produced broken JS in $file. Refusing to overwrite. Backup kept in $BACKUP_DIR"
  fi

  mv "$tmp" "$file"
}

export XGOOG_REPL UA_REPL

log "Patching files..."
for f in "${EXISTING_FILES[@]}"; do
  patch_one "$f"
done

log "Verifying (show key lines)..."
grep -n "X-Goog-Api-Client" "${EXISTING_FILES[@]}" || true
grep -n "\"User-Agent\"" "${EXISTING_FILES[@]}" || true

# Additional check: ensure no old deprecated marker remains anywhere
if grep -R "vscode_cloudshelleditor/0.1" -n "$CLAW_DIR" >/dev/null 2>&1; then
  log "WARN: Found remaining deprecated marker somewhere under $CLAW_DIR:"
  grep -R "vscode_cloudshelleditor/0.1" -n "$CLAW_DIR" | head -n 20
else
  log "OK: No remaining vscode_cloudshelleditor/0.1 found."
fi

if [[ "$NO_RESTART" == "true" ]]; then
  log "Skipping gateway restart (--no-restart)."
else
  if command -v clawdbot >/dev/null 2>&1; then
    log "Restarting clawdbot gateway..."
    pkill -f "clawdbot.*gateway" >/dev/null 2>&1 || true
    clawdbot gateway start
    log "Gateway restarted."
  else
    log "WARN: clawdbot command not found in PATH. Skipping restart."
    log "Restart manually:"
    log "  pkill -f \"clawdbot.*gateway\"; clawdbot gateway start"
  fi
fi

log "Done."
log "Backups saved at: $BACKUP_DIR"