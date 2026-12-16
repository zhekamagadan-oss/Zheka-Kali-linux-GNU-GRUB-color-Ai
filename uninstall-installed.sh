#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

THEME_ID="kali-custom-wallpaper"
ROOT="${KALI_BOOT_ROOT:-}"
TEST_MODE="${KALI_BOOT_TEST:-0}"
STATE_DIR="$ROOT/var/lib/$THEME_ID"
BACKUP_DIR="$STATE_DIR/backup"
STATE_FILE="$STATE_DIR/state.conf"
GNOME_DCONF_BACKUP="$STATE_DIR/gnome-dconf-backup.json"
PERSISTENT_GNOME_HELPER="$ROOT/usr/local/lib/$THEME_ID/gnome_dconf.py"
PERSISTENT_INI_RESTORE="$ROOT/usr/local/lib/$THEME_ID/ini_restore.py"
LOGIN_DIR="$ROOT/usr/share/backgrounds/$THEME_ID"
GDM_LOGIN_REL="/usr/share/desktop-base/kali-theme/login/background-blurred"
GDM_DIVERTED_REL="$GDM_LOGIN_REL.kali-original"
GDM_LOGIN_PATH="$ROOT$GDM_LOGIN_REL"
GDM_DIVERTED_PATH="$ROOT$GDM_DIVERTED_REL"

log()  { printf '[kali-wallpaper] %s\n' "$*"; }
warn() { printf '[kali-wallpaper] ВНИМАНИЕ: %s\n' "$*" >&2; }
die()  { printf '[kali-wallpaper] ОШИБКА: %s\n' "$*" >&2; exit 1; }

if [[ "$TEST_MODE" != 1 && "$(id -u)" -ne 0 ]]; then
  die "запустите через sudo: sudo $THEME_ID-uninstall"
fi
[[ -f "$STATE_FILE" ]] || die "резервная копия не найдена: $STATE_FILE"

# shellcheck disable=SC1090
source "$STATE_FILE"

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

restore_item() {
  local path="$2" exists_var="${1}_EXISTS"
  local rel_path="${2#"$ROOT"}"
  local saved="$BACKUP_DIR$rel_path"
  local exists="${!exists_var:-0}"
  if [[ "$exists" == 1 ]]; then
    [[ -e "$saved" || -L "$saved" ]] || die "нет резервной копии $path"
    if [[ -d "$path" && ! -L "$path" ]]; then
      die "ожидался файл, но найден каталог: $path"
    fi
    rm -f -- "$path"
    mkdir -p -- "$(dirname -- "$path")"
    cp -a -- "$saved" "$path"
    log "Восстановлено: $path"
  else
    rm -f -- "$path"
  fi
}

restore_shared_ini() {
  local backup_key="$1" hash_var="$2" path="$3" section="$4"
  shift 4
  local exists_var="${backup_key}_EXISTS"
  local original_exists="${!exists_var:-0}" expected_hash="${!hash_var:-}"
  local rel_path="${path#"$ROOT"}" saved="$BACKUP_DIR${path#"$ROOT"}"

  if [[ ! -e "$path" && ! -L "$path" ]]; then
    restore_item "$backup_key" "$path"
    return
  fi
  if [[ -L "$path" || -d "$path" ]]; then
    restore_item "$backup_key" "$path"
    return
  fi

  local current_hash
  current_hash="$(sha256sum "$path" | cut -d' ' -f1)"
  if [[ -n "$expected_hash" && "$current_hash" == "$expected_hash" ]]; then
    restore_item "$backup_key" "$path"
    return
  fi

  [[ -f "$PERSISTENT_INI_RESTORE" ]] || die "нет постоянного помощника INI: $PERSISTENT_INI_RESTORE"
  if [[ "$original_exists" == 1 ]]; then
    [[ -f "$saved" ]] || die "нет резервной копии $rel_path"
  else
    saved="/dev/null"
  fi
  local keys_label
  keys_label="$(printf '%s, ' "$@")"
  keys_label="${keys_label%, }"
  warn "$path изменён после установки; восстанавливаются только ключи темы ($keys_label), остальные правки сохраняются."
  python3 "$PERSISTENT_INI_RESTORE" "$saved" "$path" "$section" "$@"
  log "Восстановлены ключи темы в $path; посторонние изменения сохранены."
}

