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
RUST = ("#4a3430", "#86604c", "#b89478")
STEEL = ("#5a6480", "#a0acc8", "#eef4ff")
GOLD = ("#8a5018", "#d89830", "#ffe27a")
SHADOW = ("#241a38", "#5a3f8a", "#a880e0")
LEATHER = ("#3c2018", "#6e3c28", "#9a5c3c")
GLASS = ("#5a8098", "#a8d0e0", "#f0fcff")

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


class Canvas:
    """Weapons lie on the diagonal: position t along it (0 = butt bottom-left), offset o across."""

    def __init__(self, n):
        self.n = n
        self.img = Image.new("RGBA", (n, n), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.img)

    def at(self, t, o=0.0):
        return (t + o / 2, self.n - 1 - t + o / 2)

    def bar(self, t0, t1, ramp, wide=False):
        for t in range(t0, t1 + 1):
            x, y = t, self.n - 1 - t
            self.put(x, y, ramp[1])
            self.put(x + 1, y, ramp[0])
            if wide:
                self.put(x, y - 1, ramp[2])

    def put(self, x, y, c):
        if 0 <= x < self.n and 0 <= y < self.n:
            self.d.point((x, y), c)

    def blade(self, t0, t1, half, ramp):
        """Leaf blade: light upper half, dark lower half."""
        mid = t0 + (t1 - t0) * 0.35
        self.d.polygon([self.at(t0), self.at(mid, -half), self.at(t1), self.at(mid, half)], fill=ramp[1], outline=ramp[0])
        self.d.line([self.at(t0 + 1), self.at(t1)], fill=ramp[2])

    def cross(self, t, half, ramp):
        self.d.line([self.at(t, -half), self.at(t, half)], fill=ramp[1], width=1)
        x, y = self.at(t, half)
        self.put(round(x), round(y), ramp[0])
        x, y = self.at(t, -half)
        self.put(round(x), round(y), ramp[2])

    def orb(self, t, r, ramp):
        x, y = self.at(t)
        self.d.ellipse([x - r, y - r, x + r, y + r], fill=ramp[1], outline=ramp[0])
        self.put(round(x - r / 2), round(y - r / 2), ramp[2])


