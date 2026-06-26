#!/usr/bin/env bash
# zapret-unix installer: deps, engine build, runtime layout, PATH symlink.
set -euo pipefail

ZU_REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export ZU_REPO_ROOT

source "$ZU_REPO_ROOT/lib/os.sh"
source "$ZU_REPO_ROOT/lib/engine.sh"
source "$ZU_REPO_ROOT/lib/lists.sh"

os="$(zu_os)"
echo "zapret-unix installer — detected OS: $os"

case "$os" in
  macos)
    if ! xcode-select -p >/dev/null 2>&1; then
      echo "zapret-unix: installing Xcode Command Line Tools (needed to build zapret)..."
      xcode-select --install || true
      echo "Re-run this installer once the Xcode CLT install finishes."
      exit 1
    fi
    if ! command -v git >/dev/null 2>&1; then
      echo "zapret-unix: git not found even after Xcode CLT; aborting." >&2
      exit 1
    fi
    if ! command -v gum >/dev/null 2>&1; then
      echo "zapret-unix: installing gum (for the TUI dashboard)..."
      zu_pkg_install gum || echo "zapret-unix: could not install gum automatically, the CLI still works without it." >&2
    fi
    ;;
  linux)
    deps=(git make gcc gum)
    case "$(zu_pkg_manager)" in
      apt) zu_pkg_install build-essential git libnetfilter-queue-dev libcap-dev ;;
      dnf) zu_pkg_install gcc make git libnetfilter_queue-devel libcap-devel ;;
      pacman) zu_pkg_install base-devel git libnetfilter_queue libcap ;;
      *) echo "zapret-unix: unrecognized package manager, install build tools + libnetfilter_queue-dev manually" >&2 ;;
    esac
    if ! command -v gum >/dev/null 2>&1; then
      echo "zapret-unix: gum not auto-installed on Linux; see https://github.com/charmbracelet/gum#installation" >&2
      echo "(CLI subcommands work fine without it.)"
    fi
    ;;
  freebsd|openbsd)
    echo "zapret-unix: BSD support is best-effort; make sure git/make/a C compiler are installed." >&2
    ;;
  *)
    echo "zapret-unix: unsupported OS '$os'" >&2
    exit 1
    ;;
esac

zu_engine_build
zu_lists_init

bin_target=""
for cand in "$HOME/.local/bin" "/usr/local/bin"; do
  if [ -d "$cand" ] || mkdir -p "$cand" 2>/dev/null; then
    bin_target="$cand"
    break
  fi
done

if [ -n "$bin_target" ]; then
  ln -sf "$ZU_REPO_ROOT/bin/zapret" "$bin_target/zapret"
  ln -sf "$ZU_REPO_ROOT/bin/zapret" "$bin_target/zapret-unix"
  echo "zapret-unix: linked $bin_target/{zapret,zapret-unix} -> $ZU_REPO_ROOT/bin/zapret"
  case ":$PATH:" in
    *":$bin_target:"*) ;;
    *) echo "zapret-unix: add '$bin_target' to your PATH to use the bare 'zapret' command." ;;
  esac
else
  echo "zapret-unix: could not find a writable bin dir on PATH; run via $ZU_REPO_ROOT/bin/zapret"
fi

cat <<DONE

zapret-unix installed.

Next steps:
  zapret start            # start the bypass with the recommended strategy
  zapret                  # or just launch the interactive dashboard
  zapret doctor           # sanity-check the install

macOS note: only TCP/TLS traffic (websites, Discord text/web chat) is bypassed.
Discord voice and YouTube's QUIC transport are not covered — see README.md.
DONE
