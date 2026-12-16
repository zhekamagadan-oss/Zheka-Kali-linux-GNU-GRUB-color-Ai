#!/usr/bin/env bash
# Capture the one-shot Plymouth intro ("Версия 1") into
# preview/plymouth-animation.gif (600x480 crop at 1920x1080, 48 frames from
# the dark start to the fully lit wallpaper, shared 256-color palette).
# Prerequisites: Xvfb, gcc, python3-numpy, python3-pil, extracted Kali Plymouth root.
set -Eeuo pipefail
TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PACK="$(cd "$TESTS_DIR/.." && pwd)"
SRC="${KCB_PLYMOUTH_ROOT:-/tmp/plymouth-run/root}"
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
 (b'/etc/plymouth/plymouthd.conf\0', b'/tmp/pm/config\0'),
 (b'/run/plymouth/plymouthd.defaults\0', b'/tmp/pm/no-defaults\0'),
 (b'/usr/share/plymouth/plymouthd.defaults\0', b'/tmp/pm/defaults\0'),
 (b'/run/plymouth\0', b'/tmp/pm/run\0'),
 (b'/var/lib/plymouth\0', b'/tmp/pm/lib\0'),
 (b'/var/spool/plymouth/boot.log\0', b'/tmp/pm/spool.log\0'),
 (b'/var/log/boot.log\0', b'/tmp/pm/boot.log\0'),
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

Xvfb :99 -screen 0 1920x1080x24 -nolisten tcp >"$PM/xvfb.log" 2>&1 & XPID=$!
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

"$CLIENT" --show-splash
sleep 0.1
PYTHONPATH="$TESTS_DIR" python3 - <<'PYGIF'
import time
import numpy as np
from PIL import Image,ImageDraw
from fast_x11 import FastX11
x=FastX11();frames=[];times=[]
try:
    start=time.monotonic()
    # Разовый интро ~2,1 с + запас: 210 кадров × 38 мс ≈ 8,0 с.
    for i in range(210):
        frames.append(x.capture(640,300,600,480))
        times.append(time.monotonic()-start)
        delay=(i+1)*0.038-(time.monotonic()-start)
        if delay>0:time.sleep(delay)
finally:
    x.close()
t=np.asarray(times);a=np.asarray(frames,dtype=np.uint8)
# Нижний правый угол кадра — чистый фон (вне дракона и диалога).
bg=a[:,400:480,500:600].mean(axis=(1,2,3))
final=float(np.median(bg[-15:]))
changed=np.where(np.abs(bg-final)>2.0)[0]
end=int(changed[-1]) if len(changed) else len(bg)-1
assert end>20 and end<len(bg)-4,(end,len(bg))
#48 равномерных кадров от тёмного старта до полного проявления фона.
idx=np.unique(np.linspace(0,min(end+8,len(bg)-1),48).round().astype(int))
while len(idx)<48:
    idx=np.append(idx,idx[-1])
selected=[Image.fromarray(frames[i]) for i in idx[:48]]
# One shared palette prevents animated grain/dither shimmer.
samples=Image.new('RGB',(300,240*8))
for j,k in enumerate(range(0,48,6)):
    samples.paste(selected[k].resize((300,240),Image.Resampling.BILINEAR),(0,j*240))
palette=samples.quantize(colors=256,method=Image.Quantize.MEDIANCUT,dither=Image.Dither.NONE)
quantized=[im.quantize(palette=palette,dither=Image.Dither.NONE) for im in selected]
import os as _os
out=_os.path.join(_os.environ['KCB_PACK'],'preview','plymouth-animation.gif')
duration=max(30,round(float(t[end]-t[0])*1000/48))
quantized[0].save(out,save_all=True,append_images=quantized[1:],duration=duration,loop=0,
                  optimize=True,disposal=1,comment=b'Real Kali Plymouth Xvfb capture, one-shot intro v1')
sheet=Image.new('RGB',(1200,960))
for j,k in enumerate([0,16,32,47]):
    im=selected[k].copy();ImageDraw.Draw(im).text((12,10),f'Real Plymouth intro {k}/48',fill=(235,250,250))
    sheet.paste(im,((j%2)*600,(j//2)*480))
sheet.save(_os.environ['KCB_PM']+'/real-plymouth-animation-sheet.jpg',quality=94)
print(f'GIF written: intro span={t[end]-t[0]:.2f}s, 48 real frames, {duration} ms/frame, final_bg={final:.1f}')
PYGIF
"$CLIENT" --quit
for _ in $(seq 1 40); do
  kill -0 "$SPID" 2>/dev/null || break
  sleep 0.1
done
if kill -0 "$SPID" 2>/dev/null; then
  echo 'Plymouth daemon did not exit after --quit' >&2
  exit 1
fi
wait "$SPID" || true
SPID=''
cat "$PM/daemon-stdout.log" > "$PM/all-debug.log"
[[ ! -f "$PM/debug.log" ]] || cat "$PM/debug.log" >> "$PM/all-debug.log"
! grep -Ei 'script.*(error|failed|exception|undefined)|parse.*error|segmentation' "$PM/all-debug.log"
