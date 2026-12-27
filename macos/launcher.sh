#!/bin/bash
# TvBox macOS Launcher
# Runs the bundled TvBoxOSC APK natively on Apple Silicon Macs via Google Android CLI (droidsim).
set -euo pipefail

export PATH="/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin:/usr/bin:/bin:/usr/sbin:/sbin:${PATH:-}"

CONTENTS_DIR="$(cd "$(dirname "$0")/.." && pwd)"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
APK_PATH="$RESOURCES_DIR/TvBox.apk"
BUNDLED_RUNTIME="$RESOURCES_DIR/runtime"
LOG_DIR="$HOME/Library/Logs"
LOG_FILE="$LOG_DIR/TvBox.log"
LOCK_DIR="${TMPDIR:-/tmp}/dev.tvbox.macos.lock"

mkdir -p "$LOG_DIR"

log() {
  printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "$LOG_FILE"
}

alert_error() {
  local msg="$1"
  log "ERROR: $msg"
  /usr/bin/osascript -e "display alert \"TvBox 启动失败\" message \"${msg//\"/\\\"}\" as critical" >/dev/null 2>&1 || true
}

# Architecture guard (droidsim on macOS requires Apple Silicon)
if [[ "$(/usr/bin/uname -m)" != "arm64" ]]; then
  alert_error "TvBox 目前仅支持 Apple Silicon（M1/M2/M3/M4）Mac，暂不支持 Intel Mac。"
  exit 1
fi

if [[ ! -f "$APK_PATH" ]]; then
  alert_error "未找到内置 APK：$APK_PATH"
  exit 1
fi

# Choose droidsim instance name:
# Reuse existing apksim TVBox instance if present so user configs/sources are preserved.
INSTANCE_NAME="${TVBOX_INSTANCE:-tvbox}"
if [[ -z "${TVBOX_INSTANCE:-}" \
      && ! -d "$HOME/.apksim/run/tvbox" \
      && -d "$HOME/.apksim/run/apksim-com.github.tvbox.osc.jun" ]]; then
  INSTANCE_NAME="apksim-com.github.tvbox.osc.jun"
fi

# Prevent duplicate launches of the same instance
if [[ -d "$LOCK_DIR" ]]; then
  OLD_PID="$(cat "$LOCK_DIR/pid" 2>/dev/null || true)"
  if [[ -n "$OLD_PID" ]] && kill -0 "$OLD_PID" 2>/dev/null; then
    log "TvBox already running (pid=$OLD_PID), bringing window to front."
    /usr/bin/osascript -e 'tell application "System Events" to set frontmost of every process whose name contains "apksim" or name contains "droidsim" to true' >/dev/null 2>&1 || true
    exit 0
  fi
  rm -rf "$LOCK_DIR"
fi

mkdir -p "$LOCK_DIR"
echo $$ > "$LOCK_DIR/pid"
trap 'rm -rf "$LOCK_DIR"' EXIT

# Locate Android CLI binary (bundled runtime first, then user installation)
ANDROID_BIN=""
if [[ -x "$BUNDLED_RUNTIME/bin/android" ]]; then
  ANDROID_BIN="$BUNDLED_RUNTIME/bin/android"
  # Seed local ~/.android/cli packs from bundled runtime if missing (offline portable mode)
  if [[ -d "$BUNDLED_RUNTIME/packs" ]]; then
    mkdir -p "$HOME/.android/cli/packs"
    for ver_dir in "$BUNDLED_RUNTIME/packs"/*; do
      [[ -d "$ver_dir/apksim" ]] || continue
      ver="$(basename "$ver_dir")"
      if [[ ! -e "$HOME/.android/cli/packs/$ver/apksim" ]]; then
        mkdir -p "$HOME/.android/cli/packs/$ver"
        ln -s "$ver_dir/apksim" "$HOME/.android/cli/packs/$ver/apksim"
        log "Linked bundled droidsim pack $ver into ~/.android/cli/packs/$ver/apksim"
      fi
    done
    [[ -f "$BUNDLED_RUNTIME/tos_displayed" && ! -f "$HOME/.android/cli/tos_displayed" ]] && \
      cp "$BUNDLED_RUNTIME/tos_displayed" "$HOME/.android/cli/tos_displayed" 2>/dev/null || true
  fi
elif [[ -x "$HOME/.local/bin/android" ]]; then
  ANDROID_BIN="$HOME/.local/bin/android"
elif command -v android >/dev/null 2>&1; then
  ANDROID_BIN="$(command -v android)"
fi

has_droidsim_pack() {
  local d
  for d in "$HOME/.android/cli/packs"/*/apksim; do
    [[ -e "$d" ]] && return 0
  done
  return 1
}

