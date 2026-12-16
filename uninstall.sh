#!/usr/bin/env bash
set -e
THEME_ID="kali-custom-wallpaper"
ROOT="${KALI_BOOT_ROOT:-}"
TARGET="$ROOT/usr/local/sbin/$THEME_ID-uninstall"

if [[ -x "$TARGET" ]]; then
  exec "$TARGET" "$@"
fi

printf 'Тема не установлена (нет %s).\n' "$TARGET" >&2
exit 1