rebuild_initramfs() {
  if command -v update-initramfs >/dev/null 2>&1; then
    update-initramfs -u -k all
  elif command -v dracut >/dev/null 2>&1; then
    dracut --regenerate-all --force
  else
    warn "Не найден update-initramfs/dracut. Пересоберите initramfs вручную."
  fi
}

GNOME_HAS_LIVE_BUS=0
run_as_gnome_user() {
  if [[ "$TEST_MODE" == 1 ]]; then
    HOME="$GNOME_HOME" USER="$GNOME_USER" LOGNAME="$GNOME_USER" "$@"
    return
  fi

  local -a clean_env=(
    env
    -u XDG_CONFIG_HOME -u XDG_DATA_HOME -u XDG_DATA_DIRS
    -u XDG_RUNTIME_DIR -u DBUS_SESSION_BUS_ADDRESS
    -u GSETTINGS_BACKEND -u GSETTINGS_SCHEMA_DIR -u GIO_MODULE_DIR
    -u DCONF_PROFILE -u LD_LIBRARY_PATH
    "HOME=$GNOME_HOME" "USER=$GNOME_USER" "LOGNAME=$GNOME_USER"
    "PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
  )
  if [[ "$GNOME_HAS_LIVE_BUS" == 1 ]]; then
    runuser -u "$GNOME_USER" -- "${clean_env[@]}" \
      "XDG_RUNTIME_DIR=/run/user/$GNOME_UID" \
      "DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$GNOME_UID/bus" "$@"
  else
    runuser -u "$GNOME_USER" -- "${clean_env[@]}" dbus-run-session -- "$@"
  fi
}