# First-run guided setup if Android CLI or droidsim pack is missing
if [[ -z "$ANDROID_BIN" ]] || ! has_droidsim_pack; then
  log "Android CLI or droidsim runtime missing; prompting user for one-time setup."
  CHOICE="$(/usr/bin/osascript <<'EOF' 2>/dev/null || true
set dlg to display dialog "首次运行 TvBox 需要安装 Google Android CLI 及 droidsim 运行时（一次性下载约 650 MB）。" & return & return & "点击“自动安装并启动”将打开终端完成官方运行时安装，安装完成后自动启动 TvBox。" with title "TvBox 首次运行环境配置" buttons {"取消", "自动安装并启动"} default button "自动安装并启动"
button returned of dlg
EOF
)"
  if [[ "$CHOICE" != "自动安装并启动" ]]; then
    exit 0
  fi

  SETUP_SCRIPT="${TMPDIR:-/tmp}/tvbox-first-run-setup.sh"
  cat > "$SETUP_SCRIPT" <<EOF
#!/bin/bash
set -euo pipefail
export PATH="/opt/homebrew/bin:/usr/local/bin:\$HOME/.local/bin:/usr/bin:/bin:/usr/sbin:/sbin:\${PATH:-}"
echo "=========================================="
echo "  TvBox 首次运行环境配置 (Google Android CLI)"
echo "=========================================="
if ! command -v android >/dev/null 2>&1 && [[ ! -x "\$HOME/.local/bin/android" ]]; then
  echo "[1/2] 正在下载安装 Google Android CLI..."
  curl -fsSL https://dl.google.com/android/cli/latest/darwin_arm64/install.sh | bash
else
  echo "[1/2] 已检测到 Android CLI，跳过安装。"
fi
ANDROID_CMD="\${HOME}/.local/bin/android"
[[ -x "\$ANDROID_CMD" ]] || ANDROID_CMD="\$(command -v android)"
echo "[2/2] 正在初始化 droidsim 运行时（约 650 MB，请保持网络畅通）..."
ANDROID_CLI_APKSIM=1 "\$ANDROID_CMD" apksim -- version
echo ""
echo "环境配置完成！正在启动 TvBox..."
open "$CONTENTS_DIR/.."
EOF
  chmod +x "$SETUP_SCRIPT"
  rm -rf "$LOCK_DIR"
  /usr/bin/osascript -e "tell application \"Terminal\"
    activate
    do script \"bash '$SETUP_SCRIPT'\"
  end tell" >/dev/null 2>&1
  exit 0
fi

# Launch TvBox APK directly via Google droidsim
PROFILE="${TVBOX_PROFILE:-tv}"
SCALE="${TVBOX_SCALE:-auto}"
AUDIO_MODE="${TVBOX_AUDIO:-host}"
PREVENT_SLEEP="${TVBOX_PREVENT_SLEEP:-1}"

# Ignore SIGPIPE so child processes inherit SIG_IGN across execve (prevents broken-pipe crashes
# when switching tracks/subtitles or seeking against local HTTP proxy streams on macOS).
trap '' PIPE

CMD=(
  /usr/bin/env ANDROID_CLI_APKSIM=1 "$ANDROID_BIN" apksim --
  "$APK_PATH"
  --profile "$PROFILE"
  --scale "$SCALE"
  --audio "$AUDIO_MODE"
  --instance "$INSTANCE_NAME"
  --anr-timeout 0
)

# Prevent macOS display & idle system sleep while TvBox is running (automatically released on exit)
if [[ "$PREVENT_SLEEP" == "1" && -x /usr/bin/caffeinate ]]; then
  log "Launching TvBox with caffeinate -d -i (instance=$INSTANCE_NAME, profile=$PROFILE, audio=$AUDIO_MODE, android=$ANDROID_BIN)"
  exec /usr/bin/caffeinate -d -i -- "${CMD[@]}" >> "$LOG_FILE" 2>&1
else
  log "Launching TvBox (instance=$INSTANCE_NAME, profile=$PROFILE, audio=$AUDIO_MODE, android=$ANDROID_BIN)"
  exec "${CMD[@]}" >> "$LOG_FILE" 2>&1
fi
