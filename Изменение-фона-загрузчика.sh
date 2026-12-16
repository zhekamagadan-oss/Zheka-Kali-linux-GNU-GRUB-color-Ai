#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

VERSION="2.9.9"
THEME_ID="kali-custom-wallpaper"
ROOT="${KALI_BOOT_ROOT:-}"
TEST_MODE="${KALI_BOOT_TEST:-0}"
ASPECT="16x9"
WITH_LOGIN=1
WITH_DESKTOP=1
REQUESTED_USER=""
KIT_COLOR=""   # --color slug|1-15; empty -> interactive question

usage() {
  cat <<'EOF'
Изменение фона загрузчика — единый фон Kali: GRUB → LUKS → GDM → блокировка и GNOME.
Также автоматически поддерживаются LightDM GTK и SDDM/Breeze.

Использование:
  sudo ./Изменение-фона-загрузчика.sh [--aspect 16x9|16x10|4x3] [--color ЦВЕТ] [--user ИМЯ] [--no-login] [--no-desktop]

Параметры:
  --aspect X    Вариант фона GRUB (по умолчанию: 16x9)
  --color ЦВЕТ  Цвет заставки, входа и рабочего стола (GRUB всегда чёрно-белый):
                red, orange, yellow, green, emerald, cyan, blue, violet,
                white, lime, amber, teal, indigo, magenta, pink —
                либо цифра 1..15. Без параметра спросит при запуске.
  --user ИМЯ    Пользователь для обоев/блокировки GNOME (по умолчанию: SUDO_USER)
  --no-login    Не менять экраны входа GDM, LightDM и SDDM
  --no-desktop  Не менять обои рабочего стола и экран блокировки GNOME
  -h, --help    Показать справку

Откат после установки:
  sudo kali-custom-wallpaper-uninstall
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --aspect)
      [[ $# -ge 2 ]] || { printf 'Для --aspect нужно значение.\n' >&2; exit 2; }
      ASPECT="$2"
      shift 2
      ;;
    --aspect=*)
      ASPECT="${1#*=}"
      shift
      ;;
    --user)
      [[ $# -ge 2 ]] || { printf 'Для --user нужно имя пользователя.\n' >&2; exit 2; }
      REQUESTED_USER="$2"
      shift 2
      ;;
    --user=*)
      REQUESTED_USER="${1#*=}"
      shift
      ;;
    --no-login)
      WITH_LOGIN=0
      shift
      ;;
    --no-desktop)
      WITH_DESKTOP=0
      shift
      ;;
    --color)
      [[ $# -ge 2 ]] || { printf 'Для --color нужно значение.\n' >&2; exit 2; }
      KIT_COLOR="$2"
      shift 2
      ;;
    --color=*)
      KIT_COLOR="${1#*=}"
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      printf 'Неизвестный параметр: %s\n' "$1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

case "$ASPECT" in
  16x9|16x10|4x3) ;;
  *) printf 'Недопустимые пропорции: %s (нужно 16x9, 16x10 или 4x3).\n' "$ASPECT" >&2; exit 2 ;;
esac

log()  { printf '\033[1;36m[kali-wallpaper]\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m  [+]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[kali-wallpaper] ВНИМАНИЕ:\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[kali-wallpaper] ОШИБКА:\033[0m %s\n' "$*" >&2; exit 1; }

on_error() {
  local code=$?
  printf '\n[kali-wallpaper] Установка прервана (строка %s, код %s).\n' "${BASH_LINENO[0]:-?}" "$code" >&2
  if [[ -x "$ROOT/usr/local/sbin/$THEME_ID-uninstall" && -f "$ROOT/var/lib/$THEME_ID/state.conf" ]]; then
    printf 'Исходные файлы сохранены в %s/var/lib/%s/backup\n' "$ROOT" "$THEME_ID" >&2
    printf 'Для отката выполните: sudo %s\n' "$THEME_ID-uninstall" >&2
  fi
  exit "$code"
}
trap on_error ERR

[[ "$TEST_MODE" == 1 || "$(id -u)" -eq 0 ]] || die "запустите установщик через sudo"

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ASSETS="$SCRIPT_DIR/assets"

printf '\033[1;36mИзменение фона загрузчика\033[0m (версия %s)\n' "$VERSION"

# --- Цвет комплекта: заставка, вход и рабочий стол (GRUB всегда чёрный с белым драконом) ---
KIT_SLUGS=(red orange yellow green emerald cyan blue violet white lime amber teal indigo magenta pink)
KIT_NAMES=(красный оранжевый жёлтый зелёный изумрудный голубой синий фиолетовый белый салатовый янтарный бирюзовый индиго пурпурный розовый)
kit_color_default="emerald"
if [[ -f "$ROOT/var/lib/$THEME_ID/state.conf" ]]; then
  kit_color_prev="$(sed -n 's/^KIT_COLOR=//p' "$ROOT/var/lib/$THEME_ID/state.conf" | head -n 1 || true)"
  case "$kit_color_prev" in
    red|orange|yellow|green|emerald|cyan|blue|violet|white|lime|amber|teal|indigo|magenta|pink) kit_color_default="$kit_color_prev" ;;
  esac
fi
kit_resolve_color() {
  case "$1" in
    1) printf 'red\n' ;;    2) printf 'orange\n' ;; 3) printf 'yellow\n' ;;
    4) printf 'green\n' ;;  5) printf 'emerald\n' ;; 6) printf 'cyan\n' ;;
    7) printf 'blue\n' ;;   8) printf 'violet\n' ;;  9) printf 'white\n' ;;
    10) printf 'lime\n' ;;    11) printf 'amber\n' ;;   12) printf 'teal\n' ;;
    13) printf 'indigo\n' ;;  14) printf 'magenta\n' ;; 15) printf 'pink\n' ;;
    red|orange|yellow|green|emerald|cyan|blue|violet|white|lime|amber|teal|indigo|magenta|pink) printf '%s\n' "$1" ;;
    *) return 1 ;;
  esac
}
if [[ -n "$KIT_COLOR" ]]; then
  KIT_COLOR="$(kit_resolve_color "$KIT_COLOR")" \
    || { printf 'Недопустимый цвет: %s (нужно 1..15 или slug)\n' "$KIT_COLOR" >&2; exit 2; }
