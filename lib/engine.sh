#!/usr/bin/env bash
# Wraps upstream bol-van/zapret: build, start/stop/status, per-OS branching.
# Sourced by bin/zapret. Depends on lib/os.sh being sourced first.

ZU_REPO_ROOT="${ZU_REPO_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
ZU_PREFIX="${ZU_PREFIX:-$HOME/.local/share/zapret-unix}"
ZU_VENDOR="$ZU_PREFIX/vendor/zapret"
ZU_RUNTIME="$ZU_PREFIX/run"
ZU_STATE="$ZU_PREFIX/state"
ZU_USER_LISTS="$ZU_PREFIX/lists"
ZU_NFQUEUE_NUM=200
ZAPRET_UPSTREAM_REF="${ZAPRET_UPSTREAM_REF:-master}"

zu_engine_init_dirs() {
  mkdir -p "$ZU_PREFIX" "$ZU_RUNTIME" "$ZU_STATE" "$ZU_USER_LISTS"
}

# --- build -------------------------------------------------------------

zu_engine_build() {
  zu_engine_init_dirs
  mkdir -p "$(dirname "$ZU_VENDOR")"
  if [ -d "$ZU_VENDOR/.git" ]; then
    echo "Обновляю движок zapret..."
    git -C "$ZU_VENDOR" fetch --depth=1 origin "$ZAPRET_UPSTREAM_REF"
    git -C "$ZU_VENDOR" checkout -q FETCH_HEAD
  else
    echo "Скачиваю движок zapret из исходников..."
    git clone --depth=1 --branch "$ZAPRET_UPSTREAM_REF" https://github.com/bol-van/zapret.git "$ZU_VENDOR"
  fi

  local target os
  os="$(zu_os)"
  case "$os" in
    macos) target="mac" ;;
    freebsd) target="" ;;
    openbsd) target="bsd" ;;
    linux) target="" ;;
    *) echo "Система '$os' не поддерживается" >&2; return 1 ;;
  esac

  echo "Собираю zapret из исходников (это может занять пару минут)..."
  ( cd "$ZU_VENDOR" && make ${target:+$target} )

  mkdir -p "$ZU_PREFIX/bin"
  if [ "$os" = "macos" ] || [ "$os" = "freebsd" ] || [ "$os" = "openbsd" ]; then
    [ -x "$ZU_VENDOR/nfq/dvtws" ] && cp -f "$ZU_VENDOR/nfq/dvtws" "$ZU_PREFIX/bin/"
  fi
  [ -x "$ZU_VENDOR/tpws/tpws" ] && cp -f "$ZU_VENDOR/tpws/tpws" "$ZU_PREFIX/bin/"
  [ -x "$ZU_VENDOR/nfq/nfqws" ] && cp -f "$ZU_VENDOR/nfq/nfqws" "$ZU_PREFIX/bin/"
  echo "Сборка готова -> $ZU_PREFIX/bin"
}

zu_engine_tpws_bin() { echo "$ZU_PREFIX/bin/tpws"; }
zu_engine_nfqws_bin() { echo "$ZU_PREFIX/bin/nfqws"; }

zu_engine_require_built() {
  local os bin
  os="$(zu_os)"
  if [ "$os" = "macos" ]; then bin="$(zu_engine_tpws_bin)"; else bin="$(zu_engine_nfqws_bin)"; fi
  if [ ! -x "$bin" ]; then
    echo "Движок ещё не собран. Сначала выполните: zapret install" >&2
    return 1
  fi
}

# --- strategy conf loading ----------------------------------------------

# Loads strategies/<os>/<name>.conf, populating TPWS_ARGS/NFQWS_ARGS arrays and
# *_PORTS variables. LISTS/PAYLOADS are exported for the conf file's ${..} refs.
zu_engine_load_conf() {
  local name="$1" os dir file
  os="$(zu_os)"
  case "$os" in
    macos) dir="$ZU_REPO_ROOT/strategies/macos" ;;
    *) dir="$ZU_REPO_ROOT/strategies/linux" ;;
  esac
  file="$dir/$name.conf"
  if [ ! -f "$file" ]; then
    echo "Нет такой стратегии: '$name' (искал в $file)" >&2
    return 1
  fi
  LISTS="$ZU_USER_LISTS"
  PAYLOADS="$ZU_REPO_ROOT/payloads"
  TPWS_ARGS=()
  NFQWS_ARGS=()
  PF_TCP_PORTS=""
  NFQUEUE_TCP_PORTS=""
  NFQUEUE_UDP_PORTS=""
  # shellcheck disable=SC1090
  source "$file"
}

# --- macOS: tpws + PF -----------------------------------------------------

