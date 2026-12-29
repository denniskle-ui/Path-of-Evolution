#!/usr/bin/env python3
"""Draws the stand-in art of the second-wave base classes until Den's AI images replace it:
simple weapon images (data/items "art") and recoloured copies of the existing bare figures.

Usage: python3 tools/standin_art.py

Writes assets/sprites/weapons/<item>.png + icons/, assets/sprites/custom/standin_<class>.png (portrait)
and standin_<class>_battle.png. Real art: import it with ai_sheet_import.py / ai_weapon_import.py,
then point the class's "figure" (data/classes) or the item's "art" at it (without "standin", which marks placeholders for the prompt tool) and drop
the entry here.
"""
import colorsys
import os

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WEAPONS = os.path.join(ROOT, "assets", "sprites", "weapons")
CUSTOM = os.path.join(ROOT, "assets", "sprites", "custom")

# Colour ramps: dark, mid, light.
WOOD = ("#4a2c1c", "#7a4c2c", "#a87444")
DARKWOOD = ("#2c1c20", "#4a3038", "#6e4a50")
IRON = ("#4a4a58", "#80869a", "#c0c8d8")
STEEL = ("#5a6480", "#a0acc8", "#eef4ff")
GOLD = ("#8a5018", "#d89830", "#ffe27a")
LEATHER = ("#3c2018", "#6e3c28", "#9a5c3c")

# Figures: source layer files, HSV range of the clothes (as in data/sprite_layers) and the new colour.
PLATE = ((0.5, 0.9), (0.0, 0.4), (0.3, 1.0))
CLOTH = ((0.18, 0.48), (0.12, 1.0), (0.0, 1.0))
FIGURES = {
    "healer": ("ai_mage_mira.png", "ai_mage_edrin_m_battle.png", CLOTH, dict(hue=0.12, sat=0.25, val=2.1)),
    "spearman": ("ai_warrior_aron.png", "ai_warrior_aron_bare_battle.png", PLATE, dict(hue=0.49, sat_add=0.35, val=0.9)),
    "brawler": ("ai_warrior_aron.png", "ai_warrior_aron_bare_battle.png", PLATE, dict(hue=0.08, sat_add=0.5, val=1.0)),
    "thief": ("ai_archer_lysa.png", "ai_archer_fenn_bare_battle.png", CLOTH, dict(hue=0.75, sat=0.55, val=0.75)),
    "herbalist": ("ai_mage_mira.png", "ai_mage_edrin_m_battle.png", CLOTH, dict(hue=0.1, sat=0.9, val=1.25)),
    "shieldbearer": ("ai_warrior_aron.png", "ai_warrior_aron_bare_battle.png", PLATE, dict(hue=0.62, sat_add=0.3, val=0.8)),
    "axeman": ("ai_warrior_aron.png", "ai_warrior_aron_bare_battle.png", PLATE, dict(hue=0.0, sat_add=0.4, val=0.7)),
    "trapper": ("ai_archer_lysa.png", "ai_archer_fenn_bare_battle.png", CLOTH, dict(hue=0.14, sat=0.8, val=1.3)),
    "greatswordsman": ("ai_warrior_aron.png", "ai_warrior_aron_bare_battle.png", PLATE, dict(hue=0.6, sat=0.3, val=0.62)),
    "knight": ("ai_warrior_aron.png", "ai_warrior_aron_bare_battle.png", PLATE, dict(hue=0.6, sat_add=0.42, val=1.05)),
    "arcane_archer": ("ai_archer_lysa.png", "ai_archer_fenn_bare_battle.png", CLOTH, dict(hue=0.58, sat=0.9, val=1.35)),
    "elementalist": ("ai_mage_mira.png", "ai_mage_edrin_m_battle.png", CLOTH, dict(hue=0.75, sat=0.75, val=1.4)),
    "blood_mage": ("ai_mage_mira.png", "ai_mage_edrin_m_battle.png", CLOTH, dict(hue=0.98, sat=1.1, val=1.0)),
    "spellblade": ("ai_archer_lysa.png", "ai_archer_fenn_bare_battle.png", CLOTH, dict(hue=0.8, sat=0.85, val=1.3)),
    "duelist": ("ai_archer_lysa.png", "ai_archer_fenn_bare_battle.png", CLOTH, dict(hue=0.98, sat=0.95, val=1.15)),
    "dragoon": ("ai_warrior_aron.png", "ai_warrior_aron_bare_battle.png", PLATE, dict(hue=0.48, sat_add=0.3, val=0.95)),
    "monk": ("ai_warrior_aron.png", "ai_warrior_aron_bare_battle.png", PLATE, dict(hue=0.1, sat=1.0, val=1.35)),
    "poisoner": ("ai_mage_mira.png", "ai_mage_edrin_m_battle.png", CLOTH, dict(hue=0.24, sat=0.9, val=0.85)),
    "guardian": ("ai_warrior_aron.png", "ai_warrior_aron_bare_battle.png", PLATE, dict(hue=0.6, sat=0.35, val=1.3)),
    "shadow_runner": ("ai_archer_lysa.png", "ai_archer_fenn_bare_battle.png", CLOTH, dict(hue=0.74, sat=0.6, val=0.7)),
    "fencer": ("ai_archer_lysa.png", "ai_archer_fenn_bare_battle.png", CLOTH, dict(hue=0.61, sat=1.0, val=1.25)),
}


