"""Bake the game's original flame, masonry dust and fracture textures. Requires NumPy, SciPy and Pillow."""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy.ndimage import map_coordinates

out = Path(__file__).resolve().parents[2] / "MiniStreetCity"
rng = np.random.default_rng(5813)


def noise(x, y, fx, fy):
    grid = rng.random((fy + 4, fx + 4))
    return np.clip(map_coordinates(grid, [1 + y * fy, 1 + x * fx], order=3, mode="nearest"), 0, 1)


def texture(name, color, alpha):
    pixels = np.dstack((color, np.clip(alpha, 0, 1) * 255))
    Image.fromarray(np.uint8(np.clip(pixels, 0, 255))).save(out / (name + ".png"), optimize=True)


y, x = np.mgrid[0:128, 0:384] / np.array([127, 383])[:, None, None]
large = noise(x, y, 9, 4)
grain = noise(x, y, 26, 9)
cross = abs(2 * y - 1 + (large - 0.5) * x * 0.36)
width = 0.06 + 0.86 * x**0.77
heat = np.clip(1 - cross / width + (large - 0.5) * 0.85 + (grain - 0.5) * 0.42, 0, 1)
fade = np.minimum(1, x * 48) * np.clip((1 - x) * 4.5 + large - 0.62, 0, 1)
texture("boss-flame", np.stack([248 + heat * 7, 64 + 186 * heat, 19 + 170 * heat**3], -1),
        heat**0.65 * fade * np.clip((1 - cross) * 8, 0, 1) * np.minimum(1, (1 - x) * 32))

y, x = np.mgrid[0:160, 0:160] / 159
large = noise(x, y, 5, 5)
grain = noise(x, y, 16, 16)
r = np.hypot(2 * x - 1, 2 * y - 1)
density = np.clip(1 - r + (large - 0.5) * 0.64 + (grain - 0.5) * 0.21, 0, 1)
shade = 0.76 + 0.32 * large + 0.09 * grain
texture("masonry-dust", np.array([184, 173, 154]) * shade[:, :, None],
        density**0.9 * np.clip((1 - r) * 6, 0, 1))

size = 384
lines = Image.new("L", (size, size))
pen = ImageDraw.Draw(lines)


def fissure(start, angle, reach, width, branching):
    p = np.asarray(start, dtype=float)
    for t in range(reach):
        angle += rng.normal(0, 0.21)
        q = p + rng.uniform(4.4, 7.4) * np.array([np.cos(angle), np.sin(angle)])
        pen.line([tuple(p), tuple(q)], fill=int(240 - 3 * t), width=max(1, round(width * (1 - t / reach))))
        if branching and t in (3, 8, 14):
            fissure(q, angle + rng.choice([-1, 1]) * rng.uniform(0.45, 1.0), max(3, (reach-t)//2), 2, False)
        p = q


for angle in np.linspace(0, 2*np.pi, 11, endpoint=False):
    fissure((192, 192), angle + rng.uniform(-0.18, 0.18), int(rng.integers(16, 28)), 4, True)
y, x = np.mgrid[0:size, 0:size] / (size - 1)
r = np.hypot(2*x-1, 2*y-1)
pits = noise(x, y, 24, 24)
edge = np.clip((1-r)*9, 0, 1)
line = np.asarray(lines.filter(ImageFilter.GaussianBlur(.52))) / 255
spall = np.clip((0.26-r)*5 + pits-0.52, 0, 1) * (0.5 + pits*.5)
chip = np.array([109, 94, 80]) * (0.67 + pits[:, :, None] * 0.63)
color = chip * (1 - line[:, :, None]*.77)
texture("facade-fracture", color, np.maximum(line, spall)*edge)
soot = np.clip((0.84-r)*1.5 + (noise(x, y, 8, 8)-.5)*.65, 0, .94)
texture("facade-scorch", np.array([47, 40, 34]) * (0.6 + pits[:, :, None]*.85),
        np.maximum(soot, line)*edge)

# Four separated brackets keep the wall visible under the incoming-strike indicator.
reticle = Image.new("RGBA", (128, 128))
draw = ImageDraw.Draw(reticle)
for angle in (0, 90, 180, 270):
    draw.arc((8, 8, 119, 119), angle + 25, angle + 65, fill=(255,181,83,215), width=4)
reticle.resize((64,64), Image.Resampling.LANCZOS).save(out / "boss-strike-warning.png")
