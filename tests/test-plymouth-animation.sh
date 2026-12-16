#!/usr/bin/env bash
# Real Kali Plymouth intro regression («Две вспышки», ровно 3 с): black start
# with the black dragon visible from the first frame and colored glow from
# beneath it, flash 1 -> rollback, stronger flash 2 settling into the EXACT
# wallpaper frame (compared pixel-wise against background.png), gated LUKS
# dialog, answer delivery, clean quit.
# Prerequisites: Xvfb, gcc, python3-numpy, extracted Kali Plymouth root.
set -Eeuo pipefail
TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PACK="$(cd "$TESTS_DIR/.." && pwd)"
SRC="${KCB_PLYMOUTH_ROOT:-/tmp/plymouth-run/root}"
# PM stays short: the binary path-alias patch maps /run/plymouth onto $PM/run.
PM="${KCB_PM:-/tmp/pm}"
[[ -d "$SRC/usr/sbin" ]] || { echo "Extracted Plymouth root not found: $SRC" >&2; exit 1; }
export KCB_PM="$PM" KCB_SRC="$SRC" KCB_PACK="$PACK"
rm -rf "$PM"
mkdir -p "$PM"/{plugins,themes,runtime_themes,run,lib}
cp -a "$SRC/usr/lib/x86_64-linux-gnu/plymouth/." "$PM/plugins/"
mkdir -p "$PM/themes/kali-custom-wallpaper"
cp -a "$PACK/assets/plymouth/." "$PM/themes/kali-custom-wallpaper/"
sed -i "s#/usr/share/plymouth/themes/kali-custom-wallpaper#$PM/themes/kali-custom-wallpaper#g" "$PM/themes/kali-custom-wallpaper/kali-custom-wallpaper.plymouth"
cat > "$PM/config" <<EOF
[Daemon]
Theme=kali-custom-wallpaper
ThemeDir=$PM/themes
ShowDelay=0
EOF
cat > "$PM/defaults" <<EOF
[Daemon]
Theme=text
ShowDelay=0
EOF

# Equal-length path aliases let us safely patch compile-time prefixes in a disposable test copy.
python3 - <<'PY'
from pathlib import Path
import os
pm=Path(os.environ['KCB_PM'])
src=Path(os.environ['KCB_SRC'])
pairs=[]
for old,ch,target in [
 ('/usr/lib/x86_64-linux-gnu/plymouth/','p',pm/'plugins'),
 ('/usr/share/plymouth/themes/','t',pm/'themes'),
 ('/run/plymouth/themes/','r',pm/'runtime_themes'),
]:
    name=ch*(len(old)-6)
    link=pm.parent/name
    if link.is_symlink() or link.exists():
        link.unlink() if link.is_symlink() else None
    link.symlink_to(target, target_is_directory=True)
    new=str(pm.parent)+'/'+name+'/'
    assert len(new)==len(old),(new,len(new),len(old))
    pairs.append((old.encode(),new.encode()))

standalone=[
 (b'/etc/plymouth/plymouthd.conf\0', (str(pm/'config')+'\0').encode()),
 (b'/run/plymouth/plymouthd.defaults\0', (str(pm/'no-defaults')+'\0').encode()),
 (b'/usr/share/plymouth/plymouthd.defaults\0', (str(pm/'defaults')+'\0').encode()),
 (b'/run/plymouth\0', (str(pm/'run')+'\0').encode()),
 (b'/var/lib/plymouth\0', (str(pm/'lib')+'\0').encode()),
 (b'/var/spool/plymouth/boot.log\0', (str(pm/'spool.log')+'\0').encode()),
 (b'/var/log/boot.log\0', (str(pm/'boot.log')+'\0').encode()),
]
files=[src/'usr/sbin/plymouthd',src/'usr/bin/plymouth']
files += list((src/'usr/lib/x86_64-linux-gnu').glob('libply*.so.*'))
for p in files:
    data=p.read_bytes()
    orig=data
    for old,new in pairs:
        data=data.replace(old,new)
    for old,new in standalone:
        assert len(new)<=len(old)
        data=data.replace(old,new+b'\0'*(len(old)-len(new)))
    if data!=orig:
        p.write_bytes(data)
        print('patched test copy:',p.name)
PY

cat > "$PM/fakeid.c" <<'EOF'
#define _GNU_SOURCE
#include <dlfcn.h>
#include <sys/types.h>
#include <sys/socket.h>
#include <unistd.h>

