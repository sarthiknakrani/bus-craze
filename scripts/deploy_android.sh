#!/bin/zsh
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-/Applications/Godot.app/Contents/MacOS/Godot}"
ADB_BIN="${ADB_BIN:-$(command -v adb || echo "$HOME/Library/Android/sdk/platform-tools/adb")}"
APK_PATH="${APK_PATH:-$PROJECT_DIR/build/BusParty.apk}"
PKG_NAME="${BUSPARTY_ANDROID_PKG:-org.godotengine.busparty}"
PRESET_NAME="${BUSPARTY_ANDROID_PRESET:-Android}"
EXPORT_MODE="${BUSPARTY_ANDROID_EXPORT_MODE:-release}"
FORCE_DEPLOY=0
IF_CHANGED=0

for arg in "$@"; do
  case "$arg" in
    --force) FORCE_DEPLOY=1 ;;
    --if-changed) IF_CHANGED=1 ;;
  esac
done

LOCK_FILE="/tmp/busparty_android_deploy.flock"
STATE_FILE="/tmp/busparty_android_deployed.sha256"
BLOCKED_STATE_FILE="/tmp/busparty_android_user_restricted.sha256"
LOG_FILE="/tmp/busparty_android_deploy.log"

if [[ "${BUSPARTY_DEPLOY_LOCKED:-0}" != "1" ]]; then
  exec python3 -c '
import fcntl, os, subprocess, sys
with open(sys.argv[1], "a+") as f:
    fcntl.flock(f.fileno(), fcntl.LOCK_EX)
    env = dict(os.environ, BUSPARTY_DEPLOY_LOCKED="1")
    sys.exit(subprocess.call(sys.argv[2:], env=env, close_fds=True))
' "$LOCK_FILE" "$0" "$@"
fi

log_msg() {
  local line="[$(date '+%H:%M:%S')] $1"
  echo "$line" | tee -a "$LOG_FILE" >&2
}

get_connected_physical_devices() {
  if [[ ! -x "$ADB_BIN" ]] && ! command -v "$ADB_BIN" >/dev/null 2>&1; then
    return 0
  fi
  "$ADB_BIN" start-server >/dev/null 2>&1 || true
  "$ADB_BIN" devices 2>/dev/null | awk '
    NR > 1 && $2 == "device" && $1 !~ /^emulator-/ { print $1 }
  '
}

compute_hash() {
  python3 "$PROJECT_DIR/tools/watch_android_deploy.py" --hash-only
}

