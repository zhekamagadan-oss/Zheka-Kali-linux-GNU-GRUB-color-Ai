#!/usr/bin/env python3
"""Derive the fourteen non-emerald colour variants of the kit from the base set.

Base (emerald, dark green) lives in assets/plymouth, assets/grub and
assets/gnome and is installed for choice "5" (изумрудный). Every other
choice installs the pre-built files from assets/colors/<slug>/....

Recipe (float32 HSV, deterministic):
  * mask  = green ambience (H 110..200 deg, S >= 0.10)
            OR blue ambience/glow (H 195..255 deg, S >= 0.25);
  * hue colours: green-band pixels shift by (target - 142) deg, blue-band
    pixels by (target - 215) deg (both centres measured), keeping S and V;
  * white: set masked pixels to S = 0 (colourless light, value kept);
  * alpha channels are preserved; unmasked pixels are byte-identical.

GRUB (theme.txt, aspect images, select highlights) is monochrome — black
background with the white dragon — and shared by every colour: the
installer always reads assets/grub.

Also writes assets/SHA256SUMS (paths relative to assets/) covering grub/,
gnome/ and colors/ — checked by the installer preflight next to the
existing assets/plymouth/SHA256SUMS.
"""
from __future__ import annotations

import argparse
import hashlib
import os
import sys
from pathlib import Path

import cv2
import numpy as np

ASSETS = Path(__file__).resolve().parent.parent / "assets"
COLORS_DIR = ASSETS / "colors"

# slug -> target hue in degrees, None = desaturate (white)
TARGETS: dict[str, int | None] = {
    "red": 0,
    "orange": 30,
    "yellow": 60,
    "green": 120,
    "cyan": 180,
    "blue": 220,
    "violet": 270,
    "white": None,
    "lime": 90,
    "amber": 45,
    "teal": 165,
    "indigo": 245,
    "magenta": 300,
    "pink": 330,
}
BASE_HUE = 142   # measured median hue of the base green ambience
GLOW_HUE = 215   # measured median hue of the blue ambience/glow

# relative to assets/; only colour-tinted pictures are derived per kit —
# GRUB never gets a colour variant (monochrome, shared from assets/grub).
SOURCES = [
    ("plymouth/background.png", "plymouth/background.png"),
    ("plymouth/background-clean.png", "plymouth/background-clean.png"),
    ("plymouth/dragon-00.png", "plymouth/dragon-00.png"),
    ("plymouth/dragon-aura.png", "plymouth/dragon-aura.png"),
    ("plymouth/preview.png", "plymouth/preview.png"),
    ("gnome/gnome-desktop.jpg", "gnome/gnome-desktop.jpg"),
    ("gnome/login-blurred.jpg", "gnome/login-blurred.jpg"),
]

# Colour-independent files copied verbatim so every colour dir is a complete,
# self-contained drop-in replacement for the base asset folders.
NEUTRAL_COPIES = [
    "plymouth/kali-custom-wallpaper.script",
    "plymouth/kali-custom-wallpaper.plymouth",
    "plymouth/white-dragon.png",
    "plymouth/darkness.png",
    "plymouth/password-dot.png",
    "plymouth/password-field.png",
]