def spear(n, shaft, head, size=6, wings=None):
    c = Canvas(n)
    c.bar(0, n - size - 1, shaft)
    if wings:
        c.cross(n - size - 3, 8, wings)
        c.cross(n - size - 2, 5, wings)
    c.cross(n - size - 1, 3, LEATHER)
    c.blade(n - size - 1, n - 1, 5, head)
    return c.img, (n // 3, n - 1 - n // 3)


def staff(n, shaft, orb, ring=None):
    c = Canvas(n)
    c.bar(0, n - 6, shaft)
    if ring:
        c.cross(n - 8, 7, ring)
        c.cross(n - 7, 5, ring)
    c.orb(n - 5, 3, orb)
    return c.img, (n * 2 // 5, n - 1 - n * 2 // 5)


def rapier(blade, guard):
    c = Canvas(24)
    c.bar(0, 3, LEATHER)
    for t in range(5, 24):
        c.put(t, 23 - t, blade[2] if t % 5 else blade[1])
        if t < 17:
            c.put(t + 1, 23 - t, blade[0])
    c.orb(5, 2.5, guard)
    c.cross(5, 7, guard)
    return c.img, (3, 20)


def dagger(blade, guard):
    c = Canvas(14)
    c.bar(0, 3, LEATHER)
    c.blade(4, 13, 4, blade)
    c.cross(4, 5, guard)
    return c.img, (2, 11)


def mace(n, shaft, head):
    c = Canvas(n)
    c.bar(0, n - 6, shaft)
    c.orb(n - 5, 4, head)
    for t, o in ((n - 9, 0), (n - 1, 0), (n - 5, -9), (n - 5, 9)):
        x, y = c.at(t, o)
        c.put(round(x), round(y), head[2])
    return c.img, (4, n - 5)


def axe(n, shaft, blade, double=False):
    c = Canvas(n)
    top = n - 4
    for side in (1, -1) if double else (1,):
        c.d.polygon([c.at(top - 6, side), c.at(top - 9, side * 10), c.at(top + 1, side * 12), c.at(top + 1, side)], fill=blade[1], outline=blade[0])
        c.d.line([c.at(top - 9, side * 10), c.at(top + 1, side * 12)], fill=blade[2])
    c.bar(0, n - 3, shaft)
    return c.img, (4, n - 5)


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


def flask(glass, liquid, cork, round_body=True):
    img = Image.new("RGBA", (9, 12), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    if round_body:
        d.ellipse([0, 4, 8, 11], fill=liquid[1], outline=glass[0])
        d.line([(2, 6), (6, 6)], fill=glass[1])
        d.line([(2, 9), (6, 9)], fill=liquid[0])
    else:
        d.rectangle([2, 4, 6, 11], fill=liquid[1], outline=glass[0])
        d.line([(3, 5), (5, 5)], fill=glass[1])
    d.rectangle([3, 1, 5, 4], fill=glass[1], outline=glass[0])
    d.line([(3, 0), (5, 0)], fill=cork[1])
    d.point((3, 7), glass[2])
    return img, (4, 6)


def lantern(metal, light, crown=False):
    """Hangs from the hand: grip = top of the handle."""
    img = Image.new("RGBA", (9, 14), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.arc([2, 0, 6, 6], 180, 360, fill=metal[1])
    d.polygon([(4, 3), (1, 5), (7, 5)], fill=metal[2], outline=metal[0])
    d.rectangle([1, 6, 7, 11], fill=light[0], outline=metal[0])
    d.rectangle([3, 7, 5, 11], fill=light[1])
    d.line([(4, 8), (4, 10)], fill=light[2])
    d.rectangle([0, 12, 8, 13], fill=metal[1], outline=metal[0])
    if crown:
        for x in (0, 8):
            d.line([(x, 4), (x, 6)], fill=metal[2])
    return img, (4, 0)


GREEN = ("#1f6a3a", "#4fc06a", "#b0ffc0")
ACID = ("#1f6a68", "#4ad0b0", "#c0fff0")
VIOLET = ("#4a2470", "#a060d8", "#e8c0ff")
RED = ("#6a1820", "#d04848", "#ffb0a0")
CANDLE = ("#6a3c18", "#e09038", "#ffe8a0")
SPIRIT = ("#1c4a5c", "#58c8d8", "#e0ffff")
BONE = ("#6a6070", "#c8c0b8", "#fffcf0")
HOLY = ("#b07820", "#ffe27a", "#ffffff")

ITEMS = {
    "old_spear": lambda: spear(32, WOOD, RUST),
    "iron_spear": lambda: spear(34, WOOD, IRON, 8),
    "winged_spear": lambda: spear(35, DARKWOOD, STEEL, 9, GOLD),
    "long_pike": lambda: spear(42, DARKWOOD, STEEL, 8),
    "old_staff": lambda: staff(29, WOOD, ("#4a3a30", "#9a8a70", "#d8c8a8")),
    "silver_staff": lambda: staff(30, IRON, HOLY),
    "sun_staff": lambda: staff(31, GOLD, HOLY, GOLD),
    "old_rapier": lambda: rapier(RUST, RUST),
    "steel_rapier": lambda: rapier(STEEL, IRON),
    "duelist_rapier": lambda: rapier(STEEL, GOLD),
    "rusty_dagger": lambda: dagger(RUST, RUST),
    "steel_dagger": lambda: dagger(STEEL, IRON),
    "shadow_dagger": lambda: dagger(SHADOW, DARKWOOD),
    "worn_knuckles": lambda: knuckles(LEATHER),
    "iron_knuckles": lambda: knuckles(IRON),
    "tiger_claws": lambda: knuckles(GOLD, True),
    "old_mace": lambda: mace(20, WOOD, RUST),
    "iron_mace": lambda: mace(21, WOOD, IRON),
    "guardian_mace": lambda: mace(22, DARKWOOD, GOLD),
    "wood_axe": lambda: axe(22, WOOD, RUST),
    "battle_axe": lambda: axe(24, WOOD, IRON),
    "berserker_axe": lambda: axe(26, DARKWOOD, STEEL, True),
    "old_sling": lambda: sling(WOOD, LEATHER),
    "hunter_sling": lambda: sling(DARKWOOD, IRON),
    "viper_sling": lambda: sling(ACID, VIOLET),
    "glass_vial": lambda: flask(GLASS, GREEN, WOOD, False),
    "acid_bottle": lambda: flask(GLASS, ACID, WOOD),
    "brass_flask": lambda: flask(GOLD, VIOLET, WOOD),
    "rusty_lantern": lambda: lantern(RUST, CANDLE),
    "steel_lantern": lambda: lantern(IRON, SPIRIT),
    "spirit_lantern": lambda: lantern(BONE, SPIRIT, True),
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
