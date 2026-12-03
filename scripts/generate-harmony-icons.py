#!/usr/bin/env python3
"""Generate HarmonyOS layered-icon assets for Folio from public/icon-192.png.

HarmonyOS layered icons need two 1024x1024 layers:
  background.png  - opaque layer, drawn underneath
  foreground.png  - transparent layer holding the glyph, drawn on top
plus a splash icon (startWindowIcon).

Folio only ships a 192x192 raster icon, so we upscale with LANCZOS and derive
the foreground alpha from the distance to the measured background colour. The
result composites back to the original artwork pixel-for-pixel (the source's
dark canvas is a flat colour, which is what the background layer reproduces).

Usage:  python3 scripts/generate-harmony-icons.py
Requires: Pillow
"""

from __future__ import annotations

import math
import shutil
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "public" / "icon-192.png"

CANVAS = 1024
# Measured mean of the source canvas (23.6, 24.1, 28.5) -> #18181d
BACKGROUND = (24, 24, 29)

TARGETS = [
    ROOT / "harmony" / "AppScope" / "resources" / "base" / "media",
    ROOT / "harmony" / "entry" / "src" / "main" / "resources" / "base" / "media",
]

# Alpha ramp: everything within NOISE of the background is fully transparent,
# so the solid background layer shows through; the soft drop shadow that the
# artwork carries fades in between NOISE and FULL.
NOISE = 2.0
FULL = 10.0


def smoothstep(edge0: float, edge1: float, x: float) -> float:
    if x <= edge0:
        return 0.0
    if x >= edge1:
        return 1.0
    t = (x - edge0) / (edge1 - edge0)
    return t * t * (3.0 - 2.0 * t)


def build_foreground() -> Image.Image:
    """Upscaled artwork on a transparent canvas, shadow preserved as alpha."""
    source = Image.open(SRC).convert("RGB")
    scaled = source.resize((CANVAS, CANVAS), Image.LANCZOS)
    src_px = scaled.load()

    alpha = Image.new("L", (CANVAS, CANVAS), 0)
    alpha_px = alpha.load()
    br, bg_, bb = BACKGROUND
    for y in range(CANVAS):
        for x in range(CANVAS):
            r, g, b = src_px[x, y]
            dist = math.sqrt((r - br) ** 2 + (g - bg_) ** 2 + (b - bb) ** 2)
            alpha_px[x, y] = int(round(255 * smoothstep(NOISE, FULL, dist)))

    foreground = scaled.convert("RGBA")
    foreground.putalpha(alpha)
    return foreground


def build_background() -> Image.Image:
    return Image.new("RGB", (CANVAS, CANVAS), BACKGROUND)


def build_splash(background: Image.Image, foreground: Image.Image) -> Image.Image:
    composed = background.convert("RGBA").copy()
    composed.alpha_composite(foreground)
    return composed.resize((512, 512), Image.LANCZOS)


def main() -> None:
    foreground = build_foreground()
    background = build_background()
    splash = build_splash(background, foreground)

    for target in TARGETS:
        target.mkdir(parents=True, exist_ok=True)
        written = []
        for name, image in (("background.png", background), ("foreground.png", foreground)):
            image.save(target / name, optimize=True)
            written.append(name)
        # Only the entry module declares a startWindowIcon.
        if "entry" in target.parts:
            splash.save(target / "startIcon.png", optimize=True)
            written.append("startIcon.png")
        print(f"wrote {target.relative_to(ROOT)}: {', '.join(written)}")

    print("sizes:", {p.name: f"{p.stat().st_size / 1024:.0f} KiB" for p in TARGETS[1].glob("*.png")})


if __name__ == "__main__":
    main()