else
  printf 'Цвет комплекта — заставка, вход и рабочий стол в одном оттенке:\n'
  for kit_i in "${!KIT_SLUGS[@]}"; do
    printf '  %d) %-11s' "$((kit_i + 1))" "${KIT_NAMES[$kit_i]}"
    if (( (kit_i + 1) % 3 == 0 )); then printf '\n'; fi
  done
  printf '\nЦвет по умолчанию: %s\nВыбор [%s]: ' "$kit_color_default" "$kit_color_default"
  kit_color_line=""
  read -r kit_color_line || kit_color_line=""
  kit_color_line="${kit_color_line//[[:space:]]/}"
  KIT_COLOR="$(kit_resolve_color "${kit_color_line:-$kit_color_default}")" \
    || { printf 'Недопустимый цвет: %s\n' "$kit_color_line" >&2; exit 2; }
fi
printf '[+] Цвет комплекта: %s\n' "$KIT_COLOR"

# GRUB-тема монохромная (чёрный фон + белый дракон, белый шрифт) для всех цветов.
A_GRUB="$ASSETS/grub"
if [[ "$KIT_COLOR" == "emerald" ]]; then
  A_PLY="$ASSETS/plymouth"
  A_GNOME="$ASSETS/gnome"
else
  A_PLY="$ASSETS/colors/$KIT_COLOR/plymouth"
  A_GNOME="$ASSETS/colors/$KIT_COLOR/gnome"
fi

PLYMOUTH_DIR="$A_PLY"
[[ -f "$A_GRUB/grub-$ASPECT.png" ]] || die "повреждён комплект: нет $A_GRUB/grub-$ASPECT.png"
[[ -f "$PLYMOUTH_DIR/$THEME_ID.script" ]] || die "повреждён комплект: нет скрипта Plymouth ($PLYMOUTH_DIR)"
[[ -f "$ASSETS/plymouth/SHA256SUMS" ]] || die "повреждён комплект: нет SHA256SUMS в $ASSETS/plymouth"
command -v sha256sum >/dev/null 2>&1 || die "не найдена команда sha256sum"
(cd "$ASSETS/plymouth" && sha256sum --quiet --check SHA256SUMS) \
  || die "ресурсы Plymouth не прошли проверку SHA-256; скачайте/распакуйте архив заново"
[[ -f "$ASSETS/SHA256SUMS" ]] || die "повреждён комплект: нет assets/SHA256SUMS"
(cd "$ASSETS" && sha256sum --quiet --check SHA256SUMS) \
  || die "ресурсы GRUB/GNOME/цветовые варианты не прошли проверку SHA-256; скачайте/распакуйте архив заново"
for plymouth_asset in dragon-00.png white-dragon.png darkness.png dragon-aura.png background-clean.png; do
  [[ -f "$PLYMOUTH_DIR/$plymouth_asset" ]] || die "повреждён комплект: нет $PLYMOUTH_DIR/$plymouth_asset"
done
[[ -f "$SCRIPT_DIR/lib/ini_set.py" ]] || die "повреждён комплект: нет lib/ini_set.py"

# Системный мини-комплект: приложение «Изменить загрузчик» запускает
# установщик отсюда, даже если папка загрузки удалена.
KIT_SYS_DIR="$ROOT/usr/local/share/$THEME_ID-kit"
if [[ "$(readlink -f "$SCRIPT_DIR" 2>/dev/null)" != "$(readlink -f "$KIT_SYS_DIR" 2>/dev/null)" ]]; then
  log "Обновление системного комплекта для приложения..."
  rm -rf -- "$KIT_SYS_DIR"
  install -d -m 0755 "$KIT_SYS_DIR"
  cp -a "$SCRIPT_DIR/assets" "$SCRIPT_DIR/lib" "$SCRIPT_DIR/tools" "$KIT_SYS_DIR/"
  for kit_f in Изменение-фона-загрузчика.sh set-grub-aspect.sh uninstall.sh uninstall-installed.sh VERSION; do
    cp -a "$SCRIPT_DIR/$kit_f" "$KIT_SYS_DIR/$kit_f"
  done
  if [[ -z "$ROOT" ]]; then
    chown -R 0:0 "$KIT_SYS_DIR"
  fi
fi
[[ -f "$SCRIPT_DIR/lib/ini_restore.py" ]] || die "повреждён комплект: нет lib/ini_restore.py"
[[ -f "$SCRIPT_DIR/lib/gnome_dconf.py" ]] || die "повреждён комплект: нет lib/gnome_dconf.py"
[[ -f "$A_GNOME/gnome-desktop.jpg" ]] || die "повреждён комплект: нет фона GNOME ($A_GNOME)"
[[ -f "$A_GNOME/login-blurred.jpg" ]] || die "повреждён комплект: нет фона GDM ($A_GNOME)"

if [[ "$TEST_MODE" != 1 ]]; then
  OS_ID="$(sed -n 's/^ID=//p' "$ROOT/etc/os-release" 2>/dev/null | tr -d '\"' | head -n 1 || true)"
  [[ "$OS_ID" == "kali" ]] || die "этот комплект предназначен для установленной Kali Linux (обнаружено: ${OS_ID:-неизвестно})"

  if [[ -d "$ROOT/run/live/medium" ]] || grep -Eqs '(^|[[:space:]])boot=live([[:space:]]|$)' "$ROOT/proc/cmdline" 2>/dev/null; then
    die "обнаружена Live-сессия. Установите тему в установленную систему; для Live USB нужно пересобирать ISO"
  fi