zu_engine_macos_pf_conf() {
  local iface="$1" ports="$2"
  local ll llip
  ll="$(ifconfig "$iface" 2>/dev/null | awk '/inet6 fe80/{print $2; exit}')"
  llip="${ll%%%*}"

  # pf requires strict ordering: options/normalization/queueing, then
  # translation (rdr), then filtering (pass/block). All rdr lines must come
  # before all pass lines, regardless of address family.
  echo "rdr pass on $iface inet  proto tcp from any to any port {$ports} -> 127.0.0.1 port 9878"
  echo "rdr pass on lo0 inet  proto tcp from !127.0.0.0/8 to any port {$ports} -> 127.0.0.1 port 9878"
  if [ -n "$llip" ]; then
    echo "rdr pass on $iface inet6 proto tcp from any to any port {$ports} -> $llip port 9878"
    echo "rdr pass on lo0 inet6 proto tcp from !::1 to any port {$ports} -> $llip port 9878"
  fi

  echo "pass out route-to (lo0 127.0.0.1) inet proto tcp from any to any port {$ports} user { >root }"
  if [ -n "$llip" ]; then
    echo "pass out route-to (lo0 $llip) inet6 proto tcp from any to any port {$ports} user { >root }"
  fi
}

zu_engine_macos_start() {
  local strategy="$1" iface
  zu_engine_load_conf "$strategy" || return 1
  iface="$(zu_default_iface)"
  [ -n "$iface" ] || { echo "Не удалось определить сетевой интерфейс" >&2; return 1; }

  zu_engine_macos_pf_conf "$iface" "$PF_TCP_PORTS" > "$ZU_RUNTIME/pf.conf"
  echo "Применяю правила firewall (нужен sudo)..."
  zu_sudo pfctl -evf "$ZU_RUNTIME/pf.conf"

  echo "Запускаю обход, стратегия: $strategy..."
  zu_sudo "$(zu_engine_tpws_bin)" \
    --user=root --daemon --port=9878 \
    --pidfile="$ZU_RUNTIME/tpws.pid" \
    --debug=@"$ZU_RUNTIME/tpws.log" \
    "${TPWS_ARGS[@]}"

  echo "$strategy" > "$ZU_STATE/active-strategy"
}

zu_engine_macos_stop() {
  if [ -f "$ZU_RUNTIME/tpws.pid" ]; then
    zu_sudo kill "$(cat "$ZU_RUNTIME/tpws.pid")" 2>/dev/null
    rm -f "$ZU_RUNTIME/tpws.pid"
  else
    zu_sudo pkill -x tpws 2>/dev/null
  fi
  echo "Возвращаю стандартные правила firewall..."
  zu_sudo pfctl -f /etc/pf.conf >/dev/null 2>&1
  zu_sudo pfctl -d >/dev/null 2>&1 || true
}

zu_engine_macos_status() {
  local running=0 pf=0
  pgrep -x tpws >/dev/null 2>&1 && running=1
  zu_sudo_q pfctl -s info 2>/dev/null | grep -q "Status: Enabled" && pf=1
  echo "engine: tpws"
  echo "running: $([ $running = 1 ] && echo yes || echo no)"
  echo "pf_enabled: $([ $pf = 1 ] && echo yes || echo no)"
  echo "active_strategy: $(cat "$ZU_STATE/active-strategy" 2>/dev/null || echo none)"
}

# --- Linux: nfqws + iptables NFQUEUE --------------------------------------

zu_engine_linux_fw_apply() {
  local tcp="$1" udp="$2"
  zu_sudo iptables -t mangle -N ZAPRET_UNIX 2>/dev/null
  zu_sudo iptables -t mangle -F ZAPRET_UNIX
  [ -n "$tcp" ] && zu_sudo iptables -t mangle -A ZAPRET_UNIX -p tcp -m multiport --dports "$tcp" -j NFQUEUE --queue-num "$ZU_NFQUEUE_NUM" --queue-bypass
  [ -n "$udp" ] && zu_sudo iptables -t mangle -A ZAPRET_UNIX -p udp -m multiport --dports "$udp" -j NFQUEUE --queue-num "$ZU_NFQUEUE_NUM" --queue-bypass
  zu_sudo iptables -t mangle -C OUTPUT -j ZAPRET_UNIX 2>/dev/null || zu_sudo iptables -t mangle -A OUTPUT -j ZAPRET_UNIX
}

zu_engine_linux_fw_remove() {
  zu_sudo iptables -t mangle -D OUTPUT -j ZAPRET_UNIX 2>/dev/null
  zu_sudo iptables -t mangle -F ZAPRET_UNIX 2>/dev/null
  zu_sudo iptables -t mangle -X ZAPRET_UNIX 2>/dev/null
}

zu_engine_linux_start() {
  local strategy="$1"
  zu_engine_load_conf "$strategy" || return 1
  echo "Применяю правила iptables/NFQUEUE..."
  zu_engine_linux_fw_apply "$NFQUEUE_TCP_PORTS" "$NFQUEUE_UDP_PORTS"
  echo "Запускаю обход, стратегия: $strategy..."
  zu_sudo "$(zu_engine_nfqws_bin)" \
    --qnum="$ZU_NFQUEUE_NUM" --daemon \
    --pidfile="$ZU_RUNTIME/nfqws.pid" \
    --debug=@"$ZU_RUNTIME/nfqws.log" \
    "${NFQWS_ARGS[@]}"
  echo "$strategy" > "$ZU_STATE/active-strategy"
}