# Restore per-user GNOME keys first. If the user's session/bus is temporarily
# unavailable, nothing else is removed and the same command can be retried.
if [[ "${GNOME_DCONF_BACKED_UP:-0}" == 1 ]]; then
  [[ -n "${GNOME_USER:-}" && "${GNOME_UID:-}" =~ ^[0-9]+$ && "${GNOME_UID:-}" -ne 0 ]] \
    || die "в состоянии темы повреждены данные пользователя GNOME"
  [[ "${GNOME_HOME:-}" == /* && -d "${GNOME_HOME:-}" ]] \
    || die "домашний каталог пользователя GNOME не найден: ${GNOME_HOME:-}"
  [[ -f "$GNOME_DCONF_BACKUP" ]] || die "нет резервной копии настроек GNOME: $GNOME_DCONF_BACKUP"
  [[ -f "$PERSISTENT_GNOME_HELPER" ]] || die "нет постоянного помощника GNOME: $PERSISTENT_GNOME_HELPER"
  command -v python3 >/dev/null 2>&1 || die "не найден python3"
  command -v gsettings >/dev/null 2>&1 || die "не найден gsettings"
  command -v dconf >/dev/null 2>&1 || die "не найден dconf (пакет dconf-cli)"

  if [[ "$TEST_MODE" == 1 ]]; then
    [[ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ]] || GNOME_HAS_LIVE_BUS=1
  else
    command -v getent >/dev/null 2>&1 || die "не найден getent"
    command -v runuser >/dev/null 2>&1 || die "не найден runuser"
    current_passwd="$(getent passwd "$GNOME_USER" || true)"
    [[ -n "$current_passwd" ]] || die "пользователь GNOME больше не существует: $GNOME_USER"
    current_uid="$(cut -d: -f3 <<< "$current_passwd")"
    [[ "$current_uid" == "$GNOME_UID" ]] || die "UID пользователя $GNOME_USER изменился; автоматический откат dconf остановлен"
    user_bus="/run/user/$GNOME_UID/bus"
    if [[ -S "$user_bus" && "$(stat -c '%u' "$user_bus" 2>/dev/null || true)" == "$GNOME_UID" ]]; then
      GNOME_HAS_LIVE_BUS=1
    else
      command -v dbus-run-session >/dev/null 2>&1 || die "не найден dbus-run-session"
    fi
  fi

  log "Восстановление исходных обоев GNOME пользователя $GNOME_USER..."
  run_as_gnome_user python3 "$PERSISTENT_GNOME_HELPER" restore < "$GNOME_DCONF_BACKUP"
  state_set GNOME_DCONF_BACKED_UP 0
  state_set GNOME_CONFIGURED 0
fi

DPKG_DIVERT=(dpkg-divert)
if [[ -n "$ROOT" ]]; then
  DPKG_DIVERT+=(--root "$ROOT")
fi

# Remove our diversion even after an interrupted installer which registered it
# just before writing GDM_DIVERSION_ACTIVE=1. dpkg restores the latest package
# original, including one refreshed by a kali-themes-common upgrade.
if [[ "${GDM_DIVERSION_ACTIVE:-0}" == 1 || "${GDM_LOGIN_BACKED_UP:-0}" == 1 ]]; then
  command -v dpkg-divert >/dev/null 2>&1 || die "не найдена команда dpkg-divert"
  diversion_owner="$("${DPKG_DIVERT[@]}" --listpackage "$GDM_LOGIN_REL" 2>/dev/null || true)"
  diversion_target="$("${DPKG_DIVERT[@]}" --truename "$GDM_LOGIN_REL" 2>/dev/null || true)"
  if [[ "$diversion_owner" == "$THEME_ID" && "$diversion_target" == "$GDM_DIVERTED_REL" ]]; then
    if [[ -d "$GDM_LOGIN_PATH" && ! -L "$GDM_LOGIN_PATH" ]]; then
      die "ожидался файл GDM, но найден каталог: $GDM_LOGIN_PATH"
    fi
    rm -f -- "$GDM_LOGIN_PATH"
    if [[ ! -e "$GDM_DIVERTED_PATH" && ! -L "$GDM_DIVERTED_PATH" && "${GDM_LOGIN_EXISTS:-0}" == 1 ]]; then
      saved_gdm="$BACKUP_DIR$GDM_LOGIN_REL"
      [[ -e "$saved_gdm" || -L "$saved_gdm" ]] || die "отсутствует исходная ссылка GDM: $saved_gdm"
      cp -a -- "$saved_gdm" "$GDM_DIVERTED_PATH"
    fi
    "${DPKG_DIVERT[@]}" --package "$THEME_ID" --divert "$GDM_DIVERTED_REL" \
      --rename --remove "$GDM_LOGIN_REL"
    if [[ "${GDM_LOGIN_EXISTS:-0}" == 1 ]]; then
      [[ -e "$GDM_LOGIN_PATH" || -L "$GDM_LOGIN_PATH" ]] || die "dpkg-divert не восстановил $GDM_LOGIN_PATH"
    fi
    state_set GDM_DIVERSION_ACTIVE 0
    log "Восстановлена пакетная ссылка GDM: $GDM_LOGIN_REL"
  elif [[ -n "$diversion_owner" ]]; then
    die "$GDM_LOGIN_REL теперь отведён другим пакетом ($diversion_owner → $diversion_target). Чужая настройка не изменена."
  elif [[ "${GDM_DIVERSION_ACTIVE:-0}" == 1 ]]; then
    # Metadata was manually removed. Only clean up a byte-identical managed file.
    managed_sha="${GDM_INSTALLED_SHA256:-}"
    current_sha=""
    if [[ -f "$GDM_LOGIN_PATH" && ! -L "$GDM_LOGIN_PATH" ]]; then
      current_sha="$(sha256sum "$GDM_LOGIN_PATH" | cut -d' ' -f1)"
    fi
    [[ -n "$managed_sha" && "$current_sha" == "$managed_sha" ]] \
      || die "diversion GDM снят вручную, а файл отличается от установленного темой; $GDM_LOGIN_PATH оставлен нетронутым"
    restore_item GDM_LOGIN "$GDM_LOGIN_PATH"
    state_set GDM_DIVERSION_ACTIVE 0
    warn "Запись dpkg-divert уже отсутствовала; исходный файл GDM восстановлен из резервной копии."
  fi
fi

GRUB_DROPIN="$ROOT/etc/default/grub.d/zz-$THEME_ID.cfg"
PLYMOUTH_CONF="$ROOT/etc/plymouth/plymouthd.conf"
LIGHTDM_MAIN_CONF="$ROOT/etc/lightdm/lightdm-gtk-greeter.conf"
LIGHTDM_DROPIN="$ROOT/etc/lightdm/lightdm-gtk-greeter.conf.d/00-$THEME_ID.conf"
SDDM_DROPIN="$ROOT/etc/sddm.conf.d/zz-$THEME_ID.conf"

restore_item GRUB "$GRUB_DROPIN"
restore_shared_ini PLYMOUTH_CONF PLYMOUTH_INSTALLED_SHA256 "$PLYMOUTH_CONF" Daemon Theme ShowDelay

if [[ "${LIGHTDM_MAIN_BACKED_UP:-0}" == 1 ]]; then
  restore_shared_ini LIGHTDM_MAIN LIGHTDM_MAIN_INSTALLED_SHA256 "$LIGHTDM_MAIN_CONF" greeter background user-background
fi
if [[ "${LIGHTDM_BACKED_UP:-0}" == 1 ]]; then
  restore_item LIGHTDM "$LIGHTDM_DROPIN"
fi
if [[ "${SDDM_BACKED_UP:-0}" == 1 ]]; then
  restore_item SDDM "$SDDM_DROPIN"
fi

rm -rf -- "$ROOT/boot/grub/themes/$THEME_ID"
rm -rf -- "$ROOT/usr/share/plymouth/themes/$THEME_ID"
rm -rf -- "$LOGIN_DIR"
rm -rf -- "$ROOT/usr/share/sddm/themes/$THEME_ID"
rm -rf -- "$ROOT/usr/local/lib/$THEME_ID"
rm -rf -- "$ROOT/usr/local/share/$THEME_ID-kit"

# Normally restoring plymouthd.conf is sufficient. This fallback covers an
# originally absent/broken config while a previous valid theme is recorded.
if command -v plymouth-set-default-theme >/dev/null 2>&1; then
  current="$(plymouth-set-default-theme 2>/dev/null || true)"
  previous="${PREV_PLYMOUTH_THEME:-}"
  if [[ "$current" == "$THEME_ID" || -z "$current" ]]; then
    if [[ -n "$previous" && "$previous" != "$THEME_ID" && -f "$ROOT/usr/share/plymouth/themes/$previous/$previous.plymouth" ]]; then
      plymouth-set-default-theme "$previous"
    else
      plymouth-set-default-theme --reset || true
    fi
  fi
fi

if command -v update-grub >/dev/null 2>&1; then
  log "Пересборка конфигурации GRUB..."
  update-grub
else
  warn "update-grub не найден; выполните его вручную."
fi

log "Пересборка initramfs..."
rebuild_initramfs

rm -f -- "$ROOT/usr/local/sbin/$THEME_ID-grub-aspect"
rm -f -- "$ROOT/usr/local/bin/kali-grub-label-editor"
rm -f -- "$ROOT/usr/share/applications/kali-grub-label-editor.desktop"
rm -f -- "$ROOT/usr/local/bin/kali-kit-colors"
rm -f -- "$ROOT/usr/share/applications/kali-kit-colors.desktop"
rm -rf -- "$STATE_DIR"
rm -f -- "$ROOT/usr/local/sbin/$THEME_ID-uninstall"

log "Тема удалена, исходные настройки GRUB, Plymouth, экранов входа и GNOME восстановлены."