fi

[[ -d "$ROOT/boot/grub" ]] || die "не найден /boot/grub. Поддерживается стандартный загрузчик Kali — GRUB (не systemd-boot)"
command -v update-grub >/dev/null 2>&1 || die "не найдена команда update-grub"

STATE_DIR="$ROOT/var/lib/$THEME_ID"
BACKUP_DIR="$STATE_DIR/backup"
STATE_FILE="$STATE_DIR/state.conf"
GNOME_DCONF_BACKUP="$STATE_DIR/gnome-dconf-backup.json"
GRUB_THEME_DIR="$ROOT/boot/grub/themes/$THEME_ID"
PLYMOUTH_THEME_DIR="$ROOT/usr/share/plymouth/themes/$THEME_ID"
LOGIN_DIR="$ROOT/usr/share/backgrounds/$THEME_ID"
SDDM_THEME_DIR="$ROOT/usr/share/sddm/themes/$THEME_ID"
PERSISTENT_LIB_DIR="$ROOT/usr/local/lib/$THEME_ID"
PERSISTENT_GNOME_HELPER="$PERSISTENT_LIB_DIR/gnome_dconf.py"

# 'zz-' sorts AFTER Kali's kali-themes.cfg / kde_settings.conf; '99-' would not.
GRUB_DROPIN="$ROOT/etc/default/grub.d/zz-$THEME_ID.cfg"
PLYMOUTH_CONF="$ROOT/etc/plymouth/plymouthd.conf"
LIGHTDM_MAIN_CONF="$ROOT/etc/lightdm/lightdm-gtk-greeter.conf"
# Kept only to migrate version 1 installations: LightDM reads the main file
# AFTER /etc/lightdm/lightdm-gtk-greeter.conf.d/*.conf, so the main file wins.
LIGHTDM_DROPIN="$ROOT/etc/lightdm/lightdm-gtk-greeter.conf.d/00-$THEME_ID.conf"
SDDM_DROPIN="$ROOT/etc/sddm.conf.d/zz-$THEME_ID.conf"

# Current Kali GNOME Shell contains a Kali-specific patch which loads this path
# for the GDM greeter.  Only this small symlink is diverted, never Shell itself.
GDM_LOGIN_REL="/usr/share/desktop-base/kali-theme/login/background-blurred"
GDM_DIVERTED_REL="$GDM_LOGIN_REL.kali-original"
GDM_LOGIN_PATH="$ROOT$GDM_LOGIN_REL"
GDM_DIVERTED_PATH="$ROOT$GDM_DIVERTED_REL"

GNOME_SHELL_INSTALLED=0
GDM_INSTALLED=0
CONFIGURE_GDM=0
CONFIGURE_GNOME=0
[[ -x "$ROOT/usr/bin/gnome-shell" ]] && GNOME_SHELL_INSTALLED=1
if [[ -x "$ROOT/usr/sbin/gdm3" || -x "$ROOT/usr/bin/gdm3" ]]; then
  GDM_INSTALLED=1
fi

if [[ "$WITH_DESKTOP" == 1 && "$GNOME_SHELL_INSTALLED" == 1 ]]; then
  CONFIGURE_GNOME=1
fi

if [[ "$WITH_LOGIN" == 1 && "$GDM_INSTALLED" == 1 ]]; then
  kali_patch_found=0
  shopt -s nullglob
  gdm_patch_candidates=(
    "$ROOT"/usr/lib/gnome-shell/libshell-*.so
    "$ROOT/usr/libexec/gnome-shell-perf-helper"
    "$ROOT/usr/share/gnome-shell/js/ui/screenShield.js"
  )
  shopt -u nullglob
  for candidate in "${gdm_patch_candidates[@]}"; do
    if [[ -f "$candidate" ]] && grep -a -q -F "$GDM_LOGIN_REL" "$candidate" 2>/dev/null; then
      kali_patch_found=1
      break
    fi
  done

  if [[ "$kali_patch_found" == 1 ]]; then
    existing_gdm_diversion=""
    if command -v dpkg-divert >/dev/null 2>&1; then
      divert_probe=(dpkg-divert)
      if [[ -n "$ROOT" ]]; then
        divert_probe+=(--root "$ROOT")
      fi
      existing_gdm_diversion="$("${divert_probe[@]}" --listpackage "$GDM_LOGIN_REL" 2>/dev/null || true)"
    fi
    if [[ -e "$GDM_LOGIN_PATH" || -L "$GDM_LOGIN_PATH" || -e "$GDM_DIVERTED_PATH" || -L "$GDM_DIVERTED_PATH" || -n "$existing_gdm_diversion" ]]; then
      CONFIGURE_GDM=1
    else
      warn "GDM: найден Kali-патч GNOME Shell, но отсутствует $GDM_LOGIN_REL (пакет kali-themes-common). Фон GDM не изменён."
    fi
  else
    warn "GDM обнаружен, но Kali-патч фона входа в GNOME Shell не найден. Системные ресурсы GNOME не изменялись."
  fi
fi

TARGET_USER=""
TARGET_UID=""
TARGET_HOME=""
GNOME_HAS_LIVE_BUS=0