zu_engine_linux_stop() {
  if [ -f "$ZU_RUNTIME/nfqws.pid" ]; then
    zu_sudo kill "$(cat "$ZU_RUNTIME/nfqws.pid")" 2>/dev/null
    rm -f "$ZU_RUNTIME/nfqws.pid"
  else
    zu_sudo pkill -x nfqws 2>/dev/null
  fi
  zu_engine_linux_fw_remove
}

zu_engine_linux_status() {
  local running=0
  pgrep -x nfqws >/dev/null 2>&1 && running=1
  echo "engine: nfqws"
  echo "running: $([ $running = 1 ] && echo yes || echo no)"
  echo "nfqueue_rule: $(zu_sudo iptables -t mangle -L ZAPRET_UNIX >/dev/null 2>&1 && echo present || echo absent)"
  echo "active_strategy: $(cat "$ZU_STATE/active-strategy" 2>/dev/null || echo none)"
}

# --- dispatch ---------------------------------------------------------

zu_engine_start() {
  zu_engine_require_built || return 1
  case "$(zu_os)" in
    macos) zu_engine_macos_start "$1" ;;
    linux) zu_engine_linux_start "$1" ;;
    *) echo "Запуск пока не реализован для $(zu_os)" >&2; return 1 ;;
  esac
}

zu_engine_stop() {
  case "$(zu_os)" in
    macos) zu_engine_macos_stop ;;
    linux) zu_engine_linux_stop ;;
    *) echo "Остановка пока не реализована для $(zu_os)" >&2; return 1 ;;
  esac
}

zu_engine_restart() {
  local strategy="${1:-$(cat "$ZU_STATE/active-strategy" 2>/dev/null)}"
  zu_engine_stop
  zu_engine_start "$strategy"
}

zu_engine_status() {
  case "$(zu_os)" in
    macos) zu_engine_macos_status ;;
    linux) zu_engine_linux_status ;;
    *) echo "Статус пока не реализован для $(zu_os)" >&2; return 1 ;;
  esac
}

# Canary domains used to test whether a strategy actually gets through. Picked
# to cover both Discord and YouTube, with and without being in our own
# hostlists, so the probe reflects real-world browsing.
ZU_AUTOFIX_CANARIES=(https://discord.com/app https://www.youtube.com https://cdn.discordapp.com)

# Returns 0 if a canary URL responds with a real HTTP status within the
# timeout. Treats curl's exit-0-with-000-status (connect/TLS hang) as failure.
zu_engine_probe_url() {
  local url="$1" code
  code="$(curl -m 6 -s -o /dev/null -w '%{http_code}' "$url" 2>/dev/null)"
  [ -n "$code" ] && [ "$code" != "000" ]
}

zu_engine_probe_strategy() {
  local ok=0 total=0 u
  for u in "${ZU_AUTOFIX_CANARIES[@]}"; do
    total=$((total + 1))
    zu_engine_probe_url "$u" && ok=$((ok + 1))
  done
  echo "$ok/$total"
}

# Tries each available strategy in turn, keeps the daemon running on the
# first one that passes every canary. If none pass fully, falls back to
# whichever scored highest and reports it honestly instead of pretending.
zu_engine_autofix() {
  local dir name best_name="" best_score=-1 ok total score result
  dir="$(zu_strategies_dir)"
  for f in "$dir"/*.conf; do
    [ -e "$f" ] || continue
    name="$(basename "$f" .conf)"
    echo "==> пробую стратегию: $name"
    if ! zu_engine_start "$name" >/dev/null 2>&1; then
      echo "    не удалось запустить, пропускаю"
      continue
    fi
    sleep 2
    result="$(zu_engine_probe_strategy)"
    ok="${result%/*}"; total="${result#*/}"
    echo "    результат: $ok из $total сайтов открылись"
    if [ "$ok" = "$total" ]; then
      echo "==> '$name' работает полностью, оставляю включённой"
      return 0
    fi
    score=$ok
    if [ "$score" -gt "$best_score" ]; then
      best_score=$score
      best_name=$name
    fi
    zu_engine_stop >/dev/null 2>&1
  done

  if [ -n "$best_name" ]; then
    echo "==> ни одна стратегия не прошла все проверки полностью"
    echo "==> включаю лучшую из найденных: '$best_name' ($best_score/${#ZU_AUTOFIX_CANARIES[@]})"
    zu_engine_start "$best_name"
  else
    echo "==> ни одна стратегия не запустилась, проверьте 'zapret doctor'"
    return 1
  fi
}

zu_engine_logs() {
  local follow="$1" logfile
  if [ "$(zu_os)" = "macos" ]; then logfile="$ZU_RUNTIME/tpws.log"; else logfile="$ZU_RUNTIME/nfqws.log"; fi
  [ -f "$logfile" ] || { echo "Журнал пока пуст ($logfile)" >&2; return 1; }
  if [ "$follow" = "-f" ]; then tail -f "$logfile"; else tail -n 100 "$logfile"; fi
}