def recolor(img: np.ndarray, target_deg: int | None) -> np.ndarray:
    """Recolour one BGR(A) image; returns the same layout as input."""
    has_alpha = img.ndim == 3 and img.shape[2] == 4
    if has_alpha:
        bgr, alpha = img[..., :3], img[..., 3:]
    else:
        bgr, alpha = img, None

    hsv = cv2.cvtColor(bgr, cv2.COLOR_BGR2HSV)  # H 0..179, S/V 0..255
    h, s = hsv[..., 0].astype(np.int16), hsv[..., 1]
    green = (h >= 55) & (h <= 100) & (s >= 26)       # 110..200 deg, S>=0.10
    blue = (h >= 97) & (h <= 127) & (s >= 64)        # 195..255 deg, S>=0.25

    out = hsv.copy()
    if target_deg is None:
        both = green | blue
        out[..., 1] = np.where(both, np.uint8(0), out[..., 1])
    else:
        # Each band maps to the target on its own: green ambience sits at
        # 142 deg, blue ambience/glow at 215 deg (both measured).
        dg = int(round(((target_deg - BASE_HUE) % 360) / 2))
        db = int(round(((target_deg - GLOW_HUE) % 360) / 2))
        nh = (h + np.where(green, dg, np.where(blue, db, 0))) % 180
        out[..., 0] = np.where(green | blue, nh.astype(np.uint8), out[..., 0])

    result = cv2.cvtColor(out, cv2.COLOR_HSV2BGR)
    if has_alpha:
        result = np.concatenate([result, alpha], axis=2)
    return result


def write_image(path: Path, img: np.ndarray) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.suffix.lower() == ".jpg":
        ok, buf = cv2.imencode(".jpg", img, [cv2.IMWRITE_JPEG_QUALITY, 95])
        assert ok, path
        path.write_bytes(buf.tobytes())
    else:
        ok, buf = cv2.imencode(".png", img)
        assert ok, path
        path.write_bytes(buf.tobytes())


def build() -> None:
    import shutil
    for slug, target in TARGETS.items():
        for src_rel, dst_rel in SOURCES:
            src = ASSETS / src_rel
            assert src.is_file(), src
            img = cv2.imread(str(src), cv2.IMREAD_UNCHANGED)
            assert img is not None, src
            write_image(COLORS_DIR / slug / dst_rel, recolor(img, target))
        for rel in NEUTRAL_COPIES:
            src, dst = ASSETS / rel, COLORS_DIR / slug / rel
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(src, dst)
        print(f"color {slug}: {len(SOURCES)} images + "
              f"{len(NEUTRAL_COPIES)} neutral files")


def manifest_paths() -> list[str]:
    paths: list[str] = []
    for folder in ("grub", "gnome", "colors"):
        base = ASSETS / folder
        for p in sorted(base.rglob("*")):
            if p.is_file():
                paths.append(p.relative_to(ASSETS).as_posix())
    return paths


def write_manifest() -> None:
    lines = []
    for rel in manifest_paths():
        digest = hashlib.sha256((ASSETS / rel).read_bytes()).hexdigest()
        lines.append(f"{digest}  {rel}")
    (ASSETS / "SHA256SUMS").write_text("\n".join(lines) + "\n")
    print(f"assets/SHA256SUMS: {len(lines)} files")


def check() -> None:
    manifest = ASSETS / "SHA256SUMS"
    assert manifest.is_file(), "assets/SHA256SUMS missing"
    entries = [l.split("  ", 1) for l in manifest.read_text().splitlines() if l]
    for digest, rel in entries:
        path = ASSETS / rel
        assert path.is_file(), f"missing {rel}"
        actual = hashlib.sha256(path.read_bytes()).hexdigest()
        assert actual == digest, f"hash mismatch {rel}"
    for slug in TARGETS:
        for _, dst_rel in SOURCES:
            assert (COLORS_DIR / slug / dst_rel).is_file(), f"{slug}/{dst_rel}"
        for rel in NEUTRAL_COPIES:
            assert (COLORS_DIR / slug / rel).is_file(), f"{slug}/{rel}"
        assert not (COLORS_DIR / slug / "grub").exists(), slug
    # every manifest path is listed exactly once and covers every file
    listed = {rel for _, rel in entries}
    expected = set(manifest_paths())
    assert listed == expected, f"manifest drift: {listed ^ expected}"
    print(f"assets manifest check passed: {len(entries)} files, "
          f"{len(TARGETS)} colors")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true",
                        help="verify variants and assets/SHA256SUMS only")
    args = parser.parse_args()
    if args.check:
        check()
    else:
        build()
        write_manifest()
        check()


if __name__ == "__main__":
    sys.exit(main())
