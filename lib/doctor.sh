#!/usr/bin/env bash
# Diagnostics. Depends on lib/os.sh + lib/engine.sh being sourced first.

zu_doctor_check() {
  local desc="$1" ok="$2"
  if [ "$ok" = "0" ]; then
    echo "  [OK]    $desc"
  else
    echo "  [ОШИБКА] $desc"
  fi
}

zu_doctor_run() {
  local os bin
  os="$(zu_os)"
  echo "Диагностика zapret-unix — система: $os ($(zu_arch))"
  echo

  if [ "$os" = "macos" ]; then bin="$(zu_engine_tpws_bin)"; else bin="$(zu_engine_nfqws_bin)"; fi
  zu_doctor_check "движок собран ($bin)" "$([ -x "$bin" ] && echo 0 || echo 1)"

  zu_doctor_check "списки доменов готовы ($ZU_USER_LISTS)" "$([ -d "$ZU_USER_LISTS" ] && echo 0 || echo 1)"
  zu_doctor_check "файлы-подделки на месте ($ZU_REPO_ROOT/payloads)" "$([ -n "$(ls -A "$ZU_REPO_ROOT/payloads" 2>/dev/null)" ] && echo 0 || echo 1)"

  if [ "$os" = "macos" ]; then
    zu_doctor_check "правила firewall (PF) применены" "$(zu_sudo_q pfctl -s info 2>/dev/null | grep -q 'Status: Enabled' && echo 0 || echo 1)"
    zu_doctor_check "обход запущен (tpws)" "$(pgrep -x tpws >/dev/null 2>&1 && echo 0 || echo 1)"
    zu_doctor_check "сетевой интерфейс определён ($(zu_default_iface))" "$([ -n "$(zu_default_iface)" ] && echo 0 || echo 1)"
  elif [ "$os" = "linux" ]; then
    zu_doctor_check "обход запущен (nfqws)" "$(pgrep -x nfqws >/dev/null 2>&1 && echo 0 || echo 1)"
    zu_doctor_check "правило NFQUEUE в iptables применено" "$(zu_sudo iptables -t mangle -L ZAPRET_UNIX >/dev/null 2>&1 && echo 0 || echo 1)"
  fi

  echo
  echo "активная стратегия: $(cat "$ZU_STATE/active-strategy" 2>/dev/null || echo "не выбрана")"
}