if [[ "$CONFIGURE_GNOME" == 1 ]]; then
  command -v getent >/dev/null 2>&1 || die "не найдена команда getent"
  if [[ -z "$REQUESTED_USER" ]]; then
    if [[ "$TEST_MODE" == 1 ]]; then
      REQUESTED_USER="$(id -un)"
    elif [[ -n "${SUDO_USER:-}" && "${SUDO_USER:-}" != root ]]; then
      REQUESTED_USER="$SUDO_USER"
    elif [[ -n "${PKEXEC_UID:-}" && "${PKEXEC_UID:-}" != 0 ]]; then
      REQUESTED_USER="$(getent passwd "$PKEXEC_UID" | cut -d: -f1 || true)"
    fi
  fi
  [[ -n "$REQUESTED_USER" && "$REQUESTED_USER" != root ]] \
    || die "не удалось определить пользователя GNOME. Запустите через sudo из своей сессии или укажите --user ИМЯ"

  passwd_entry="$(getent passwd "$REQUESTED_USER" || true)"
  [[ -n "$passwd_entry" ]] || die "пользователь не найден: $REQUESTED_USER"
  IFS=: read -r TARGET_USER _ TARGET_UID _ _ TARGET_HOME _ <<< "$passwd_entry"
  if [[ "$TEST_MODE" == 1 && -n "${KALI_BOOT_TEST_HOME:-}" ]]; then
    TARGET_HOME="$KALI_BOOT_TEST_HOME"
  fi
  [[ "$TARGET_UID" =~ ^[0-9]+$ && "$TARGET_UID" -ne 0 ]] || die "некорректный UID пользователя $TARGET_USER"
  [[ "$TARGET_HOME" == /* && -d "$TARGET_HOME" ]] || die "домашний каталог пользователя не найден: $TARGET_HOME"

  if [[ -f "$STATE_FILE" ]]; then
    existing_gnome_user="$(
      # shellcheck disable=SC1090
      (set +u; source "$STATE_FILE"; printf '%s' "${GNOME_USER:-}")
    )"
    if [[ -n "$existing_gnome_user" && "$existing_gnome_user" != "$TARGET_USER" ]] \
      && grep -q '^GNOME_DCONF_BACKED_UP=1$' "$STATE_FILE"; then
      die "обои GNOME уже настроены для пользователя '$existing_gnome_user'. Используйте --user $existing_gnome_user или сначала выполните полный откат"
    fi
  fi

  if [[ "$TEST_MODE" == 1 ]]; then
    [[ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ]] || GNOME_HAS_LIVE_BUS=1
  else
    user_bus="/run/user/$TARGET_UID/bus"
    if [[ -S "$user_bus" && "$(stat -c '%u' "$user_bus" 2>/dev/null || true)" == "$TARGET_UID" ]]; then
      GNOME_HAS_LIVE_BUS=1
    fi
  fi
elif [[ -n "$REQUESTED_USER" ]]; then
  warn "--user $REQUESTED_USER проигнорирован: настройки рабочего стола GNOME отключены или GNOME Shell не установлен"
fi

run_as_desktop_user() {
  if [[ "$TEST_MODE" == 1 ]]; then
    HOME="$TARGET_HOME" USER="$TARGET_USER" LOGNAME="$TARGET_USER" "$@"
    return
  fi

  local -a clean_env=(
    env
    -u XDG_CONFIG_HOME -u XDG_DATA_HOME -u XDG_DATA_DIRS
    -u XDG_RUNTIME_DIR -u DBUS_SESSION_BUS_ADDRESS
    -u GSETTINGS_BACKEND -u GSETTINGS_SCHEMA_DIR -u GIO_MODULE_DIR
    -u DCONF_PROFILE -u LD_LIBRARY_PATH
    "HOME=$TARGET_HOME" "USER=$TARGET_USER" "LOGNAME=$TARGET_USER"
    "PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
  )
  if [[ "$GNOME_HAS_LIVE_BUS" == 1 ]]; then
    runuser -u "$TARGET_USER" -- "${clean_env[@]}" \
      "XDG_RUNTIME_DIR=/run/user/$TARGET_UID" \
      "DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$TARGET_UID/bus" "$@"
  else
    runuser -u "$TARGET_USER" -- "${clean_env[@]}" dbus-run-session -- "$@"
  fi
}

# Install only missing runtime packages. No bootloader reinstallation is done.
if [[ "$TEST_MODE" != 1 ]]; then
  packages=()
  command -v python3 >/dev/null 2>&1 || packages+=(python3)
  if command -v python3 >/dev/null 2>&1 \
     && ! python3 -c 'import gi; gi.require_version("Gtk", "3.0")' >/dev/null 2>&1; then
    packages+=(python3-gi gir1.2-gtk-3.0)
  fi

  if ! command -v plymouthd >/dev/null 2>&1 || ! command -v plymouth-set-default-theme >/dev/null 2>&1; then
    packages+=(plymouth plymouth-label)
  else
    detected_plugin_dir="$(plymouth --get-splash-plugin-path 2>/dev/null || true)"
    if [[ -z "$detected_plugin_dir" || ! -f "$detected_plugin_dir/label-pango.so" ]]; then
      packages+=(plymouth-label)
    fi
  fi

  if ! command -v update-initramfs >/dev/null 2>&1 && ! command -v dracut >/dev/null 2>&1; then
    packages+=(initramfs-tools)
  fi
  if [[ "$CONFIGURE_GNOME" == 1 ]]; then
    command -v gsettings >/dev/null 2>&1 || packages+=(libglib2.0-bin)
    command -v dconf >/dev/null 2>&1 || packages+=(dconf-cli)
    command -v runuser >/dev/null 2>&1 || packages+=(util-linux)
    if [[ "$GNOME_HAS_LIVE_BUS" == 0 ]]; then
      command -v dbus-run-session >/dev/null 2>&1 || packages+=(dbus-bin)
    fi
  fi
  if [[ "$CONFIGURE_GDM" == 1 ]]; then
    command -v dpkg-divert >/dev/null 2>&1 || packages+=(dpkg)
  fi

  if [[ ${#packages[@]} -gt 0 ]]; then
    mapfile -t packages < <(printf '%s\n' "${packages[@]}" | sort -u)
    log "Установка недостающих пакетов: ${packages[*]}"
    apt-get update
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "${packages[@]}"
  fi
fi

command -v python3 >/dev/null 2>&1 || die "нужен python3"
command -v plymouth-set-default-theme >/dev/null 2>&1 || die "не найден plymouth-set-default-theme"
PLUGIN_DIR="$(plymouth --get-splash-plugin-path 2>/dev/null || true)"
[[ -n "$PLUGIN_DIR" && -f "$PLUGIN_DIR/script.so" ]] || die "не найден модуль Plymouth script.so"
[[ -f "$PLUGIN_DIR/label-pango.so" ]] || die "не найден Plymouth label-pango.so (пакет plymouth-label) — он нужен для запроса пароля LUKS"

DPKG_DIVERT=(dpkg-divert)
if [[ -n "$ROOT" ]]; then
  DPKG_DIVERT+=(--root "$ROOT")
fi

if [[ "$CONFIGURE_GDM" == 1 ]]; then
  command -v dpkg-divert >/dev/null 2>&1 || die "не найдена команда dpkg-divert"
  diversion_owner="$("${DPKG_DIVERT[@]}" --listpackage "$GDM_LOGIN_REL" 2>/dev/null || true)"
  diversion_target="$("${DPKG_DIVERT[@]}" --truename "$GDM_LOGIN_REL" 2>/dev/null || true)"
  if [[ -n "$diversion_owner" ]]; then
    [[ "$diversion_owner" == "$THEME_ID" && "$diversion_target" == "$GDM_DIVERTED_REL" ]] \
      || die "$GDM_LOGIN_REL уже отведён другой темой/пакетом ($diversion_owner → $diversion_target). Чужая настройка не изменена."
  fi
fi

if [[ "$CONFIGURE_GNOME" == 1 ]]; then
  command -v gsettings >/dev/null 2>&1 || die "не найден gsettings"
  command -v dconf >/dev/null 2>&1 || die "не найден dconf (пакет dconf-cli)"
  if [[ "$TEST_MODE" != 1 ]]; then
    command -v runuser >/dev/null 2>&1 || die "не найден runuser (пакет util-linux)"
    if [[ "$GNOME_HAS_LIVE_BUS" == 0 ]]; then
      command -v dbus-run-session >/dev/null 2>&1 || die "не найден dbus-run-session"
    fi
  fi
  log "Проверка настроек GNOME пользователя $TARGET_USER..."
  run_as_desktop_user python3 "$SCRIPT_DIR/lib/gnome_dconf.py" check
fi

FIRST_INSTALL=0
if [[ ! -f "$STATE_FILE" ]]; then
  FIRST_INSTALL=1
  install -d -m 0700 "$BACKUP_DIR"
  previous_theme="$(plymouth-set-default-theme 2>/dev/null || true)"
  {
    printf 'STATE_VERSION=2\n'
    printf 'PREV_PLYMOUTH_THEME=%q\n' "$previous_theme"
  } > "$STATE_FILE"
  chmod 0600 "$STATE_FILE"
  if [[ -f "$ROOT/boot/grub/grub.cfg" ]]; then
    cp -a "$ROOT/boot/grub/grub.cfg" "$BACKUP_DIR/grub.cfg.reference"
  fi
fi

state_set() {
  local key="$1" value="$2" tmp
  [[ "$key" =~ ^[A-Z0-9_]+$ ]] || die "недопустимый ключ состояния: $key"
  tmp="$(mktemp "$STATE_DIR/.state.XXXXXX")"
  {
    grep -v "^${key}=" "$STATE_FILE" || true
    printf '%s=%q\n' "$key" "$value"
  } > "$tmp"
  chmod 0600 "$tmp"
  mv -f "$tmp" "$STATE_FILE"
}

backup_once() {
  local key="$1" path="$2" source="${3:-$2}"
  local rel_path="${path#"$ROOT"}"
  local destination="$BACKUP_DIR$rel_path"
  if grep -q "^${key}_BACKED_UP=1$" "$STATE_FILE"; then
    return 0
  fi

  local existed=0
  if [[ -e "$source" || -L "$source" ]]; then
    [[ ! -d "$source" || -L "$source" ]] || die "ожидался файл, но найден каталог: $source"
    mkdir -p -- "$(dirname -- "$destination")"
    cp -a -- "$source" "$destination"
    existed=1
  fi
  {
    printf '%s_EXISTS=%s\n' "$key" "$existed"
    printf '%s_BACKED_UP=1\n' "$key"
  } >> "$STATE_FILE"
}

rebuild_initramfs() {
  if command -v update-initramfs >/dev/null 2>&1; then
    update-initramfs -u -k all
  elif command -v dracut >/dev/null 2>&1; then
    dracut --regenerate-all --force
  else
    die "не найден update-initramfs или dracut"
  fi
}

state_set STATE_VERSION 2
state_set PACKAGE_VERSION "$VERSION"
state_set KIT_COLOR "$KIT_COLOR"
chmod 0644 "$STATE_FILE" 2>/dev/null || true

# Rollback and aspect-switch helpers remain available even if this folder is deleted.
install -D -m 0755 "$SCRIPT_DIR/uninstall-installed.sh" "$ROOT/usr/local/sbin/$THEME_ID-uninstall"
install -D -m 0755 "$SCRIPT_DIR/set-grub-aspect.sh" "$ROOT/usr/local/sbin/$THEME_ID-grub-aspect"
install -D -m 0755 "$SCRIPT_DIR/tools/grub-label-editor.py" "$ROOT/usr/local/bin/kali-grub-label-editor"
install -D -m 0644 "$SCRIPT_DIR/assets/app/kali-grub-label-editor.desktop" "$ROOT/usr/share/applications/kali-grub-label-editor.desktop"
install -D -m 0755 "$SCRIPT_DIR/tools/kit-color-picker.py" "$ROOT/usr/local/bin/kali-kit-colors"
install -D -m 0644 "$SCRIPT_DIR/assets/app/kali-kit-colors.desktop" "$ROOT/usr/share/applications/kali-kit-colors.desktop"
install -d -m 0755 "$PERSISTENT_LIB_DIR"
install -m 0755 "$SCRIPT_DIR/lib/gnome_dconf.py" "$PERSISTENT_GNOME_HELPER"
install -m 0755 "$SCRIPT_DIR/lib/ini_restore.py" "$PERSISTENT_LIB_DIR/ini_restore.py"

# Save the first GNOME state before changing any wallpaper key. The JSON stays
# root-only; the user helper receives it through stdout/stdin when needed.
if [[ "$CONFIGURE_GNOME" == 1 ]]; then
  state_set GNOME_USER "$TARGET_USER"
  state_set GNOME_UID "$TARGET_UID"
  state_set GNOME_HOME "$TARGET_HOME"
  if ! grep -q '^GNOME_DCONF_BACKED_UP=1$' "$STATE_FILE"; then
    gnome_backup_tmp="$(mktemp "$STATE_DIR/.gnome-dconf.XXXXXX")"
    chmod 0600 "$gnome_backup_tmp"
    if ! run_as_desktop_user python3 "$PERSISTENT_GNOME_HELPER" backup > "$gnome_backup_tmp"; then
      rm -f -- "$gnome_backup_tmp"
      die "не удалось сохранить исходные настройки GNOME"
    fi
    mv -f "$gnome_backup_tmp" "$GNOME_DCONF_BACKUP"
    state_set GNOME_DCONF_BACKED_UP 1
  fi
fi

log "Установка темы GRUB ($ASPECT)..."
backup_once GRUB "$GRUB_DROPIN"
install -d -m 0755 "$GRUB_THEME_DIR"
install -m 0644 "$A_GRUB/"*.png "$A_GRUB/theme.txt" "$GRUB_THEME_DIR/"
install -m 0644 "$A_GRUB/grub-$ASPECT.png" "$GRUB_THEME_DIR/desktop.png"
install -d -m 0755 "$(dirname -- "$GRUB_DROPIN")"
grub_tmp="$(mktemp "$(dirname -- "$GRUB_DROPIN")/.${THEME_ID}.XXXXXX")"
cat > "$grub_tmp" <<EOF
# Managed by $THEME_ID. Kali's earlier kali-themes.cfg is intentionally overridden here.
GRUB_THEME="/boot/grub/themes/$THEME_ID/theme.txt"
# Also set GRUB_BACKGROUND to prevent a one-frame flash of Kali's default background.
GRUB_BACKGROUND="/boot/grub/themes/$THEME_ID/desktop.png"
GRUB_TERMINAL_OUTPUT="gfxterm"

case " \${GRUB_CMDLINE_LINUX_DEFAULT-} " in
  *" quiet "*) ;;
  *) GRUB_CMDLINE_LINUX_DEFAULT="\${GRUB_CMDLINE_LINUX_DEFAULT-} quiet" ;;
esac
case " \${GRUB_CMDLINE_LINUX_DEFAULT-} " in
  *" splash "*) ;;
  *) GRUB_CMDLINE_LINUX_DEFAULT="\${GRUB_CMDLINE_LINUX_DEFAULT-} splash" ;;
esac
GRUB_CMDLINE_LINUX_DEFAULT="\${GRUB_CMDLINE_LINUX_DEFAULT# }"
EOF
chmod 0644 "$grub_tmp"
mv -f "$grub_tmp" "$GRUB_DROPIN"
ok "GRUB: $GRUB_THEME_DIR"

log "Установка темы Plymouth (включая запрос пароля LUKS)..."
backup_once PLYMOUTH_CONF "$PLYMOUTH_CONF"
# Stage the complete theme first. background.png ships too: the quit hand-off
# shows it as the static frame (real photo, dragon present, not lit).
install -d -m 0755 "$ROOT/usr/share/plymouth/themes"
plymouth_stage="$(mktemp -d "$ROOT/usr/share/plymouth/themes/.${THEME_ID}.XXXXXX")"
install -m 0644 \
  "$PLYMOUTH_DIR/$THEME_ID.plymouth" \
  "$PLYMOUTH_DIR/$THEME_ID.script" \
  "$PLYMOUTH_DIR/background-clean.png" \
  "$PLYMOUTH_DIR/background.png" \
  "$PLYMOUTH_DIR/dragon-aura.png" \
  "$PLYMOUTH_DIR/dragon-00.png" \
  "$PLYMOUTH_DIR/white-dragon.png" \
  "$PLYMOUTH_DIR/darkness.png" \
  "$PLYMOUTH_DIR"/password-*.png \
  "$PLYMOUTH_DIR/preview.png" \
  "$plymouth_stage/"
chmod 0755 "$plymouth_stage"
if [[ -L "$PLYMOUTH_THEME_DIR" || ( -e "$PLYMOUTH_THEME_DIR" && ! -d "$PLYMOUTH_THEME_DIR" ) ]]; then
  die "не перезаписываю нестандартный путь темы Plymouth: $PLYMOUTH_THEME_DIR"
fi
if [[ -d "$PLYMOUTH_THEME_DIR" ]]; then
  rm -rf -- "$PLYMOUTH_THEME_DIR"
fi
mv "$plymouth_stage" "$PLYMOUTH_THEME_DIR"
cmp "$PLYMOUTH_DIR/$THEME_ID.script" "$PLYMOUTH_THEME_DIR/$THEME_ID.script" >/dev/null
python3 "$SCRIPT_DIR/lib/ini_set.py" "$PLYMOUTH_CONF" Daemon Theme "$THEME_ID" ShowDelay 0
state_set PLYMOUTH_INSTALLED_SHA256 "$(sha256sum "$PLYMOUTH_CONF" | cut -d' ' -f1)"
selected_theme="$(plymouth-set-default-theme 2>/dev/null || true)"
[[ "$selected_theme" == "$THEME_ID" ]] || die "Plymouth не переключился на $THEME_ID (сейчас: ${selected_theme:-неизвестно})"
ok "Plymouth: $PLYMOUTH_THEME_DIR"

if [[ "$CONFIGURE_GDM" == 1 ]]; then
  log "Настройка экрана входа GDM штатным механизмом Kali..."
  diversion_owner="$("${DPKG_DIVERT[@]}" --listpackage "$GDM_LOGIN_REL" 2>/dev/null || true)"
  if [[ "$diversion_owner" == "$THEME_ID" ]]; then
    backup_once GDM_LOGIN "$GDM_LOGIN_PATH" "$GDM_DIVERTED_PATH"
  else
    backup_once GDM_LOGIN "$GDM_LOGIN_PATH"
  fi
  "${DPKG_DIVERT[@]}" --package "$THEME_ID" --divert "$GDM_DIVERTED_REL" \
    --rename --add "$GDM_LOGIN_REL"
  state_set GDM_DIVERSION_ACTIVE 1
  gdm_tmp="$(mktemp "$(dirname -- "$GDM_LOGIN_PATH")/.background-blurred.XXXXXX")"
  install -m 0644 "$A_GNOME/login-blurred.jpg" "$gdm_tmp"
  mv -f "$gdm_tmp" "$GDM_LOGIN_PATH"
  cmp "$A_GNOME/login-blurred.jpg" "$GDM_LOGIN_PATH" >/dev/null
  state_set GDM_INSTALLED_SHA256 "$(sha256sum "$GDM_LOGIN_PATH" | cut -d' ' -f1)"
  ok "GDM: $GDM_LOGIN_REL (пакетная ссылка сохранена через dpkg-divert)"
fi

if [[ "$WITH_LOGIN" == 1 ]]; then
  if [[ -x "$ROOT/usr/sbin/lightdm-gtk-greeter" ]]; then
    log "Настройка экрана входа LightDM GTK..."
    backup_once LIGHTDM_MAIN "$LIGHTDM_MAIN_CONF"
    # Version 1 used a drop-in here. Restore whatever that drop-in replaced,
    # then let the higher-priority main config carry our two managed keys.
    if grep -q '^LIGHTDM_BACKED_UP=1$' "$STATE_FILE" \
      && ! grep -q '^LIGHTDM_DROPIN_MIGRATED=1$' "$STATE_FILE"; then
      if grep -q '^LIGHTDM_EXISTS=1$' "$STATE_FILE"; then
        saved_lightdm_dropin="$BACKUP_DIR${LIGHTDM_DROPIN#"$ROOT"}"
        [[ -e "$saved_lightdm_dropin" || -L "$saved_lightdm_dropin" ]] \
          || die "нет резервной копии drop-in LightDM из версии 1"
        rm -f -- "$LIGHTDM_DROPIN"
        mkdir -p -- "$(dirname -- "$LIGHTDM_DROPIN")"
        cp -a -- "$saved_lightdm_dropin" "$LIGHTDM_DROPIN"
      else
        rm -f -- "$LIGHTDM_DROPIN"
      fi
      state_set LIGHTDM_DROPIN_MIGRATED 1
    fi
    install -d -m 0755 "$LOGIN_DIR"
    install -m 0644 "$PLYMOUTH_DIR/background.png" "$LOGIN_DIR/login.png"
    python3 "$SCRIPT_DIR/lib/ini_set.py" "$LIGHTDM_MAIN_CONF" greeter \
      background "/usr/share/backgrounds/$THEME_ID/login.png" \
      user-background false
    state_set LIGHTDM_MAIN_INSTALLED_SHA256 "$(sha256sum "$LIGHTDM_MAIN_CONF" | cut -d' ' -f1)"
    ok "LightDM: $LIGHTDM_MAIN_CONF"
  fi

  if [[ -x "$ROOT/usr/bin/sddm" || -x "$ROOT/usr/sbin/sddm" ]]; then
    current_sddm_theme="$(python3 - "$ROOT" "$THEME_ID" <<'PY'
from pathlib import Path
import configparser
import sys

root = Path(sys.argv[1]) if sys.argv[1] else Path("/")
theme_id = sys.argv[2]
files = []
for folder in ("usr/lib/sddm/sddm.conf.d", "usr/share/sddm/sddm.conf.d"):
    directory = root / folder
    if directory.is_dir():
        files.extend(sorted(directory.glob("*.conf")))
main_conf = root / "etc/sddm.conf"
if main_conf.is_file():
    files.append(main_conf)
etc_dropins = root / "etc/sddm.conf.d"
if etc_dropins.is_dir():
    files.extend(sorted(etc_dropins.glob("*.conf")))

current = ""
for file in files:
    parser = configparser.ConfigParser(interpolation=None, strict=False)
    parser.optionxform = str
    try:
        parser.read(file, encoding="utf-8")
    except (OSError, configparser.Error, UnicodeError):
        continue
    if parser.has_option("Theme", "Current"):
        value = parser.get("Theme", "Current").split("#", 1)[0].split(";", 1)[0].strip()
        if value:
            current = value
print(current or "breeze")
PY
)"

    base_sddm_theme=""
    if [[ "$current_sddm_theme" == "breeze" ]]; then
      base_sddm_theme="breeze"
    elif [[ "$current_sddm_theme" == "$THEME_ID" && -f "$SDDM_DROPIN" ]]; then
      base_sddm_theme="breeze"
    fi

    if [[ -n "$base_sddm_theme" && -d "$ROOT/usr/share/sddm/themes/$base_sddm_theme" ]]; then
      log "Настройка экрана входа SDDM/Breeze..."
      backup_once SDDM "$SDDM_DROPIN"
      install -d -m 0755 "$LOGIN_DIR"
      install -m 0644 "$PLYMOUTH_DIR/background.png" "$LOGIN_DIR/login.png"
      sddm_stage="$(mktemp -d "$ROOT/usr/share/sddm/themes/.${THEME_ID}.XXXXXX")"
      cp -a "$ROOT/usr/share/sddm/themes/$base_sddm_theme/." "$sddm_stage/"
      python3 "$SCRIPT_DIR/lib/ini_set.py" "$sddm_stage/theme.conf.user" General \
        type image \
        background "/usr/share/backgrounds/$THEME_ID/login.png"
      chmod 0755 "$sddm_stage"
      if [[ -d "$SDDM_THEME_DIR" ]]; then
        rm -rf -- "$SDDM_THEME_DIR"
      fi
      mv "$sddm_stage" "$SDDM_THEME_DIR"
      python3 "$SCRIPT_DIR/lib/ini_set.py" "$SDDM_DROPIN" Theme Current "$THEME_ID"
      ok "SDDM: $SDDM_THEME_DIR"
    else
      warn "SDDM использует тему '${current_sddm_theme}', а не Breeze — её конфигурация не изменена"
    fi
  fi
else
  log "Экраны входа пропущены (--no-login)."
fi

if [[ "$CONFIGURE_GNOME" == 1 ]]; then
  log "Установка обоев и экрана блокировки GNOME для $TARGET_USER..."
  install -d -m 0755 "$LOGIN_DIR"
  gnome_tmp="$(mktemp "$LOGIN_DIR/.gnome-desktop.XXXXXX")"
  install -m 0644 "$A_GNOME/gnome-desktop.jpg" "$gnome_tmp"
  mv -f "$gnome_tmp" "$LOGIN_DIR/gnome-desktop.jpg"
  gnome_uri="file:///usr/share/backgrounds/$THEME_ID/gnome-desktop.jpg"
  run_as_desktop_user python3 "$PERSISTENT_GNOME_HELPER" apply --uri "$gnome_uri"
  state_set GNOME_CONFIGURED 1
  if [[ "$GNOME_HAS_LIVE_BUS" == 1 ]]; then
    ok "GNOME: светлый/тёмный фон, масштабирование и блокировка применены для $TARGET_USER"
  else
    ok "GNOME: настройки сохранены для $TARGET_USER и применятся при следующем входе в сеанс"
  fi
elif [[ "$WITH_DESKTOP" == 0 ]]; then
  log "Обои рабочего стола и блокировка GNOME пропущены (--no-desktop)."
fi

log "Пересборка конфигурации GRUB..."
update-grub
[[ -f "$ROOT/boot/grub/grub.cfg" ]] || die "после update-grub не найден /boot/grub/grub.cfg"
grep -q "themes/$THEME_ID/theme.txt" "$ROOT/boot/grub/grub.cfg" || die "тема не попала в grub.cfg; проверьте вывод update-grub"
grep -q "themes/$THEME_ID/desktop.png" "$ROOT/boot/grub/grub.cfg" || die "фон не попал в grub.cfg; проверьте вывод update-grub"

log "Пересборка initramfs для всех ядер (может занять несколько минут)..."
rebuild_initramfs

if [[ "$TEST_MODE" != 1 ]] && command -v lsinitramfs >/dev/null 2>&1; then
  latest_initrd="$(find "$ROOT/boot" -maxdepth 1 -type f -name 'initrd.img-*' -printf '%T@ %p\n' 2>/dev/null | sort -nr | head -n 1 | cut -d' ' -f2- || true)"
  if [[ -n "$latest_initrd" ]]; then
    initrd_listing="$(lsinitramfs "$latest_initrd")"
    grep -q "usr/share/plymouth/themes/$THEME_ID/$THEME_ID.script$" <<< "$initrd_listing" \
      || die "скрипт темы не найден внутри $latest_initrd"
    grep -q "usr/share/plymouth/themes/$THEME_ID/background-clean.png$" <<< "$initrd_listing" \
      || die "очищенный фон не найден внутри $latest_initrd"
    grep -q "usr/share/plymouth/themes/$THEME_ID/background.png$" <<< "$initrd_listing" \
      || die "статичный фон для выхода не найден внутри $latest_initrd"
    grep -q "usr/share/plymouth/themes/$THEME_ID/dragon-00.png$" <<< "$initrd_listing" \
      || die "кадр настоящего дракона не найден внутри $latest_initrd"
    grep -q "usr/share/plymouth/themes/$THEME_ID/white-dragon.png$" <<< "$initrd_listing" \
      || die "белый дракон (старт анимации) не найден внутри $latest_initrd"
    grep -q "usr/share/plymouth/themes/$THEME_ID/darkness.png$" <<< "$initrd_listing" \
      || die "слой темноты не найден внутри $latest_initrd"
    ok "Тема и ресурсы анимации включены в initramfs: $latest_initrd"
  fi
fi

printf '\n\033[1;32mГотово (версия %s).\033[0m Автоматической перезагрузки нет — перезагрузитесь сами, когда будет удобно.\n' "$VERSION"
printf 'Пропорции GRUB при необходимости: sudo %s {16x9|16x10|4x3}\n' "$THEME_ID-grub-aspect"
printf 'Полный откат: \033[1msudo %s\033[0m\n' "$THEME_ID-uninstall"
printf 'Резервная копия исходных настроек: %s\n' "$BACKUP_DIR"
if [[ "$FIRST_INSTALL" == 0 ]]; then
  printf 'Повторная установка завершена; сохранена самая первая (исходная) резервная копия.\n'
fi