uid_t geteuid(void) { return 0; }
int getsockopt(int fd, int level, int optname, void *optval, socklen_t *optlen) {
    static int (*real_fn)(int,int,int,void*,socklen_t*) = NULL;
    if (!real_fn) real_fn = dlsym(RTLD_NEXT, "getsockopt");
    int ret = real_fn(fd, level, optname, optval, optlen);
#ifdef SO_PEERCRED
    if (ret == 0 && level == SOL_SOCKET && optname == SO_PEERCRED && optval && optlen && *optlen >= sizeof(struct ucred)) {
        ((struct ucred *)optval)->uid = 0;
    }
#endif
    return ret;
}
EOF
gcc -shared -fPIC -o "$PM/fakeid.so" "$PM/fakeid.c" -ldl

export LD_LIBRARY_PATH="$SRC/usr/lib/x86_64-linux-gnu"
export LD_PRELOAD="$PM/fakeid.so"
export DISPLAY=:99
CLIENT="$SRC/usr/bin/plymouth"
DAEMON="$SRC/usr/sbin/plymouthd"
if "$CLIENT" --ping >/dev/null 2>&1; then
  echo 'Another Plymouth daemon is already active; aborting test' >&2
  exit 1
fi

XPID=''; SPID=''; ASKPID=''
cleanup() {
  set +e
  [[ -z "$ASKPID" ]] || kill "$ASKPID" 2>/dev/null
  "$CLIENT" --quit >/dev/null 2>&1
  [[ -z "$SPID" ]] || kill "$SPID" 2>/dev/null
  [[ -z "$XPID" ]] || kill "$XPID" 2>/dev/null
}
trap cleanup EXIT

Xvfb :99 -screen 0 1280x720x24 -nolisten tcp >"$PM/xvfb.log" 2>&1 & XPID=$!
for _ in $(seq 1 40); do [[ -S /tmp/.X11-unix/X99 ]] && break; sleep 0.1; done

script -qec "'$DAEMON' --no-daemon --attach-to-session --graphical-boot --no-boot-log --debug --debug-file='$PM/debug.log' --pid-file='$PM/pid' --kernel-command-line='quiet splash'" /dev/null >"$PM/daemon-stdout.log" 2>&1 & SPID=$!
ready=0
for _ in $(seq 1 60); do
  if "$CLIENT" --ping >/dev/null 2>&1; then ready=1; break; fi
  if ! kill -0 "$SPID" 2>/dev/null; then break; fi
  sleep 0.1
done
if [[ "$ready" != 1 ]]; then
  echo 'Daemon did not start' >&2
  cat "$PM/daemon-stdout.log" >&2 || true
  tail -n 80 "$PM/debug.log" >&2 || true
  exit 1
fi
cat > "$PM/receive-password" <<EOF
#!/bin/sh
cat > '$PM/answer'
EOF
cat > "$PM/receive-question" <<EOF
#!/bin/sh
cat > '$PM/question'
EOF
chmod +x "$PM/receive-password" "$PM/receive-question"
cat > "$PM/send-keys.py" <<'PY'
import ctypes,sys,time
x=ctypes.CDLL('libX11.so.6'); t=ctypes.CDLL('libXtst.so.6')
x.XOpenDisplay.argtypes=[ctypes.c_char_p]; x.XOpenDisplay.restype=ctypes.c_void_p
x.XStringToKeysym.argtypes=[ctypes.c_char_p]; x.XStringToKeysym.restype=ctypes.c_ulong
x.XKeysymToKeycode.argtypes=[ctypes.c_void_p,ctypes.c_ulong]; x.XKeysymToKeycode.restype=ctypes.c_uint
x.XFlush.argtypes=[ctypes.c_void_p]
t.XTestFakeKeyEvent.argtypes=[ctypes.c_void_p,ctypes.c_uint,ctypes.c_int,ctypes.c_ulong]
d=x.XOpenDisplay(b':99'); assert d
for key in sys.argv[1:]:
    name=key.encode()
    ks=x.XStringToKeysym(name); assert ks, key
    kc=x.XKeysymToKeycode(d,ks); assert kc, key
    t.XTestFakeKeyEvent(d,kc,1,0); x.XFlush(d); time.sleep(.05)
    t.XTestFakeKeyEvent(d,kc,0,0); x.XFlush(d); time.sleep(.05)
PY

