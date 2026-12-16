#!/usr/bin/env bash
# Редактор меню загрузчика: CLI-логика без прав root —
# предсказание названий (копия case-10_linux), запись GRUB_DISTRIBUTOR
# с корректным шелл-экранированием, идемпотентность, отказ от переводов
# строк, восстановление шаблона, разбор grub.cfg, .desktop-файл.
set -Eeuo pipefail
TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PACK="$(cd "$TESTS_DIR/.." && pwd)"
APP="$PACK/tools/grub-label-editor.py"

python3 -m py_compile "$APP"

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/etc/default" "$T/boot/grub"

cat > "$T/etc/default/grub" <<'EOF'
GRUB_DEFAULT=0
GRUB_TIMEOUT=5
GRUB_DISTRIBUTOR=`( . /etc/os-release && echo ${NAME} )`
GRUB_CMDLINE_LINUX_DEFAULT="quiet"
EOF
cat > "$T/etc/os-release" <<'EOF'
PRETTY_NAME="Kali GNU/Linux"
NAME="Kali GNU/Linux"
EOF
cat > "$T/boot/grub/grub.cfg" <<'EOF'
menuentry 'Kali GNU/Linux' --class gnu-linux ...
submenu 'Advanced options for Kali GNU/Linux' {
  menuentry 'Kali GNU/Linux, with Linux 6.12.15-amd64' ...
}
menuentry 'UEFI Firmware Settings' ...
EOF
export KALI_GRUB_ROOT="$T"

# 2.9.1: без KALI_GRUB_ROOT все пути обязаны быть абсолютными (боевой запуск)
env -u KALI_GRUB_ROOT python3 - "$APP" <<'PYABS' || fail "absolute paths without env"
import importlib.util, os, sys
spec = importlib.util.spec_from_file_location("gle", sys.argv[1])
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
for p in (m.path_grub_cfg(), m.path_grub_default(), m.path_os_release(),
          m.path_state(), m.path_kit_dir()):
    assert os.path.isabs(p), p
assert m.path_grub_cfg() == "/boot/grub/grub.cfg", m.path_grub_cfg()
assert m.path_grub_default() == "/etc/default/grub", m.path_grub_default()
assert m.path_state() == "/var/lib/kali-custom-wallpaper/state.conf"
print("absolute paths OK")
PYABS

fail() { echo "FAIL: $*" >&2; exit 1; }

# --- предсказание названий (правила 10_linux) ---
[[ "$(python3 "$APP" --predict 'Моя система')" == "Моя система GNU/Linux" ]] || fail predict1
[[ "$(python3 "$APP" --predict 'Kali GNU/Linux')" == "Kali GNU/Linux" ]] || fail predict2
[[ "$(python3 "$APP" --predict 'Ubuntu')" == "Ubuntu" ]] || fail predict3
[[ "$(python3 "$APP" --predict '')" == "GNU/Linux" ]] || fail predict4

# --- текущее состояние: шаблон -> os-release NAME; разбор grub.cfg ---
out="$(python3 "$APP" --current)"
grep -q '^distributor=Kali GNU/Linux$' <<< "$out" || fail "current distributor: $out"
grep -q '^main=Kali GNU/Linux$' <<< "$out" || fail "current main"
grep -q '^menu=Kali GNU/Linux$' <<< "$out" || fail "menu main"
grep -q '^menu=▸ Advanced options for Kali GNU/Linux$' <<< "$out" || fail "menu submenu"
grep -q '^menu=Kali GNU/Linux, with Linux 6.12.15-amd64$' <<< "$out" || fail "menu versioned"
grep -q '^menu=UEFI Firmware Settings$' <<< "$out" || fail "menu uefi"

# --- применение: одна активная строка, корректное шелл-значение ---
python3 "$APP" --apply 'Моя система' >/dev/null
[[ "$(grep -c '^GRUB_DISTRIBUTOR=' "$T/etc/default/grub")" == 1 ]] || fail "dup lines after apply"
bash -c 'set -a; . "$1"; [[ "$GRUB_DISTRIBUTOR" == "Моя система" ]]' _ "$T/etc/default/grub" || fail "sourced value"
grep -q '^GRUB_DEFAULT=0$' "$T/etc/default/grub" || fail "other lines preserved"
[[ -f "$T/etc/default/grub.bak-kali-label" ]] || fail "backup missing"

# --- апостроф в названии: экранирование и повторное чтение ---
python3 "$APP" --apply "Chef's Linux" >/dev/null
[[ "$(grep -c '^GRUB_DISTRIBUTOR=' "$T/etc/default/grub")" == 1 ]] || fail "dup after2"
bash -c 'set -a; . "$1"; [[ "$GRUB_DISTRIBUTOR" == "Chef'\''s Linux" ]]' _ "$T/etc/default/grub" || fail "apostrophe value"
[[ "$(python3 "$APP" --current | grep '^distributor=')" == "distributor=Chef's Linux" ]] || fail "readback"

