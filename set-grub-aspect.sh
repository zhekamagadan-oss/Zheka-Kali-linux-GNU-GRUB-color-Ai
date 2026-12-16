#!/usr/bin/env bash
set -Eeuo pipefail

THEME_ID="kali-custom-wallpaper"
ROOT="${KALI_BOOT_ROOT:-}"

log() { printf '[kali-wallpaper] %s\n' "$*"; }
die() { printf '[kali-wallpaper] ОШИБКА: %s\n' "$*" >&2; exit 1; }

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  cat <<'EOF'
Использование: sudo kali-custom-wallpaper-grub-aspect {16x9|16x10|4x3}
Подбирает фон GRUB под соотношение сторон видеорежима GRUB.
EOF
  exit 0
fi

ASPECT="${1:-}"
case "$ASPECT" in
  16x9|16x10|4x3) ;;
  *) die "укажите пропорции: 16x9, 16x10 или 4x3" ;;
esac

if [[ "${KALI_BOOT_TEST:-0}" != 1 && "$(id -u)" -ne 0 ]]; then
  die "запустите через sudo"
fi

THEME_DIR="$ROOT/boot/grub/themes/$THEME_ID"
SOURCE="$THEME_DIR/grub-$ASPECT.png"
[[ -f "$SOURCE" ]] || die "тема не установлена: нет $SOURCE"

install -m 0644 "$SOURCE" "$THEME_DIR/.desktop.png.tmp"
mv -f "$THEME_DIR/.desktop.png.tmp" "$THEME_DIR/desktop.png"

if [[ "${KALI_BOOT_SKIP_REBUILD:-0}" != 1 ]]; then
  command -v update-grub >/dev/null 2>&1 || die "команда update-grub не найдена"
  update-grub
fi

log "Фон GRUB переключён на $ASPECT. Перезагрузитесь, чтобы увидеть изменения."