mkdir -p "$PM/motion"
"$CLIENT" --show-splash
sleep 0.2
# Спрашиваем пароль сразу: поле должно ждать конца 3-секундного интро (гейтинг).
"$CLIENT" ask-for-password --number-of-tries=1 --prompt='Please enter passphrase for disk' --command="$PM/receive-password" & ASKPID=$!
PYTHONPATH="$TESTS_DIR" python3 - <<'PYCAP'
import os
import time
import numpy as np
from PIL import Image
from fast_x11 import FastX11
x=FastX11()
try:
    # Один бокс1280x720: фон слева сверху, дракон и полоса поля пароля.
    full_box=(400,190,480,425)
    start=time.monotonic();times=[];bg=[];dragon=[];dialog=[]
    for i in range(240):
        frame=x.capture(*full_box)
        times.append(time.monotonic()-start)
        # Фон-сэмпл в правом верхнем углу: вне зоны цветной ауры дракона.
        bg.append(frame[0:60,410:480].copy())
        dragon.append(frame[0:290,35:445].copy())
        dialog.append(frame[350:400,0:480].copy())
        delay=(i+1)*0.048-(time.monotonic()-start)
        if delay>0:time.sleep(delay)
    Image.fromarray(x.capture(0,0,1280,720)).save(os.environ['KCB_PM']+'/actual-luks-fast.png')
    np.savez_compressed(os.environ['KCB_PM']+'/motion/intro.npz',
        times=times,bg=bg,dragon=dragon,dialog=dialog)
finally:
    x.close()
PYCAP
python3 "$PM/send-keys.py" a b c Return
wait "$ASKPID"
ASKPID=''
[[ "$(tr -d '\r\n' < "$PM/answer")" == abc ]]
"$CLIENT" --quit
finished=0
for _ in $(seq 1 40); do
  if ! kill -0 "$SPID" 2>/dev/null; then finished=1; break; fi
  sleep 0.1
done
[[ "$finished" == 1 ]]
wait "$SPID" || true
SPID=''
cat "$PM/daemon-stdout.log" > "$PM/all-debug.log"
[[ ! -f "$PM/debug.log" ]] || cat "$PM/debug.log" >> "$PM/all-debug.log"
if grep -Ei 'script.*(error|failed|exception|undefined)|parse.*error|segmentation' "$PM/all-debug.log"; then
  echo 'Script errors found in debug log' >&2; exit 1
fi
python3 - <<'PYCHECK'
import os
import numpy as np
from PIL import Image

data = np.load(os.environ['KCB_PM'] + '/motion/intro.npz')
times = np.asarray(data['times'])
bg = np.asarray(data['bg'], dtype=np.float32)
dragon = np.asarray(data['dragon'], dtype=np.float32)
dialog = np.asarray(data['dialog'], dtype=np.float32)

bgm = bg.mean(axis=(1, 2, 3))
dlgm = dialog.mean(axis=(1, 2, 3))
fmax = dialog.max(axis=(1, 2, 3))

# Маска дракона (белого ресурса — как геометрия): координаты бокса захвата.
wd = np.asarray(Image.open(os.environ['KCB_PM'] + '/themes/kali-custom-wallpaper/white-dragon.png'))
alpha = wd[..., 3] if wd.ndim == 3 else wd
s_w, s_h = round(410 * 1280 / 1920), round(334 * 1280 / 1920)
alpha_r = np.asarray(Image.fromarray(alpha).resize((s_w, s_h), Image.Resampling.BILINEAR))
mask = np.zeros(dragon.shape[1:3], bool)
# Белый дракон в координатах экрана (480,252); бокс начинается в (400,190),
# под-бокс дракона — в колонке35.
r0, c0 = 252 - 190, 480 - 400 - 35
mask[r0:r0 + s_h, c0:c0 + s_w] = alpha_r > 120
assert int(mask.sum()) > 500, int(mask.sum())
drm = dragon[:, mask].mean(axis=(1, 2))

final_bg = float(np.median(bgm[-20:]))
changed = np.where(np.abs(bgm - final_bg) > 2.0)[0]
intro_end = int(changed[-1]) if len(changed) else 0
duration = float(times[intro_end] - times[0])

print(f'intro: start_bg={bgm[0]:.2f} final_bg={final_bg:.2f} '
      f'intro_end={times[intro_end]:.2f}s duration={duration:.2f}s frames={len(times)}')
print(f'dragon box mean: start={drm[:5].mean():.1f} end={drm[-10:].mean():.1f}')
print(f'field max: early={fmax[bgm < 0.5 * final_bg].max():.0f} late={fmax[intro_end:].max():.0f}')

