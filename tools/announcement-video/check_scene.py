#!/usr/bin/env python3
"""Compares a screenshot of the plain scene (index.html?still=1) with the Rigi night wallpaper in docs/.
Usage: check_scene.py <screenshot.png>      Fails if the pictures differ by more than LIMIT on average."""
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageStat

LIMIT = 6.0  # mean absolute difference per channel (0..255) at 320x180

a = Image.open(Path(__file__).resolve().parents[2] / "docs" / "rigi-moon-night.webp").convert("RGB").resize((320, 180), Image.LANCZOS)
b = Image.open(sys.argv[1]).convert("RGB").resize((320, 180), Image.LANCZOS)
diff = ImageChops.difference(a, b)
mean = sum(ImageStat.Stat(diff).mean) / 3
worst = max(ImageStat.Stat(diff).extrema, key=lambda e: e[1])[1]
print(f"mean difference {mean:.2f} (limit {LIMIT}), largest single difference {worst}")
sys.exit(0 if mean <= LIMIT else 1)
