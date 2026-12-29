#!/usr/bin/env python3
"""Cuts the backgrounds of the team page out of the town in the evening: assets/town/team_scenes.png,
one scene per team below each other. A little out of focus and darker, so that the figures in front stand out.

Usage: python3 tools/team_scenes.py
"""
import os

from PIL import Image, ImageEnhance, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))) + "/assets/town/"
SIZE = (560, 236)
# Middle of each scene in the town picture: square, lower lane, bridge, gate, seal pillar behind the houses.
SPOTS = [(1700, 850), (2480, 1190), (960, 960), (1690, 1390), (2010, 680)]


def main():
    town = Image.open(ROOT + "town_evening.webp").convert("RGB")
    out = Image.new("RGB", (SIZE[0], SIZE[1] * len(SPOTS)))
    for i, (x, y) in enumerate(SPOTS):
        part = town.crop((x - SIZE[0] // 2, y - SIZE[1] // 2, x + SIZE[0] // 2, y + SIZE[1] // 2))
        part = ImageEnhance.Brightness(part.filter(ImageFilter.GaussianBlur(1.1))).enhance(1.05)
        out.paste(part, (0, i * SIZE[1]))
    out.save(ROOT + "team_scenes.png")


if __name__ == "__main__":
    main()
