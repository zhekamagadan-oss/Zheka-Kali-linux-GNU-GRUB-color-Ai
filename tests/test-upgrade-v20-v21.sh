#!/usr/bin/env bash
# Delivered v2.0.0 archive -> current release upgrade -> reinstall -> integrity
# preflight -> full rollback. Requires the immutable v2.0.0 archive next to PACK
# or in KCB_V2_ARCHIVE.
set -Eeuo pipefail
TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PACK="$(cd "$TESTS_DIR/.." && pwd)"
V2_ARCHIVE="${KCB_V2_ARCHIVE:-$PACK/../kali-boot-wallpaper-2.0.0.tar.gz}"
EXPECTED_VERSION="$(tr -d '\n' < "$PACK/VERSION")"
[[ -n "$EXPECTED_VERSION" ]] || { echo "VERSION file missing" >&2; exit 1; }
T=$(mktemp -d /tmp/kcb-test.XXXXXX)
trap 'rm -rf "$T"' EXIT
ROOT="$T/root"
BIN="$T/bin"
mkdir -p "$ROOT"/{boot/grub,etc/default/grub.d,etc/plymouth,etc/lightdm/lightdm-gtk-greeter.conf.d,etc/sddm.conf.d,etc/X11,usr/lib/x86_64-linux-gnu/plymouth,usr/share/plymouth/themes/kali,usr/lib/sddm/sddm.conf.d,usr/share/sddm/themes/breeze,usr/bin,usr/sbin,proc,run}
mkdir -p "$BIN"
printf 'ID=kali\n' > "$ROOT/etc/os-release"
printf 'quiet\n' > "$ROOT/proc/cmdline"
printf '# old grub cfg\n' > "$ROOT/boot/grub/grub.cfg"
cat > "$ROOT/etc/default/grub.d/kali-themes.cfg" <<'EOF'
GRUB_GFXMODE="1280x720,1280x800,auto"
GRUB_THEME="/boot/grub/themes/kali/theme.txt"
if ! echo "$GRUB_CMDLINE_LINUX_DEFAULT" | grep -q splash; then
    GRUB_CMDLINE_LINUX_DEFAULT="$GRUB_CMDLINE_LINUX_DEFAULT splash"
fi
EOF
cat > "$ROOT/etc/plymouth/plymouthd.conf" <<'EOF'
# original Plymouth config
[Daemon]
Theme=kali
ShowDelay=3
DeviceTimeout=8
EOF
printf '[Plymouth Theme]\nName=Kali\n' > "$ROOT/usr/share/plymouth/themes/kali/kali.plymouth"
touch "$ROOT/usr/lib/x86_64-linux-gnu/plymouth/script.so" "$ROOT/usr/lib/x86_64-linux-gnu/plymouth/label-pango.so"
printf '#!/bin/sh\nexit 0\n' > "$ROOT/usr/sbin/lightdm-gtk-greeter"
chmod +x "$ROOT/usr/sbin/lightdm-gtk-greeter"
cat > "$ROOT/etc/lightdm/lightdm-gtk-greeter.conf.d/00-kali-custom-wallpaper.conf" <<'EOF'
# pre-existing local file that must remain untouched on a fresh v2 install
[greeter]
background=/preexisting.png
EOF
cat > "$ROOT/etc/lightdm/lightdm-gtk-greeter.conf" <<'EOF'
[greeter]
background = /usr/share/desktop-base/kali-theme/login/background
theme-name = Kali-Light
font-name = Cantarell 11
icon-theme-name = Flat-Remix-Blue-Light
xft-antialias = true
xft-dpi = 96
xft-hintstyle = slight
xft-rgba = rgb
indicators = ~host;~spacer;~session;~layout;~a11y;~clock;~power;
clock-format = %d %b, %H:%M
screensaver-timeout = 60
default-user-image = #emblem-kali
keyboard = onboard
EOF
printf '#!/bin/sh\nexit 0\n' > "$ROOT/usr/bin/sddm"
chmod +x "$ROOT/usr/bin/sddm"
cat > "$ROOT/usr/lib/sddm/sddm.conf.d/default.conf" <<'EOF'
[Theme]
Current=breeze
EOF
cat > "$ROOT/etc/sddm.conf.d/kde_settings.conf" <<'EOF'
[Theme]
Current=breeze
EOF
printf 'import QtQuick 2.15\n' > "$ROOT/usr/share/sddm/themes/breeze/Main.qml"
cat > "$ROOT/usr/share/sddm/themes/breeze/theme.conf.user" <<'EOF'
[General]
type=image
color=#2777ff
background=/usr/share/desktop-base/kali-theme/login/background
EOF
printf '/usr/sbin/lightdm\n' > "$ROOT/etc/X11/default-display-manager"
cp -a "$ROOT/etc/plymouth/plymouthd.conf" "$T/orig-plymouth"
cp -a "$ROOT/etc/lightdm/lightdm-gtk-greeter.conf.d/00-kali-custom-wallpaper.conf" "$T/orig-lightdm"
cp -a "$ROOT/etc/lightdm/lightdm-gtk-greeter.conf" "$T/orig-lightdm-main"
cp -a "$ROOT/usr/share/sddm/themes/breeze/theme.conf.user" "$T/orig-breeze-user"