# --- перевод строки отклоняется, файл не меняется ---
before="$(sha256sum "$T/etc/default/grub")"
if python3 "$APP" --apply $'a\nb' >/dev/null 2>&1; then fail "newline accepted"; fi
[[ "$(sha256sum "$T/etc/default/grub")" == "$before" ]] || fail "file changed on reject"

# --- пустое значение возвращает шаблон дистрибутива ---
python3 "$APP" --apply '' >/dev/null
# shellcheck disable=SC2016  # шаблон grub должен совпасть буквально
grep -q 'GRUB_DISTRIBUTOR=`( . /etc/os-release && echo ${NAME} )`' "$T/etc/default/grub" || fail "template restore"
bash -c 'set -a; . "$1"; . "$2" 2>/dev/null || true' _ "$T/etc/default/grub" "$T/etc/os-release"
grep -q '^distributor=Kali GNU/Linux$' <(KALI_GRUB_ROOT="$T" python3 "$APP" --current) || fail "restored readback"

# --- в корневом тестовом режиме update-grub не запускается (иначе упал бы) ---
python3 "$APP" --apply 'Тихий режим' >/dev/null || fail "rootless apply"

# --- .desktop-файл ---
D="$PACK/assets/app/kali-grub-label-editor.desktop"
grep -q '^Type=Application$' "$D" || fail "desktop type"
grep -q '^Exec=/usr/local/bin/kali-grub-label-editor$' "$D" || fail "desktop exec"
grep -q '^Name=Редактор меню загрузчика$' "$D" || fail "desktop name"

# --- установщик ставит оба файла, удаление их убирает ---
grep -q 'usr/local/bin/kali-grub-label-editor' "$PACK/Изменение-фона-загрузчика.sh" || fail "install bin"
grep -q 'usr/share/applications/kali-grub-label-editor.desktop' "$PACK/Изменение-фона-загрузчика.sh" || fail "install desktop"
grep -q 'usr/local/bin/kali-grub-label-editor' "$PACK/uninstall-installed.sh" || fail "uninstall bin"
grep -q 'kali-grub-label-editor.desktop' "$PACK/uninstall-installed.sh" || fail "uninstall desktop"

# --- 2.8.0: кнопочный флоу цвета и системный комплект ---
grep -q 'Изменить загрузчик' "$APP" || fail "в приложении нет кнопки «Изменить загрузчик»"
grep -q -- '--color' "$APP" || fail "в приложении нет запуска установщика с --color"
grep -q 'usr/local/share' "$PACK/Изменение-фона-загрузчика.sh" || fail "установщик не копирует системный комплект"
grep -q 'THEME_ID-kit' "$PACK/uninstall-installed.sh" || fail "откат не удаляет системный комплект"
grep -q 'find_update_grub' "$APP" || fail "нет абсолютного поиска update-grub"

# --- 2.9.6: приложение «Цвет заставки Kali» ---
APP2="$PACK/tools/kit-color-picker.py"
python3 -m py_compile "$APP2" || fail "kit-colors compile"
[[ "$(python3 "$APP2" --list | wc -l)" -eq 15 ]] || fail "kit-colors list count"
python3 "$APP2" --list | grep -q '^emerald=изумрудный$' || fail "kit-colors emerald"
python3 "$APP2" --list | grep -q '^pink=розовый$' || fail "kit-colors pink"
mkdir -p "$T/kcb-root/var/lib/kali-custom-wallpaper"
printf 'KIT_COLOR=blue\n' > "$T/kcb-root/var/lib/kali-custom-wallpaper/state.conf"
out="$(KCB_ROOT="$T/kcb-root" python3 "$APP2" --current)"
grep -q '^color=blue$' <<<"$out" || fail "kit-colors current"
grep -q '^name=синий$' <<<"$out" || fail "kit-colors current name"
cmd="$(KCB_ROOT="$T/kcb-root" python3 "$APP2" --apply lime)"
grep -q -- '--color lime' <<<"$cmd" || fail "kit-colors apply cmd"
grep -q 'pkexec' <<<"$cmd" || fail "kit-colors apply pkexec"
grep -q 'Изменение-фона-загрузчика.sh' <<<"$cmd" || fail "kit-colors apply installer"
if KCB_ROOT="$T/kcb-root" python3 "$APP2" --apply nosuch >/dev/null 2>&1; then fail "kit-colors bad slug accepted"; fi
D2="$PACK/assets/app/kali-kit-colors.desktop"
grep -q '^Type=Application$' "$D2" || fail "colors desktop type"
grep -q '^Exec=/usr/local/bin/kali-kit-colors$' "$D2" || fail "colors desktop exec"
grep -q '^Name=Цвет заставки Kali$' "$D2" || fail "colors desktop name"
grep -q '^Terminal=false$' "$D2" || fail "colors desktop terminal"
grep -q 'usr/local/bin/kali-kit-colors' "$PACK/Изменение-фона-загрузчика.sh" || fail "colors install bin"
grep -q 'usr/share/applications/kali-kit-colors.desktop' "$PACK/Изменение-фона-загрузчика.sh" || fail "colors install desktop"
grep -q 'usr/local/bin/kali-kit-colors' "$PACK/uninstall-installed.sh" || fail "colors uninstall bin"
grep -q 'kali-kit-colors.desktop' "$PACK/uninstall-installed.sh" || fail "colors uninstall desktop"
grep -q 'pkexec' "$APP2" || fail "colors pkexec"
grep -q -- '--color' "$APP2" || fail "colors --color"

