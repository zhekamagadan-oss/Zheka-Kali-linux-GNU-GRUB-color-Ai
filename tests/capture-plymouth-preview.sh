#!/usr/bin/env bash
# Capture one real-Plymouth animation cycle into preview/plymouth-animation.gif
# (600x480 crop at 1920x1080, 48 frames, shared 256-color palette).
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
sleep 0.5
PYTHONPATH="$TESTS_DIR" python3 - <<'PY'
import os
import time
import numpy as np
from PIL import Image
from fast_x11 import FastX11
x=FastX11()
best=None; bestv=-1.0; vals=[]
try:
    start=time.monotonic()
    for i in range(210):
        fr=x.capture(0,0,1920,1080)
        v=float(np.asarray(fr,dtype=np.uint8)[300:780,650:1200,:].mean())
        vals.append(v)
        if v>bestv:
            bestv=v; best=fr
        delay=(i+1)*0.040-(time.monotonic()-start)
        if delay>0: time.sleep(delay)
finally:
    x.close()
assert best is not None and bestv>max(vals)-1e-6
Image.fromarray(best).save(os.environ['KCB_PM']+'/preview-peak.png')
print(f'peak preview: brightness={bestv:.3f}, min={min(vals):.3f}, max={max(vals):.3f}, frames={len(vals)}')
# Derive the static theme preview and the README render from the peak frame.
from PIL import Image as _Image
_pack=os.environ['KCB_PACK']
_full=_Image.open(os.environ['KCB_PM']+'/preview-peak.png').convert('RGB')
_full.resize((1280,720),_Image.Resampling.LANCZOS).save(_pack+'/preview/plymouth-preview.jpg',quality=93,optimize=True)
_full.resize((640,360),_Image.Resampling.LANCZOS).save(_pack+'/assets/plymouth/preview.png',optimize=True)
print('previews written: preview/plymouth-preview.jpg, assets/plymouth/preview.png')
PY
"$CLIENT" --quit
for _ in $(seq 1 40); do ! kill -0 "$SPID" 2>/dev/null && break; sleep 0.1; done
