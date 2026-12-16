#!/usr/bin/env python3
"""Rebuild the localized Plymouth dragon animation from the v2 wallpaper.

Build-only dependencies: Python 3, NumPy, OpenCV (cv2), and Pillow.
The installer does not need any of these packages: all PNGs are pre-rendered.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import tempfile
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

TOOL_DIR = Path(__file__).resolve().parent
PROJECT_DIR = TOOL_DIR.parent
DEFAULT_OUTPUT = PROJECT_DIR / "assets" / "plymouth"
BACKGROUND = DEFAULT_OUTPUT / "background.png"
FRAMES = 24


def load_config() -> dict:
    return json.loads((TOOL_DIR / "dragon-fit.json").read_text(encoding="utf-8"))


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def dragon_matte(config: dict, width: int, height: int) -> np.ndarray:
    matte = np.asarray(
        Image.open(TOOL_DIR / config["matte"]).convert("RGBA").getchannel("A")
    )
    matrix = np.asarray(config["alpha_to_wallpaper"], dtype=np.float64).copy()
    # Warp at 2x target resolution, then area-downsample for a stable fine rim.
    matrix[:, :2] *= 2.0
    matrix[:, 2] *= 2.0
    high = cv2.warpAffine(
        matte,
        matrix,
        (width * 2, height * 2),
        flags=cv2.INTER_LINEAR,
        borderMode=cv2.BORDER_CONSTANT,
    )
    return cv2.resize(high, (width, height), interpolation=cv2.INTER_AREA)


def reconstruct_clean_background(
    original: np.ndarray, alpha8: np.ndarray
) -> np.ndarray:
    """Remove the embossed dragon without leaving a silhouette-shaped blur.

    A robust low-frequency illumination field preserves the broad turquoise glow.
    Zero-mean stone detail comes from a clean region directly above the dragon.
    """

    height, width = alpha8.shape
    core = (alpha8 > 3).astype(np.uint8)
    distance = cv2.distanceTransform(1 - core, cv2.DIST_L2, 5)

    rx0, ry0, rx1, ry1 = 500, 180, 1350, 880
    if not (0 <= rx0 < rx1 <= width and 0 <= ry0 < ry1 <= height):
        raise ValueError("The registered reconstruction ROI requires 1920x1080 artwork")

    yy, xx = np.mgrid[ry0:ry1:4, rx0:rx1:4]
    sampled_distance = distance[ry0:ry1:4, rx0:rx1:4]
    valid = sampled_distance > 62
    x = (xx[valid] - 920.0) / 400.0
    y = (yy[valid] - 530.0) / 350.0
    r2_sampled = ((xx[valid] - 925.0) / 185.0) ** 2 + (
        (yy[valid] - 535.0) / 155.0
    ) ** 2
    design = np.stack(
        [
            np.ones_like(x),
            x,
            y,
            x * x,
            x * y,
            y * y,
            x * x * x,
            y * y * y,
            x * x * y,
            x * y * y,
            np.exp(-r2_sampled),
            np.exp(-r2_sampled / 3.0),
        ],
        axis=1,
    )

    low = cv2.GaussianBlur(original, (0, 0), 18.0)
    samples = low[ry0:ry1:4, rx0:rx1:4][valid]
    weights = np.ones(len(x), dtype=np.float64)
    coefficients = None
    for _ in range(6):
        weighted = design * weights[:, None]
        coefficients = np.linalg.lstsq(
            weighted, samples * weights[:, None], rcond=None
        )[0]
        error = np.linalg.norm(samples - design @ coefficients, axis=1)
        scale = np.median(np.abs(error - np.median(error))) * 1.4826 + 1e-3
        weights = 1.0 / np.maximum(1.0, error / (2.0 * scale))
    assert coefficients is not None

    y_grid, x_grid = np.mgrid[ry0:ry1, rx0:rx1]
    x = (x_grid - 920.0) / 400.0
    y = (y_grid - 530.0) / 350.0
    r2 = ((x_grid - 925.0) / 185.0) ** 2 + ((y_grid - 535.0) / 155.0) ** 2
    basis = [
        np.ones_like(x),
        x,
        y,
        x * x,
        x * y,
        y * y,
        x * x * x,
        y * y * y,
        x * x * y,
        x * y * y,
        np.exp(-r2),
        np.exp(-r2 / 3.0),
    ]
    model = np.zeros((ry1 - ry0, rx1 - rx0, 3), dtype=np.float32)
    for component, coefficient in zip(basis, coefficients):
        model += component[..., None] * coefficient[None, None, :]

    residual = original - cv2.GaussianBlur(original, (0, 0), 12.0)
    shifted = np.zeros_like(residual)
    shifted[300:] = residual[:-300]
    texture = shifted[ry0:ry1, rx0:rx1]
    roi_distance = distance[ry0:ry1, rx0:rx1]
    target_band = (roi_distance > 45) & (roi_distance < 95)
    target_std = float(np.std(residual[ry0:ry1, rx0:rx1][target_band]))
    donor_std = float(np.std(texture[target_band])) + 1e-6
    gain = float(np.clip(target_std / donor_std, 0.75, 1.35))
    synthetic = np.clip(model + texture * gain, 0, 255)

    transition = np.clip((roi_distance - 12.0) / 50.0, 0, 1)
    original_weight = (0.5 - 0.5 * np.cos(np.pi * transition))[..., None]
    clean = original.copy()
    clean[ry0:ry1, rx0:rx1] = np.clip(
        synthetic * (1 - original_weight)
        + original[ry0:ry1, rx0:rx1] * original_weight,
        0,
        255,
    )
    return clean.astype(np.uint8)


def render_frames(
    original: np.ndarray, alpha8: np.ndarray, config: dict
) -> tuple[list[np.ndarray], np.ndarray]:
    """26 кадров: неподвижный дракон, отблеск по металлу и дышащая аура.

    Геометрия во всех кадрах одинакова — как на исходной картинке. Живёт
    только свет: диагональная волна синего блика по рёбрам металла и
    пульс ауры вдоль всего тела от хвоста до кончика крыла.
    """
    anim = config["animation"]
    glow = config["colors"][config["glow"]]
    bx0, by0, bx1, by1 = config["dragon_crop"]
    crop_w, crop_h = bx1 - bx0, by1 - by0

    base_alpha = alpha8[by0:by1, bx0:bx1].astype(np.float32) / 255.0
    base_rgb = original[by0:by1, bx0:bx1].copy()
    base_rgb[base_alpha <= 0] = 0
    sheen_rgb = np.array(glow["sheen"], dtype=np.float32)
    rim_rgb = np.array(glow["rim"], dtype=np.float32)
    shadow_color = np.array([2.0, 12.0, 15.0], dtype=np.float32)
    shadow_shift = np.float32([[1, 0, -7.0], [0, 1, 10.0]])

    # Тень запечена один раз: дракон не двигается.
    moved = cv2.warpAffine(
        base_alpha, shadow_shift, (crop_w, crop_h),
        flags=cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT,
    )
    shadow = np.clip(cv2.GaussianBlur(moved, (0, 0), 4.2) * 0.68 * (1.0 - base_alpha), 0, 1)
    out_alpha = np.clip(base_alpha + shadow, 0, 1)
    shaded = np.zeros_like(base_rgb)
    nonzero = out_alpha > 1e-5
    shaded[nonzero] = (
        base_rgb[nonzero] * base_alpha[nonzero, None]
        + shadow_color * shadow[nonzero, None]
    ) / out_alpha[nonzero, None]
    shaded[out_alpha <= 0.5 / 255.0] = 0
    shaded = np.clip(shaded, 0, 255)
    frame_alpha8 = np.round(out_alpha * 255).astype(np.uint8)

    luminance = shaded.mean(axis=2)
    rim = np.clip((luminance - 52.0) / 115.0, 0, 1) * base_alpha
    yy, xx = np.mgrid[0:crop_h, 0:crop_w].astype(np.float32)
    axis_x, axis_y = anim["sweep_axis"]
    coordinate = axis_x * xx + axis_y * yy
    band_span = crop_w * axis_x + crop_h * axis_y + 80.0
    band_px = float(anim["band_px"])

    frames: list[np.ndarray] = []
    for index in range(FRAMES):
        pulse = 0.5 - 0.5 * math.cos(2 * math.pi * index / FRAMES)
        band_center = -40.0 + band_span * pulse
        sheen = np.exp(-((coordinate - band_center) / band_px) ** 2).astype(
            np.float32
        ) * base_alpha
        strength = (
            (anim["glint_rim"] * rim[..., None] + anim["glint_base"]
             + anim["glint_band"] * sheen[..., None])
            * pulse
            * base_alpha[..., None]
        )
        rgb = np.clip(
            shaded
            + (sheen_rgb - shaded) * strength
            + rim[..., None] * rim_rgb * pulse * base_alpha[..., None],
            0, 255,
        )
        frames.append(
            np.dstack([np.round(rgb), frame_alpha8]).astype(np.uint8)
        )

    # Аура: ореол вдоль всего силуэта — от хвоста до кончика крыла.
    ax0, ay0, ax1, ay1 = config["aura_crop"]
    alpha = alpha8[ay0:ay1, ax0:ax1].astype(np.float32) / 255.0
    # Подсветка +15 % яркости (амплитуда218 вместо190) и +5 % размера
    # (радиусы размытия11,55/31,5 вместо11/30) — по запросу.
    near = cv2.GaussianBlur(alpha, (0, 0), 11.55)
    far = cv2.GaussianBlur(alpha, (0, 0), 31.5)
    halo = np.clip(1.22 * near + 0.72 * far, 0, 1) ** 1.32
    aura_alpha = np.clip(halo * 218.0, 0, 218).astype(np.uint8)
    aura = np.zeros((ay1 - ay0, ax1 - ax0, 4), dtype=np.uint8)
    aura[:, :, 0] = int(glow["aura"][0])
    aura[:, :, 1] = int(glow["aura"][1])
    aura[:, :, 2] = int(glow["aura"][2])
    aura[:, :, 3] = aura_alpha
    aura[aura_alpha == 0, :3] = 0
    return frames, aura


def manifest_entries() -> dict[str, str]:
    return {
        path.name: sha256(path)
        for path in sorted(DEFAULT_OUTPUT.iterdir(), key=lambda item: item.name)
        if path.is_file() and path.name != "SHA256SUMS"
    }


def write_manifest() -> None:
    entries = manifest_entries()
    text = "".join(f"{digest}  {name}\n" for name, digest in entries.items())
    (DEFAULT_OUTPUT / "SHA256SUMS").write_text(text, encoding="utf-8")


def check_manifest() -> None:
    manifest = DEFAULT_OUTPUT / "SHA256SUMS"
    if not manifest.is_file():
        raise RuntimeError("Missing assets/plymouth/SHA256SUMS")
    recorded: dict[str, str] = {}
    for line in manifest.read_text(encoding="utf-8").splitlines():
        digest, separator, name = line.partition("  ")
        if not separator or len(digest) != 64 or not name or name in recorded:
            raise RuntimeError(f"Malformed SHA256SUMS line: {line!r}")
        recorded[name] = digest
    expected = manifest_entries()
    if recorded != expected:
        raise RuntimeError("Plymouth SHA256SUMS does not match the source assets")
    print(f"Plymouth manifest check passed: {len(expected)} source files")


def build(output: Path) -> list[str]:
    config = load_config()
    if config["frames"] != FRAMES:
        raise RuntimeError("Frame count mismatch between generator and dragon-fit.json")
    actual_hash = sha256(BACKGROUND)
    if actual_hash != config["wallpaper_sha256"]:
        raise RuntimeError(
            "background.png does not match the registered v2 wallpaper; "
            "refit tools/dragon-fit.json before rebuilding"
        )
    original_bgr = cv2.imread(str(BACKGROUND), cv2.IMREAD_COLOR)
    if original_bgr is None:
        raise RuntimeError(f"Cannot decode {BACKGROUND}")
    height, width = original_bgr.shape[:2]
    if [width, height] != config["wallpaper_size"]:
        raise RuntimeError(f"Unexpected background dimensions: {width}x{height}")
    original = cv2.cvtColor(original_bgr, cv2.COLOR_BGR2RGB).astype(np.float32)
    alpha8 = dragon_matte(config, width, height)
    clean = reconstruct_clean_background(original, alpha8)
    frames, aura = render_frames(original, alpha8, config)

    output.mkdir(parents=True, exist_ok=True)
    Image.fromarray(clean, "RGB").save(output / "background-clean.png", optimize=True)
    for index, frame in enumerate(frames):
        Image.fromarray(frame, "RGBA").save(
            output / f"dragon-{index:02d}.png", optimize=True
        )
    Image.fromarray(aura, "RGBA").save(output / "dragon-aura.png", optimize=True)
    return ["background-clean.png", "dragon-aura.png"] + [
        f"dragon-{index:02d}.png" for index in range(FRAMES)
    ]


def check() -> None:
    expected_arrays = {}
    with tempfile.TemporaryDirectory(prefix="kali-dragon-build-") as temporary:
        generated = Path(temporary)
        names = build(generated)
        for name in names:
            with Image.open(generated / name) as image:
                expected_arrays[name] = (image.mode, image.size, np.asarray(image))
    for name, (mode, size, expected) in expected_arrays.items():
        destination = DEFAULT_OUTPUT / name
        if not destination.is_file():
            raise RuntimeError(f"Missing generated asset: {name}")
        with Image.open(destination) as image:
            if image.mode != mode or image.size != size:
                raise RuntimeError(f"Mode/size mismatch in {name}")
            actual = np.asarray(image)
        if not np.array_equal(actual, expected):
            raise RuntimeError(f"Pixel mismatch in {name}; rebuild animation assets")
    print(f"Animation rebuild check passed: {len(expected_arrays)} deterministic PNGs")
    check_manifest()


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT)
    parser.add_argument("--check", action="store_true", help="verify existing PNGs")
    args = parser.parse_args()
    if args.check:
        check()
    else:
        names = build(args.output)
        if args.output.resolve() == DEFAULT_OUTPUT.resolve():
            write_manifest()
        print(f"Generated {len(names)} Plymouth PNGs in {args.output}")


if __name__ == "__main__":
    main()
