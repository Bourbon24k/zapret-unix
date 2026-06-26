#!/usr/bin/env bash
# Strategy preset registry. Depends on lib/os.sh + lib/engine.sh being sourced first.

zu_strategies_dir() {
  case "$(zu_os)" in
    macos) echo "$ZU_REPO_ROOT/strategies/macos" ;;
    *) echo "$ZU_REPO_ROOT/strategies/linux" ;;
  esac
}

# One-line description shown next to each strategy name, pulled from the first
# comment block in the .conf file (everything after the title line).
zu_strategy_describe() {
  local file="$1"
  awk '/^# / && NR>1 {sub(/^# /,""); print; if (!/[,]$/) exit}' "$file" | head -3 | sed 's/^/    /'
}

zu_strategy_list() {
  local dir f name
  dir="$(zu_strategies_dir)"
  local active
  active="$(cat "$ZU_STATE/active-strategy" 2>/dev/null || echo "")"
  for f in "$dir"/*.conf; do
    [ -e "$f" ] || continue
    name="$(basename "$f" .conf)"
    if [ "$name" = "$active" ]; then
      echo "* $name (active)"
    else
      echo "  $name"
    fi
    zu_strategy_describe "$f"
  done
}

zu_strategy_exists() {
  [ -f "$(zu_strategies_dir)/$1.conf" ]
}

zu_strategy_recommended() {
  case "$(zu_os)" in
    macos) echo "general" ;;
    *) echo "general" ;;
  esac
}

zu_strategy_use() {
  local name="$1"
  if ! zu_strategy_exists "$name"; then
    echo "zapret-unix: no such strategy '$name'. Run 'zapret strategy list' to see options." >&2
    return 1
  fi
  zu_engine_restart "$name"
}
