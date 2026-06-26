#!/usr/bin/env bash
# Интерфейс на gum. Требует, чтобы перед этим были загружены lib/os.sh,
# lib/engine.sh, lib/strategies.sh, lib/lists.sh.

ZU_ACCENT=212   # розово-фиолетовый акцент charm, для заголовков и выделений
ZU_GREEN=78
ZU_RED=203
ZU_DIM=240

zu_tui_require_gum() {
  if ! command -v gum >/dev/null 2>&1; then
    echo "Для интерфейса нужна программа 'gum', а её нет." >&2
    echo "Установите: brew install gum   (или просто запустите ./install.sh)" >&2
    echo "Команды 'zapret start/stop/status' и другие работают и без gum." >&2
    return 1
  fi
}

zu_tui_pause() {
  gum input --placeholder "нажмите Enter, чтобы продолжить" >/dev/null 2>&1 || true
}

# Start/stop/restart нужны права root (firewall + сам процесс). Запрашиваем
# пароль sudo заранее, открыто, до того как спрятать работу за спиннером —
# gum spin по умолчанию скрывает вывод команды, и пароль некому было бы
# показать (выглядело бы как зависание).
zu_tui_sudo_prime() {
  if ! zu_is_root && ! sudo -n true 2>/dev/null; then
    gum style --foreground "$ZU_DIM" "(нужен пароль администратора, чтобы применить правила firewall)"
    sudo -v
  fi
}

# Запущен ли сейчас процесс обхода (tpws/nfqws)?
zu_tui_is_running() {
  if [ "$(zu_os)" = "macos" ]; then
    pgrep -x tpws >/dev/null 2>&1
  else
    pgrep -x nfqws >/dev/null 2>&1
  fi
}

zu_tui_header() {
  local os strategy dot state_text
  os="$(zu_os)"
  strategy="$(cat "$ZU_STATE/active-strategy" 2>/dev/null || echo "не выбрана")"

  if zu_tui_is_running; then
    dot="$(gum style --foreground "$ZU_GREEN" "●")"
    state_text="$(gum style --foreground "$ZU_GREEN" --bold "включён")"
  else
    dot="$(gum style --foreground "$ZU_RED" "●")"
    state_text="$(gum style --foreground "$ZU_RED" --bold "выключен")"
  fi

  local title body
  title="$(gum style --foreground "$ZU_ACCENT" --bold "zapret-unix")  $(gum style --foreground "$ZU_DIM" "обход блокировок Discord/YouTube")"
  body="$(printf '%s\n%-14s %s %s\n%-14s %s\n%-14s %s' \
    "" \
    "обход:" "$dot" "$state_text" \
    "стратегия:" "$(gum style --bold "$strategy")" \
    "система:" "$(gum style --foreground "$ZU_DIM" "$os ($(zu_arch))")")"

  gum style --border rounded --margin "1 0" --padding "0 2" --border-foreground "$ZU_ACCENT" \
    "$title
$body"
}

