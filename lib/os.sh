#!/usr/bin/env bash
# OS / package-manager detection helpers. Sourced by other lib/*.sh and bin/zapret.

zu_os() {
  case "$(uname -s)" in
    Darwin) echo "macos" ;;
    Linux) echo "linux" ;;
    FreeBSD) echo "freebsd" ;;
    OpenBSD) echo "openbsd" ;;
    *) echo "unknown" ;;
  esac
}

zu_arch() {
  uname -m
}

# Picks a package manager command prefix usable as: $(zu_pkg_install) pkg1 pkg2
zu_pkg_manager() {
  if command -v brew >/dev/null 2>&1; then echo "brew"
  elif command -v apt-get >/dev/null 2>&1; then echo "apt"
  elif command -v dnf >/dev/null 2>&1; then echo "dnf"
  elif command -v pacman >/dev/null 2>&1; then echo "pacman"
  elif command -v pkg >/dev/null 2>&1; then echo "pkg"
  else echo "none"
  fi
}

zu_pkg_install() {
  local mgr
  mgr="$(zu_pkg_manager)"
  case "$mgr" in
    brew) brew install "$@" ;;
    apt) sudo apt-get update -y && sudo apt-get install -y "$@" ;;
    dnf) sudo dnf install -y "$@" ;;
    pacman) sudo pacman -Sy --noconfirm "$@" ;;
    pkg) sudo pkg install -y "$@" ;;
    *)
      echo "zapret-unix: no supported package manager found, install manually: $*" >&2
      return 1
      ;;
  esac
}

# True (0) if running as root.
zu_is_root() {
  [ "$(id -u)" = "0" ]
}

# Re-run a privileged command via sudo, prompting clearly about why.
zu_sudo() {
  if zu_is_root; then
    "$@"
  else
    echo "zapret-unix: requesting sudo for: $*" >&2
    sudo "$@"
  fi
}

# Same as zu_sudo but without the announcement — for frequent read-only status
# checks where the chatter would be noise rather than useful transparency.
zu_sudo_q() {
  if zu_is_root; then
    "$@"
  else
    sudo "$@"
  fi
}

zu_default_iface() {
  case "$(zu_os)" in
    macos) route -n get default 2>/dev/null | awk '/interface:/{print $2}' ;;
    linux) ip route show default 2>/dev/null | awk '/default/{print $5; exit}' ;;
    *) echo "" ;;
  esac
}
