#!/usr/bin/env bash
# Hostlist/ipset management. Depends on lib/os.sh + lib/engine.sh being sourced first.

ZU_COMMON_LISTS="$ZU_REPO_ROOT/strategies/common"

# User-editable override files, auto-created empty on first run — same convention
# as zapret-discord-youtube's *-user.txt files.
ZU_USER_OVERRIDE_FILES=(list-general-user.txt list-exclude-user.txt ipset-exclude-user.txt)

zu_lists_init() {
  mkdir -p "$ZU_USER_LISTS"
  local f
  for f in "$ZU_COMMON_LISTS"/*.txt; do
    [ -e "$f" ] || continue
    local dest="$ZU_USER_LISTS/$(basename "$f")"
    [ -f "$dest" ] || cp "$f" "$dest"
  done
  for f in "${ZU_USER_OVERRIDE_FILES[@]}"; do
    [ -f "$ZU_USER_LISTS/$f" ] || : > "$ZU_USER_LISTS/$f"
  done
}

zu_lists_update() {
  zu_lists_init
  local f dest
  for f in "$ZU_COMMON_LISTS"/*.txt; do
    [ -e "$f" ] || continue
    dest="$ZU_USER_LISTS/$(basename "$f")"
    cp "$f" "$dest"
    echo "zapret-unix: refreshed $(basename "$f")"
  done
  echo "zapret-unix: lists updated. Your *-user.txt overrides were left untouched."
}

zu_lists_edit_user() {
  zu_lists_init
  local editor="${EDITOR:-vi}"
  "$editor" "${ZU_USER_LISTS}/list-general-user.txt" \
            "${ZU_USER_LISTS}/list-exclude-user.txt" \
            "${ZU_USER_LISTS}/ipset-exclude-user.txt"
}
