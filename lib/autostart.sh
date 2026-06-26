#!/usr/bin/env bash
# Autostart at login/boot: launchd on macOS, systemd on Linux.
# Depends on lib/os.sh + lib/engine.sh being sourced first.

ZU_LAUNCHD_LABEL="com.zapret-unix.daemon"
ZU_LAUNCHD_PLIST="/Library/LaunchDaemons/${ZU_LAUNCHD_LABEL}.plist"
ZU_SYSTEMD_UNIT="/etc/systemd/system/zapret-unix.service"

zu_autostart_macos_on() {
  local strategy
  strategy="$(cat "$ZU_STATE/active-strategy" 2>/dev/null || zu_strategy_recommended)"
  local plist
  plist="$(mktemp)"
  cat > "$plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>${ZU_LAUNCHD_LABEL}</string>
  <key>ProgramArguments</key>
  <array>
    <string>${ZU_REPO_ROOT}/bin/zapret</string>
    <string>start</string>
    <string>${strategy}</string>
  </array>
  <key>RunAtLoad</key><true/>
  <key>StandardOutPath</key><string>${ZU_RUNTIME}/launchd.log</string>
  <key>StandardErrorPath</key><string>${ZU_RUNTIME}/launchd.log</string>
</dict>
</plist>
PLIST
  zu_sudo cp "$plist" "$ZU_LAUNCHD_PLIST"
  rm -f "$plist"
  zu_sudo launchctl load -w "$ZU_LAUNCHD_PLIST"
  echo "zapret-unix: autostart enabled (launchd: $ZU_LAUNCHD_PLIST)"
}

zu_autostart_macos_off() {
  zu_sudo launchctl unload -w "$ZU_LAUNCHD_PLIST" 2>/dev/null || true
  zu_sudo rm -f "$ZU_LAUNCHD_PLIST"
  echo "zapret-unix: autostart disabled"
}

zu_autostart_linux_on() {
  local strategy unit
  strategy="$(cat "$ZU_STATE/active-strategy" 2>/dev/null || zu_strategy_recommended)"
  unit="$(mktemp)"
  cat > "$unit" <<UNIT
[Unit]
Description=zapret-unix DPI bypass
After=network-online.target
Wants=network-online.target

[Service]
Type=forking
ExecStart=${ZU_REPO_ROOT}/bin/zapret start ${strategy}
ExecStop=${ZU_REPO_ROOT}/bin/zapret stop
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
UNIT
  zu_sudo cp "$unit" "$ZU_SYSTEMD_UNIT"
  rm -f "$unit"
  zu_sudo systemctl daemon-reload
  zu_sudo systemctl enable --now zapret-unix.service
  echo "zapret-unix: autostart enabled (systemd: $ZU_SYSTEMD_UNIT)"
}

zu_autostart_linux_off() {
  zu_sudo systemctl disable --now zapret-unix.service 2>/dev/null || true
  zu_sudo rm -f "$ZU_SYSTEMD_UNIT"
  zu_sudo systemctl daemon-reload
  echo "zapret-unix: autostart disabled"
}

zu_autostart_set() {
  local state="$1" os
  os="$(zu_os)"
  case "$state" in
    on)
      case "$os" in
        macos) zu_autostart_macos_on ;;
        linux) zu_autostart_linux_on ;;
        *) echo "zapret-unix: autostart not supported on $os yet" >&2; return 1 ;;
      esac
      ;;
    off)
      case "$os" in
        macos) zu_autostart_macos_off ;;
        linux) zu_autostart_linux_off ;;
        *) echo "zapret-unix: autostart not supported on $os yet" >&2; return 1 ;;
      esac
      ;;
    *)
      echo "zapret-unix: usage: zapret autostart on|off" >&2
      return 1
      ;;
  esac
}