zu_tui_pick_strategy() {
  local dir names
  dir="$(zu_strategies_dir)"
  names=$(basename -a "$dir"/*.conf 2>/dev/null | sed 's/\.conf$//')
  [ -n "$names" ] || { echo "Стратегии не найдены в $dir" >&2; return 1; }
  echo "$names" | gum choose --header "$(gum style --foreground "$ZU_ACCENT" 'Выберите стратегию')" --cursor.foreground "$ZU_ACCENT"
}

# Красивый вывод `zapret status` построчно key: value.
zu_tui_render_status() {
  local line key val color
  while IFS= read -r line; do
    key="${line%%:*}"
    val="${line#*: }"
    case "$val" in
      yes) color="$ZU_GREEN"; val="да" ;;
      no) color="$ZU_RED"; val="нет" ;;
      *) color="" ;;
    esac
    if [ -n "$color" ]; then
      printf "%-18s %s\n" "$key" "$(gum style --foreground "$color" --bold "$val")"
    else
      printf "%-18s %s\n" "$key" "$(gum style --bold "$val")"
    fi
  done
  echo
}

zu_tui_menu_items() {
  if zu_tui_is_running; then
    echo "Выключить обход"
    echo "Перезапустить обход"
  else
    echo "Включить обход"
  fi
  echo "Подобрать рабочую стратегию автоматически"
  echo "Выбрать стратегию вручную"
  echo "Статус"
  echo "Журнал работы"
  echo "Мои списки сайтов (добавить/исключить)"
  echo "Обновить списки сайтов"
  echo "Автозапуск при входе в систему"
  echo "Диагностика"
  echo "Выход"
}

zu_tui_main() {
  zu_tui_require_gum || { zu_usage; return 1; }

  while true; do
    clear
    zu_tui_header
    choice=$(zu_tui_menu_items | gum choose \
      --header "$(gum style --foreground "$ZU_DIM" 'Что сделать?')" \
      --cursor.foreground "$ZU_ACCENT" --selected.foreground "$ZU_ACCENT")

    case "$choice" in
      "Включить обход")
        s="$(cat "$ZU_STATE/active-strategy" 2>/dev/null || zu_strategy_recommended)"
        zu_tui_sudo_prime
        gum spin --title "Включаю (стратегия: $s)..." --spinner.foreground "$ZU_ACCENT" -- \
          "$ZU_REPO_ROOT/bin/zapret" start "$s"
        echo
        gum style --foreground "$ZU_GREEN" "✓ обход включён, стратегия '$s'"
        zu_tui_pause
        ;;
      "Выключить обход")
        if gum confirm "Выключить обход?"; then
          zu_tui_sudo_prime
          gum spin --title "Выключаю..." --spinner.foreground "$ZU_ACCENT" -- \
            "$ZU_REPO_ROOT/bin/zapret" stop
          gum style --foreground "$ZU_RED" "✓ обход выключен"
          zu_tui_pause
        fi
        ;;
      "Перезапустить обход")
        s="$(cat "$ZU_STATE/active-strategy" 2>/dev/null || zu_strategy_recommended)"
        zu_tui_sudo_prime
        gum spin --title "Перезапускаю ($s)..." --spinner.foreground "$ZU_ACCENT" -- \
          "$ZU_REPO_ROOT/bin/zapret" restart "$s"
        gum style --foreground "$ZU_GREEN" "✓ перезапущено"
        zu_tui_pause
        ;;
      "Подобрать рабочую стратегию автоматически")
        clear
        zu_tui_header
        gum style --foreground "$ZU_DIM" "Сейчас по очереди проверю несколько стратегий на Discord и YouTube."
        gum style --foreground "$ZU_DIM" "Это займёт около минуты, подождите."
        echo
        zu_tui_sudo_prime
        "$ZU_REPO_ROOT/bin/zapret" autofix
        echo
        gum style --foreground "$ZU_GREEN" "Готово."
        zu_tui_pause
        ;;
      "Выбрать стратегию вручную")
        sel="$(zu_tui_pick_strategy)" || continue
        if [ -n "$sel" ]; then
          zu_tui_sudo_prime
          gum spin --title "Переключаю на $sel..." --spinner.foreground "$ZU_ACCENT" -- \
            "$ZU_REPO_ROOT/bin/zapret" strategy use "$sel"
          gum style --foreground "$ZU_GREEN" "✓ теперь работает стратегия '$sel'"
          zu_tui_pause
        fi
        ;;
      "Статус")
        clear
        zu_tui_header
        zu_engine_status | zu_tui_render_status
        zu_tui_pause
        ;;
      "Журнал работы")
        zu_engine_logs | gum pager
        ;;
      "Мои списки сайтов (добавить/исключить)")
        gum style --foreground "$ZU_DIM" "Откроется редактор: добавьте свои домены или исключения и сохраните файл."
        zu_lists_edit_user
        ;;
      "Обновить списки сайтов")
        gum spin --title "Обновляю списки..." --spinner.foreground "$ZU_ACCENT" -- \
          "$ZU_REPO_ROOT/bin/zapret" lists update
        gum style --foreground "$ZU_GREEN" "✓ списки обновлены"
        zu_tui_pause
        ;;
      "Автозапуск при входе в систему")
        source "$ZU_REPO_ROOT/lib/autostart.sh"
        if gum confirm "Включить автозапуск обхода при входе в систему?"; then
          zu_autostart_set on
        else
          zu_autostart_set off
        fi
        zu_tui_pause
        ;;
      "Диагностика")
        clear
        zu_tui_header
        source "$ZU_REPO_ROOT/lib/doctor.sh"
        zu_doctor_run | gum pager
        ;;
      "Выход"|"")
        break
        ;;
    esac
  done
}