DEVICES=("${(@f)$(get_connected_physical_devices)}")
# Filter empty array element when no device is attached
DEVICES=(${DEVICES:#})

if (( ${#DEVICES[@]} == 0 )); then
  log_msg "No connected physical Android device detected; skipping deploy."
  exit 0
fi

CURRENT_HASH="$(compute_hash)"
if (( IF_CHANGED == 1 && FORCE_DEPLOY == 0 )); then
  if [[ -f "$STATE_FILE" ]] && [[ -f "$APK_PATH" ]]; then
    PREV_HASH="$(cat "$STATE_FILE" 2>/dev/null || true)"
    if [[ "$CURRENT_HASH" == "$PREV_HASH" ]]; then
      exit 0
    fi
  fi
  if [[ -f "$BLOCKED_STATE_FILE" ]] && [[ -f "$APK_PATH" ]]; then
    PREV_BLOCKED="$(cat "$BLOCKED_STATE_FILE" 2>/dev/null || true)"
    if [[ "$CURRENT_HASH" == "$PREV_BLOCKED" ]]; then
      exit 0
    fi
  fi
fi

mkdir -p "$(dirname "$APK_PATH")"
rm -f "${APK_PATH}.idsig" "${APK_PATH}".*.idsig(N)
TMP_APK_PATH="${APK_PATH}.tmp.$$.apk"
rm -f "$TMP_APK_PATH"
EXPORT_FLAG="--export-release"
if [[ "$EXPORT_MODE" == "debug" ]]; then
  EXPORT_FLAG="--export-debug"
fi

# The release keystore password is not stored in export_presets.cfg (that file is
# tracked in git). Inject it from the environment for the duration of the export
# and put the preset back the way we found it.
PRESET_FILE="$PROJECT_DIR/export_presets.cfg"
PRESET_BACKUP=""
inject_release_password() {
  if [[ -z "${BUSPARTY_RELEASE_PASSWORD:-}" || ! -f "$PRESET_FILE" ]]; then
    return
  fi
  PRESET_BACKUP="$(mktemp)"
  cp "$PRESET_FILE" "$PRESET_BACKUP"
  /usr/bin/sed -i '' "s|^keystore/release_password=.*$|keystore/release_password=\"${BUSPARTY_RELEASE_PASSWORD}\"|" "$PRESET_FILE"
}
restore_preset() {
  if [[ -n "$PRESET_BACKUP" && -f "$PRESET_BACKUP" ]]; then
    cp "$PRESET_BACKUP" "$PRESET_FILE"
    rm -f "$PRESET_BACKUP"
  fi
}
trap restore_preset EXIT
inject_release_password

log_msg "Exporting Android APK (${EXPORT_MODE}) for change (${CURRENT_HASH:0:12})..."
"$GODOT_BIN" --headless --path "$PROJECT_DIR" "$EXPORT_FLAG" "$PRESET_NAME" "$TMP_APK_PATH" >>"$LOG_FILE" 2>&1
restore_preset
PRESET_BACKUP=""
mv -f "$TMP_APK_PATH" "$APK_PATH"
rm -f "${TMP_APK_PATH}.idsig" "${APK_PATH}.idsig" "${APK_PATH}".*.idsig(N)

# Re-compute hash after export so Godot's temporary export metadata restore does not re-trigger
POST_HASH="$(compute_hash)"

"$ADB_BIN" start-server >/dev/null 2>&1 || true
DEPLOY_FAILED=0
USER_RESTRICTED=0
for SERIAL in "${DEVICES[@]}"; do
  log_msg "Installing APK onto physical device $SERIAL (non-incremental)..."
  INSTALL_OUT="$("$ADB_BIN" -s "$SERIAL" install -r --no-streaming "$APK_PATH" 2>&1)" || {
    INSTALL_RC=$?
    echo "$INSTALL_OUT" >>"$LOG_FILE"
    if [[ "$INSTALL_OUT" == *"INSTALL_FAILED_USER_RESTRICTED"* ]]; then
      USER_RESTRICTED=1
      log_msg "Install blocked by on-device confirmation on $SERIAL (INSTALL_FAILED_USER_RESTRICTED). Tap 'Install' on the USB install prompt or enable 'Install via USB' in Developer Options."
    elif [[ "$INSTALL_OUT" == *"INSTALL_FAILED_UPDATE_INCOMPATIBLE"* ]]; then
      log_msg "Signature changed on $SERIAL (debug vs release keystore); uninstall old org.godotengine.busparty and retry."
    else
      log_msg "adb install failed on $SERIAL (exit $INSTALL_RC): $(echo "$INSTALL_OUT" | tail -n 1)"
    fi
    DEPLOY_FAILED=1
    continue
  }
  echo "$INSTALL_OUT" >>"$LOG_FILE"
  ACT="$("$ADB_BIN" -s "$SERIAL" shell cmd package resolve-activity --brief "$PKG_NAME" 2>/dev/null | tail -n 1 | tr -d '\r')"
  "$ADB_BIN" -s "$SERIAL" shell am force-stop "$PKG_NAME" >/dev/null 2>&1 || true
  if [[ -n "$ACT" && "$ACT" == */* ]]; then
    "$ADB_BIN" -s "$SERIAL" shell am start -n "$ACT" >>"$LOG_FILE" 2>&1
    log_msg "Launched $ACT on $SERIAL."
  else
    "$ADB_BIN" -s "$SERIAL" shell monkey -p "$PKG_NAME" -c android.intent.category.LAUNCHER 1 >>"$LOG_FILE" 2>&1 || true
    log_msg "Launched $PKG_NAME via monkey on $SERIAL."
  fi
done

if (( DEPLOY_FAILED != 0 )); then
  if (( USER_RESTRICTED != 0 )); then
    echo "$POST_HASH" > "$BLOCKED_STATE_FILE"
  fi
  exit 1
fi

rm -f "$BLOCKED_STATE_FILE"
echo "$POST_HASH" > "$STATE_FILE"
log_msg "Deploy completed cleanly (${#DEVICES[@]} device(s))."