# --- дымовой тест GUI: окно создаётся и живёт >=3 c (ловит падение вроде
# GtkGrid spacing — 2.9.6); при системном gi или KCB_GTK_ROOT для CI ---
if command -v Xvfb >/dev/null 2>&1; then
  if python3 -c 'import gi; gi.require_version("Gtk","3.0")' >/dev/null 2>&1; then
    GUI_PY=(python3)
  elif [[ -n "${KCB_GTK_ROOT:-}" ]]; then
    GUI_PY=(env
      "PYTHONPATH=$KCB_GTK_ROOT/usr/lib/python3/dist-packages"
      "GI_TYPELIB_PATH=$KCB_GTK_ROOT/usr/lib/x86_64-linux-gnu/girepository-1.0"
      "LD_LIBRARY_PATH=$KCB_GTK_ROOT/usr/lib/x86_64-linux-gnu"
      "XDG_DATA_DIRS=$KCB_GTK_ROOT/usr/share:/usr/share"
      python3)
  else
    GUI_PY=()
  fi
  if ((${#GUI_PY[@]})); then
    Xvfb :97 -screen 0 1024x768x24 >/dev/null 2>&1 &
    gui_xv=$!
    sleep 1
    DISPLAY=:97 "${GUI_PY[@]}" "$APP2" >"$T/kit-colors-gui.log" 2>&1 &
    gui_pid=$!
    sleep 3
    if ! kill -0 "$gui_pid" 2>/dev/null; then
      wait "$gui_pid" 2>/dev/null || true
      cat "$T/kit-colors-gui.log" >&2 || true
      kill "$gui_xv" 2>/dev/null || true
      fail "kit-colors GUI crashed"
    fi
    # 2.9.9: геометрия — окно компактно (<=360 px, «в три раза уже» исходных
    # 1037), подсказка 2-3 строки, и окно СЖИМАЕТСЯ (min << natural).
    geo="$(DISPLAY=:97 KCB_PRINT_GEOMETRY=1 "${GUI_PY[@]}" "$APP2" 2>/dev/null \
      | grep '^GEOMETRY' || true)"
    gw="$(sed -n 's/.* width=\([0-9][0-9]*\).*/\1/p' <<<"$geo")"
    gmin="$(sed -n 's/.* win_pref=\([0-9][0-9]*\)\/.*/\1/p' <<<"$geo")"
    ghl="$(sed -n 's/.* hint_lines=\([0-9][0-9]*\).*/\1/p' <<<"$geo")"
    ghh="$(sed -n 's/.* header_lines=\([0-9][0-9]*\).*/\1/p' <<<"$geo")"
    [[ -n "$gw" && "$gw" -ge 250 && "$gw" -le 360 ]] \
      || fail "kit-colors width=$gw (geo: $geo)"
    [[ -n "$gmin" && "$gmin" -lt "$gw" && "$gmin" -le 250 ]] \
      || fail "kit-colors not shrinkable min=$gmin (geo: $geo)"
    [[ -n "$ghl" && "$ghl" -ge 2 && "$ghl" -le 3 ]] \
      || fail "kit-colors hint_lines=$ghl (geo: $geo)"
    [[ -n "$ghh" && "$ghh" -ge 1 && "$ghh" -le 2 ]] \
      || fail "kit-colors header_lines=$ghh (geo: $geo)"
    kill "$gui_pid" "$gui_xv" 2>/dev/null || true
    wait "$gui_pid" 2>/dev/null || true
    wait "$gui_xv" 2>/dev/null || true
  fi
fi

echo "GRUB LABEL EDITOR CLI + DESKTOP + INSTALL TEST PASSED"