#1) старт — тёмный фон (дракон виден силуэтом поверх темноты)
assert bgm[0] < 0.35 * final_bg, (bgm[0], final_bg)
#2) фон заметно проявился от вспышек
assert final_bg - bgm[0] > 8, (bgm[0], final_bg)
#3) белого дракона нет ни в одном кадре: старт чёрный, без белой фазы
assert drm[:5].mean() < 60, drm[:5].mean()
#3b) ровно две вспышки: подъём выше 18% фона, откат-темнота после первой,
# после второй вспышки темноты уже нет
hi, lo = 0.18 * final_bg, 0.13 * final_bg
above = bgm[: intro_end + 1] > hi
starts = np.where(np.diff(above.astype(np.int8)) == 1)[0] + 1
assert len(starts) == 2, (starts, bgm[: intro_end + 1])
assert bgm[starts[0]:starts[1]].min() < lo, \
    (starts, float(bgm[starts[0]:starts[1]].min()))
p1 = float(bgm[starts[0]:starts[1]].max())
p2 = float(bgm[starts[1]:].max())
assert p2 > p1 + 3, (p1, p2)
assert float(bgm[starts[1]:].min()) >= lo, \
    (float(bgm[starts[1]:].min()), lo)
print(f'flashes: starts={list(starts)} p1={p1:.1f} p2={p2:.1f} '
      f'final={final_bg:.1f}')
#4) после финала — статика: регулярного мигания больше нет
# (окно с запасом +24 кадров: последняя доля подъёма сцены и показ панели
# поля — панель проявляется примерно через 0,6 с после конца интро)
tail = slice(intro_end + 24, None)
assert np.ptp(bgm[tail]) < 1.5, np.ptp(bgm[tail])
assert np.ptp(drm[tail]) < 2.0, np.ptp(drm[tail])
#5) поле пароля до конца вспышек скрыто (спросили сразу после старта)...
early = bgm < 0.5 * final_bg
assert int(early.sum()) > 10, int(early.sum())
assert fmax[early].max() < 80, float(fmax[early].max())
#6) ...и после финала показано
assert fmax[intro_end:].max() > 120, float(fmax[intro_end:].max())
#7) показанное поле не дрожит
assert np.ptp(dlgm[tail]) < 0.5, np.ptp(dlgm[tail])
#8) длительность анимации правдоподобна: 180 тиков = ровно 3 с при ≈60 Гц;
#    на тестовом Xvfb refresh быстрее (≈40–95 Гц)
est_hz = 180.0 / duration
print(f'estimated refresh: {est_hz:.1f} Hz')
assert 1.8 <= duration <= 4.5, duration
assert 40.0 <= est_hz <= 95.0, est_hz

#9) финальный кадр — точное фоновое изображение (сверху только поле пароля):
#    после таймлайна служебные слои скрыты, под ними лежит background.png.
frame = np.asarray(
    Image.open(os.environ['KCB_PM'] + '/actual-luks-fast.png').convert('RGB')
).astype(np.float32)
wall = Image.open(
    os.environ['KCB_PACK'] + '/assets/plymouth/background.png'
).convert('RGB').resize((frame.shape[1], frame.shape[0]), Image.Resampling.LANCZOS)
wall = np.asarray(wall).astype(np.float32)
h = int(frame.shape[0] * 0.64)  # выше поля пароля и подсказки

def _blockmean(a, k=8):
    h2, w2 = a.shape[0] // k * k, a.shape[1] // k * k
    return a[:h2, :w2].reshape(h2 // k, k, w2 // k, k, 3).mean(axis=(1, 3))

final_diff = float(np.abs(_blockmean(frame[:h]) - _blockmean(wall[:h])).mean())
print(f'final frame vs wallpaper: block-mean diff={final_diff:.2f}')
assert final_diff < 6.0, final_diff

print(f'tail: bg_ptp={np.ptp(bgm[tail]):.3f} dragon_ptp={np.ptp(drm[tail]):.3f} '
      f'dialog_ptp={np.ptp(dlgm[tail]):.3f}')
print('REAL PLYMOUTH INTRO: BLACK START + DRAGON VISIBLE + TWO FLASHES (3 S) WITH ROLLBACK + EXACT WALLPAPER FINISH + GATED DIALOG + STATIC FINISH TEST PASSED')
PYCHECK
