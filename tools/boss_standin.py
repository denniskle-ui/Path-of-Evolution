"""Stand-in sheets for bosses whose own pictures are still missing (prompts BO-GK, BO-BG):
the goblin king is the goblin brute, broader and with a crown; the tree spirit is a tree of the
Greenwood with a face. Usage: python3 tools/boss_standin.py"""
import os
from PIL import Image, ImageDraw, ImageEnhance

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "assets/sprites/monsters")

GOLD, LIGHT, DARK = (232, 180, 52), (255, 232, 130), (120, 76, 22)
# top of the head in every picture of the goblin brute (row by row)
HEADS = [[(52, 21), (54, 21), (53, 21)], [(47, 22)],
         [(53, 23), (51, 20), (52, 22), (50, 20)], [(47, 22), (49, 21), (47, 21), (49, 21)],
         [(53, 24), (54, 26), (53, 22)], [(50, 25), (50, 25), (47, 22)], [(47, 21)], [(54, 30), None]]


def crown(d, x, y):
    d.rectangle((x - 8, y - 1, x + 8, y + 3), fill=DARK)
    d.rectangle((x - 7, y, x + 7, y + 2), fill=GOLD)
    for i, px in enumerate((-7, -3, 1, 5)):
        top = y - (6 if i in (1, 2) else 5)
        d.rectangle((x + px - 1, top - 1, x + px + 3, y - 1), fill=DARK)
        d.rectangle((x + px, top, x + px + 1, y), fill=GOLD)
        d.point((x + px, top), fill=LIGHT)
    d.point((x, y + 1), fill=(200, 50, 60))
    d.point((x - 5, y + 1), fill=LIGHT)


def goblin_king():
    src = Image.open(os.path.join(ROOT, "assets/sprites/monsters/ai_goblin_brute.png")).convert("RGBA")
    out = Image.new("RGBA", (120 * 4, src.height))
    for r, row in enumerate(HEADS):
        for f, head in enumerate(row):
            cell = src.crop((f * 96, r * 64, f * 96 + 96, r * 64 + 64)).resize((120, 64), Image.NEAREST)
            d = ImageDraw.Draw(cell)
            if head:
                crown(d, round(head[0] * 1.25), head[1])
            else:
                crown(d, 104, 60)  # it rolled off
            out.paste(cell, (f * 120, r * 64))
    out.save(os.path.join(OUT, "standin_goblin_king.png"), optimize=True)


def sheared(im, lean):
    """The crown of the tree moves by `lean` pixels, the roots stay."""
    out = Image.new("RGBA", im.size)
    for y in range(im.height):
        k = max(0.0, (im.height - 14 - y) / im.height)
        out.paste(im.crop((0, y, im.width, y + 1)), (round(lean * k), y))
    return out


def tree_spirit():
    deco = Image.open(os.path.join(ROOT, "assets/terrain/green_forest_deco_big.png")).convert("RGBA")
    columns = deco.width // 96
    i = 5  # tree_ancient
    tree = Image.new("RGBA", (128, 100))
    tree.paste(deco.crop((i % columns * 96, i // columns * 100, i % columns * 96 + 96, i // columns * 100 + 100)), (16, 0))

    def face(im, mood):
        im = im.copy()
        d = ImageDraw.Draw(im)
        bark, glow, core = (46, 26, 18), (255, 176, 48), (255, 240, 160)
        for x, s in ((57, 1), (67, -1)):
            d.rectangle((x - 1, 62, x + 5, 67), fill=bark)
            if mood == "shut":
                d.line((x, 65, x + 4, 65), fill=(150, 90, 40))
                continue
            d.rectangle((x, 64, x + 4, 66), fill=glow)
            d.rectangle((x + 1, 64, x + 3, 65), fill=core)
            d.point((x + (0 if s > 0 else 4), 63), fill=bark)
            d.point((x + (4 if s > 0 else 0), 64), fill=bark)
        d.polygon([(59, 72), (70, 72), (68, 78 if mood == "roar" else 75), (61, 78 if mood == "roar" else 75)], fill=bark)
        if mood == "roar":
            d.rectangle((62, 74, 67, 76), fill=glow)
        for x in (61, 65, 68):
            d.point((x, 72), fill=(170, 120, 70))
        return im

    calm, roar, shut = (face(tree, m) for m in ("calm", "roar", "shut"))
    rows = [[sheared(calm, n) for n in (0, 2, 0, -2)],
            [sheared(calm, n) for n in (-4, 0, 4, 0)],
            [sheared(roar, n) for n in (-10, 16, 5)],
            [ImageEnhance.Brightness(sheared(shut, -8)).enhance(1.3)],
            [ImageEnhance.Color(sheared(shut, -6)).enhance(0.6), ImageEnhance.Brightness(ImageEnhance.Color(sheared(shut, -12)).enhance(0.2)).enhance(0.8)]]
    out = Image.new("RGBA", (128 * 4, 100 * len(rows)))
    for r, row in enumerate(rows):
        for f, im in enumerate(row):
            out.paste(im, (f * 128, r * 100))
    out.save(os.path.join(OUT, "standin_tree_spirit.png"), optimize=True)


if __name__ == "__main__":
    goblin_king()
    tree_spirit()