def recolor(src, dst, group, to):
    img = Image.open(src).convert("RGBA")
    px = img.load()
    hue, sat, val = group
    for y in range(img.height):
        for x in range(img.width):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
            if hue[0] <= h <= hue[1] and sat[0] <= s <= sat[1] and val[0] <= v <= val[1]:
                s = min(1.0, s * to.get("sat", 1.0) + to.get("sat_add", 0.0))
                v = min(1.0, v * to.get("val", 1.0))
                px[x, y] = tuple(round(c * 255) for c in colorsys.hsv_to_rgb(to["hue"], s, v)) + (a,)
    img.save(dst)


def sling(band, pouch):
    img = Image.new("RGBA", (9, 14), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.line([(4, 13), (4, 7)], fill=band[1], width=2)
    d.line([(4, 7), (1, 2)], fill=band[1])
    d.line([(4, 7), (7, 2)], fill=band[2])
    d.line([(1, 2), (7, 2)], fill=pouch[1])
    d.rectangle([3, 1, 5, 3], fill=pouch[2], outline=pouch[0])
    return img, (4, 11)


def knuckles(ramp, claws=False):
    n = 13 if claws else 9
    img = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    y0 = n - 9
    d.rectangle([1, y0 + 3, 6, y0 + 7], fill=ramp[1], outline=ramp[0])
    d.line([(2, y0 + 3), (5, y0 + 3)], fill=ramp[2])
    if claws:
        for i in range(3):
            d.line([(3 + i * 2, y0 + 2 + i), (7 + i * 2, i * 2)], fill=STEEL[2 if i != 1 else 1])
    else:
        for x in (2, 4, 6):
            d.point((x, y0 + 2), ramp[2])
    return img, (4, y0 + 5)


ACID = ("#1f6a68", "#4ad0b0", "#c0fff0")
VIOLET = ("#4a2470", "#a060d8", "#e8c0ff")

ITEMS = {
    "worn_knuckles": lambda: knuckles(LEATHER),
    "iron_knuckles": lambda: knuckles(IRON),
    "tiger_claws": lambda: knuckles(GOLD, True),
    "old_sling": lambda: sling(WOOD, LEATHER),
    "hunter_sling": lambda: sling(DARKWOOD, IRON),
    "viper_sling": lambda: sling(ACID, VIOLET),
}


def main():
    for name, make in ITEMS.items():
        img, grip = make()
        box = img.getbbox()
        img = img.crop(box)
        grip = [grip[0] - box[0], grip[1] - box[1]]
        img.save(os.path.join(WEAPONS, name + ".png"))
        icon = img
        if max(img.size) > 18:
            icon = img.resize([max(1, round(s * 18 / max(img.size))) for s in img.size], Image.LANCZOS)
        elif max(img.size) < 9:
            icon = img.resize([s * 2 for s in img.size], Image.NEAREST)
        icon.save(os.path.join(WEAPONS, "icons", name + ".png"))
        print(name, list(img.size), grip)
    for cls, (portrait, battle, group, to) in FIGURES.items():
        recolor(os.path.join(CUSTOM, portrait), os.path.join(CUSTOM, "standin_%s.png" % cls), group, to)
        recolor(os.path.join(CUSTOM, battle), os.path.join(CUSTOM, "standin_%s_battle.png" % cls), group, to)


if __name__ == "__main__":
    main()
