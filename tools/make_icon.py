#!/usr/bin/env python3
"""Draws the app icon (1024 px, no transparency): a rose gradient with a white
progress ring and a dumbbell, the two halves of the app (food and training)."""
import math
import pathlib
from PIL import Image, ImageDraw

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "Rashaqa" / "Resources" / "Assets.xcassets" / "AppIcon.appiconset" / "AppIcon-1024.png"

S = 4096  # draw large, scale down for smooth edges
top = (240, 98, 132)
bottom = (176, 38, 86)

col = Image.new("RGB", (1, S))
for y in range(S):
    t = y / (S - 1)
    col.putpixel((0, y), tuple(round(top[i] + (bottom[i] - top[i]) * t) for i in range(3)))
img = col.resize((S, S))

d = ImageDraw.Draw(img)
cx, cy = S / 2, S / 2

# soft light disc behind the ring
glow = Image.new("L", (S, S), 0)
ImageDraw.Draw(glow).ellipse((cx - 1500, cy - 1500, cx + 1500, cy + 1500), fill=38)
img.paste((255, 255, 255), (0, 0), glow)

# ring track and progress arc (three quarters)
r, w = 1250, 270
d.ellipse((cx - r, cy - r, cx + r, cy + r), outline=(255, 214, 226), width=w)
start, end = -90, 200
d.arc((cx - r, cy - r, cx + r, cy + r), start=start, end=end, fill=(255, 255, 255), width=w)
for ang in (start, end):  # round caps
    a = math.radians(ang)
    ex, ey = cx + (r - w / 2) * math.cos(a), cy + (r - w / 2) * math.sin(a)
    d.ellipse((ex - w / 2, ey - w / 2, ex + w / 2, ey + w / 2), fill=(255, 255, 255))

# dumbbell
white = (255, 255, 255)
bar_h = 150
d.rounded_rectangle((cx - 640, cy - bar_h / 2, cx + 640, cy + bar_h / 2), radius=bar_h / 2, fill=white)
for side in (-1, 1):
    x0 = cx + side * 470
    d.rounded_rectangle((x0 - 115, cy - 430, x0 + 115, cy + 430), radius=110, fill=white)
    x1 = cx + side * 700
    d.rounded_rectangle((x1 - 95, cy - 290, x1 + 95, cy + 290), radius=90, fill=white)

img = img.resize((1024, 1024), Image.LANCZOS)
OUT.parent.mkdir(parents=True, exist_ok=True)
img.save(OUT, optimize=True)
print("icon:", OUT)