cat > "$BIN/plymouth" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == --get-splash-plugin-path ]]; then
  echo "$KALI_BOOT_ROOT/usr/lib/x86_64-linux-gnu/plymouth"
  exit 0
fi
exit 0
EOF
cat > "$BIN/plymouth-set-default-theme" <<'EOF'
#!/usr/bin/env python3
import os,sys,configparser
from pathlib import Path
r=Path(os.environ['KALI_BOOT_ROOT'])
conf=r/'etc/plymouth/plymouthd.conf'
def current():
 p=configparser.ConfigParser(interpolation=None); p.optionxform=str
 if conf.exists(): p.read(conf)
 t=p.get('Daemon','Theme',fallback='') if p.has_section('Daemon') else ''
 if t and (r/f'usr/share/plymouth/themes/{t}/{t}.plymouth').is_file(): return t
 return 'kali'
if len(sys.argv)==1:
 print(current()); raise SystemExit
if sys.argv[1]=='--reset':
 lines=[x for x in conf.read_text().splitlines() if not x.startswith('Theme=')] if conf.exists() else []
 conf.write_text('\n'.join(lines)+'\n'); raise SystemExit
t=sys.argv[1]
conf.parent.mkdir(parents=True,exist_ok=True)
p=configparser.ConfigParser(interpolation=None); p.optionxform=str
if conf.exists(): p.read(conf)
if not p.has_section('Daemon'): p.add_section('Daemon')
p.set('Daemon','Theme',t)
with conf.open('w') as f: p.write(f)
EOF
cat > "$BIN/update-grub" <<'EOF'
#!/usr/bin/env bash
set -e
R="$KALI_BOOT_ROOT"
GRUB_CMDLINE_LINUX_DEFAULT=""
GRUB_THEME=""
GRUB_BACKGROUND=""
[[ ! -f "$R/etc/default/grub" ]] || . "$R/etc/default/grub"
for f in "$R"/etc/default/grub.d/*.cfg; do [[ ! -f "$f" ]] || . "$f"; done
{
  echo "set theme=($root)$GRUB_THEME"
  echo "background_image $GRUB_BACKGROUND"
  echo "linux /vmlinuz $GRUB_CMDLINE_LINUX_DEFAULT"
} > "$R/boot/grub/grub.cfg"
echo "$GRUB_CMDLINE_LINUX_DEFAULT" >> "$R/grub-cmdline.log"
EOF
cat > "$BIN/update-initramfs" <<'EOF'
#!/usr/bin/env bash
set -e
printf '%s\n' "$*" >> "$KALI_BOOT_ROOT/initramfs.log"
touch "$KALI_BOOT_ROOT/boot/initrd.img-test"
EOF
chmod +x "$BIN"/*
export KALI_BOOT_TEST=1 KALI_BOOT_ROOT="$ROOT" PATH="$BIN:$PATH"

[[ -f "$V2_ARCHIVE" ]] || { echo "v2.0.0 archive not found: $V2_ARCHIVE" >&2; exit 1; }
printf '8e60796f457a4a37da08d9882a584f69b9da00aad520c82b0ec8f6bd5092391e  %s\n' "$V2_ARCHIVE" | sha256sum -c -
mkdir -p "$T/v20"
tar -xzf "$V2_ARCHIVE" -C "$T/v20"
"$T/v20/kali-boot-wallpaper/install.sh" > "$T/install-v20.log"
THEME="$ROOT/usr/share/plymouth/themes/kali-custom-wallpaper"
[[ -f "$THEME/background.png" ]]
[[ ! -e "$THEME/dragon-00.png" ]]
grep -q '^PACKAGE_VERSION=2.0.0$' "$ROOT/var/lib/kali-custom-wallpaper/state.conf"
v20_bytes=$(find "$THEME" -maxdepth 1 -type f -printf '%s\n' | awk '{s+=$1}END{print s}')
find "$ROOT/var/lib/kali-custom-wallpaper/backup" -type f -print0 | sort -z | xargs -0 sha256sum > "$T/backup-v20.sha"

# Direct upgrade from the actual delivered v2.0.0 archive.
"$PACK/Изменение-фона-загрузчика.sh" > "$T/install-v21.log" </dev/null
grep -q "^PACKAGE_VERSION=$EXPECTED_VERSION$" "$ROOT/var/lib/kali-custom-wallpaper/state.conf"
[[ -f "$THEME/background.png" ]]
[[ ! -e "$THEME/SHA256SUMS" ]]
[[ -f "$THEME/background-clean.png" && -f "$THEME/dragon-aura.png" ]]
[[ $(find "$THEME" -maxdepth 1 -type f -name 'dragon-00.png' | wc -l) -eq 1 ]]
[[ $(find "$THEME" -maxdepth 1 -type f | wc -l) -eq 11 ]]
cmp "$THEME/white-dragon.png" "$PACK/assets/plymouth/white-dragon.png"
cmp "$ROOT/usr/share/backgrounds/kali-custom-wallpaper/login.png" "$PACK/assets/plymouth/background.png"
v21_bytes=$(find "$THEME" -maxdepth 1 -type f -printf '%s\n' | awk '{s+=$1}END{print s}')
delta=$((v21_bytes-v20_bytes))
printf 'Installed Plymouth payload: v2.0.0=%s bytes, current=%s bytes, delta=%s bytes\n' "$v20_bytes" "$v21_bytes" "$delta"
[[ "$delta" -gt 0 && "$delta" -lt 4200000 ]]
find "$ROOT/var/lib/kali-custom-wallpaper/backup" -type f -print0 | sort -z | xargs -0 sha256sum > "$T/backup-v21.sha"
cmp "$T/backup-v20.sha" "$T/backup-v21.sha"

# Reinstall recovers the managed directory and removes stale animation assets.
touch "$THEME/dragon-99.png" "$THEME/spinner-0.png"
"$PACK/Изменение-фона-загрузчика.sh" > "$T/reinstall-v21.log" </dev/null
[[ ! -e "$THEME/dragon-99.png" && ! -e "$THEME/spinner-0.png" && -f "$THEME/background.png" ]]
[[ $(find "$THEME" -maxdepth 1 -type f | wc -l) -eq 11 ]]
find "$ROOT/var/lib/kali-custom-wallpaper/backup" -type f -print0 | sort -z | xargs -0 sha256sum > "$T/backup-reinstall.sha"
cmp "$T/backup-v20.sha" "$T/backup-reinstall.sha"

# Colour flow: --color flag, piped numeric choice, prompt and file selection.
"$PACK/Изменение-фона-загрузчика.sh" --color red > "$T/rerun-red.log" </dev/null
grep -q "^KIT_COLOR=red$" "$ROOT/var/lib/kali-custom-wallpaper/state.conf"
grep -q 'Цвет комплекта: red' "$T/rerun-red.log"
if grep -qF 'Выбор [' "$T/rerun-red.log"; then
  echo '--color must suppress the colour question' >&2; exit 1
fi
cmp "$THEME/dragon-00.png" "$PACK/assets/colors/red/plymouth/dragon-00.png"
cmp "$ROOT/usr/share/backgrounds/kali-custom-wallpaper/login.png" "$PACK/assets/colors/red/plymouth/background.png"

printf '7\n' | "$PACK/Изменение-фона-загрузчика.sh" > "$T/rerun-piped.log"
grep -q 'Цвет комплекта' "$T/rerun-piped.log"
grep -q "^KIT_COLOR=blue$" "$ROOT/var/lib/kali-custom-wallpaper/state.conf"
cmp "$THEME/dragon-00.png" "$PACK/assets/colors/blue/plymouth/dragon-00.png"
cmp "$ROOT/usr/share/backgrounds/kali-custom-wallpaper/login.png" "$PACK/assets/colors/blue/plymouth/background.png"
cmp "$THEME/kali-custom-wallpaper.script" "$PACK/assets/plymouth/kali-custom-wallpaper.script"
[[ $(find "$THEME" -maxdepth 1 -type f | wc -l) -eq 11 ]]

# Back to the base set for the remaining assertions.
"$PACK/Изменение-фона-загрузчика.sh" --color emerald > "$T/rerun-emerald.log" </dev/null
grep -q "^KIT_COLOR=emerald$" "$ROOT/var/lib/kali-custom-wallpaper/state.conf"
grep -q "^PACKAGE_VERSION=$EXPECTED_VERSION$" "$ROOT/var/lib/kali-custom-wallpaper/state.conf"
cmp "$THEME/dragon-00.png" "$PACK/assets/plymouth/dragon-00.png"
cmp "$THEME/kali-custom-wallpaper.script" "$PACK/assets/plymouth/kali-custom-wallpaper.script"
[[ $(find "$THEME" -maxdepth 1 -type f | wc -l) -eq 11 ]]
cmp "$ROOT/usr/share/backgrounds/kali-custom-wallpaper/login.png" "$PACK/assets/plymouth/background.png"

# Corrupt one frame in a disposable copy: preflight must fail before any changes.
cp -a "$PACK" "$T/broken-pack"
printf 'corrupt' >> "$T/broken-pack/assets/plymouth/dragon-00.png"
state_before=$(sha256sum "$ROOT/var/lib/kali-custom-wallpaper/state.conf" | cut -d' ' -f1)
grub_before=$(sha256sum "$ROOT/boot/grub/grub.cfg" | cut -d' ' -f1)
grub_runs=$(wc -l < "$ROOT/grub-cmdline.log")
initrd_runs=$(wc -l < "$ROOT/initramfs.log")
if "$T/broken-pack/Изменение-фона-загрузчика.sh" > "$T/broken.log" 2>&1 </dev/null; then
  echo 'Corrupted animation package unexpectedly installed' >&2; exit 1
fi
grep -q 'не прошли проверку SHA-256' "$T/broken.log"
[[ $(sha256sum "$ROOT/var/lib/kali-custom-wallpaper/state.conf" | cut -d' ' -f1) == "$state_before" ]]
[[ $(sha256sum "$ROOT/boot/grub/grub.cfg" | cut -d' ' -f1) == "$grub_before" ]]
[[ $(wc -l < "$ROOT/grub-cmdline.log") -eq "$grub_runs" ]]
[[ $(wc -l < "$ROOT/initramfs.log") -eq "$initrd_runs" ]]
[[ ! -e "$THEME/dragon-99.png" ]]

# The colour manifest must fail the same way: restore dragon-00, corrupt blue.
cp -a "$PACK/assets/plymouth/dragon-00.png" "$T/broken-pack/assets/plymouth/dragon-00.png"
printf 'corrupt' >> "$T/broken-pack/assets/colors/blue/plymouth/background.png"
if "$T/broken-pack/Изменение-фона-загрузчика.sh" --color blue > "$T/broken2.log" 2>&1 </dev/null; then
  echo 'Corrupted colour variant unexpectedly installed' >&2; exit 1
fi
grep -q 'не прошли проверку SHA-256' "$T/broken2.log"
[[ $(sha256sum "$ROOT/var/lib/kali-custom-wallpaper/state.conf" | cut -d' ' -f1) == "$state_before" ]]

# Persistent one-command rollback returns the pre-v2 files byte for byte.
"$ROOT/usr/local/sbin/kali-custom-wallpaper-uninstall" > "$T/uninstall.log"
cmp "$ROOT/etc/plymouth/plymouthd.conf" "$T/orig-plymouth"
cmp "$ROOT/etc/lightdm/lightdm-gtk-greeter.conf.d/00-kali-custom-wallpaper.conf" "$T/orig-lightdm"
cmp "$ROOT/etc/lightdm/lightdm-gtk-greeter.conf" "$T/orig-lightdm-main"
cmp "$ROOT/usr/share/sddm/themes/breeze/theme.conf.user" "$T/orig-breeze-user"
[[ ! -e "$THEME" && ! -e "$ROOT/var/lib/kali-custom-wallpaper" ]]
printf 'DELIVERED V2.0.0 -> CURRENT UPGRADE + REINSTALL + INTEGRITY PREFLIGHT + ROLLBACK TEST PASSED\n'
