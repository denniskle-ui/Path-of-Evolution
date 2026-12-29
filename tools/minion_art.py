"""Stand-in pictures for minions that stand still or have no monster picture (assets/sprites/minions).
Small shaded pixel shapes; replaced once drawn pictures exist. Usage: python3 tools/minion_art.py"""
import os
from PIL import Image, ImageDraw

OUT = "assets/sprites/minions/"
W, H = 40, 44


def shade(c, f):
    return tuple(max(0, min(255, int(x * f))) for x in c) + (255,)


def rgb(h):
    return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))


def block(d, box, c):
    x0, y0, x1, y1 = box
    d.rectangle(box, fill=shade(c, 1))
    d.rectangle((x0, y0, x0 + max(1, (x1 - x0) // 4), y1), fill=shade(c, 1.25))
    d.rectangle((x1 - max(1, (x1 - x0) // 4), y0, x1, y1), fill=shade(c, .65))
    d.line((x0, y0, x1, y0), fill=shade(c, 1.45))


def ball(d, box, c):
    x0, y0, x1, y1 = box
    d.ellipse(box, fill=shade(c, .65))
    d.ellipse((x0, y0, x1 - 2, y1 - 2), fill=shade(c, 1))
    w = (x1 - x0) // 3
    d.ellipse((x0 + 2, y0 + 2, x0 + 2 + w, y0 + 2 + w), fill=shade(c, 1.4))


def totem(d, c):
    wood = (120, 80, 48)
    for i, y in enumerate((34, 24, 14)):
        block(d, (14, y, 25, y + 8), wood if i % 2 else c)
        d.rectangle((16, y + 3, 17, y + 4), fill=(20, 14, 20, 255))
        d.rectangle((22, y + 3, 23, y + 4), fill=(20, 14, 20, 255))
    d.polygon([(14, 14), (7, 9), (14, 19)], fill=shade(c, 1.2))
    d.polygon([(25, 14), (32, 9), (25, 19)], fill=shade(c, .8))


def turret(d, c):
    for x in (10, 20, 29):
        d.line((20, 28, x, 42), fill=shade((110, 76, 46), .9), width=3)
    block(d, (12, 20, 27, 28), c)
    block(d, (26, 21, 36, 24), (120, 126, 140))
    d.arc((22, 12, 34, 32), -80, 80, fill=shade((150, 110, 66), 1.1), width=2)


def crystal(d, c):
    for x, top, w in ((20, 6, 7), (11, 20, 5), (29, 17, 5)):
        d.polygon([(x, top), (x - w, top + 9), (x - w + 2, 41), (x, 42)], fill=shade(c, 1.25))
        d.polygon([(x, top), (x + w, top + 9), (x + w - 2, 41), (x, 42)], fill=shade(c, .75))
        d.line((x, top, x, 41), fill=shade(c, 1.6))


def tree(d, c):
    block(d, (17, 24, 23, 42), (104, 72, 44))
    d.line((17, 30, 9, 24), fill=shade((104, 72, 44), 1), width=2)
    d.line((23, 29, 31, 23), fill=shade((104, 72, 44), .8), width=2)
    for b in ((6, 8, 22, 24), (18, 8, 34, 25), (11, 2, 29, 19)):
        ball(d, b, c)
    d.rectangle((18, 31, 19, 32), fill=(250, 230, 120, 255))
    d.rectangle((22, 31, 23, 32), fill=(250, 230, 120, 255))


def volcano(d, c):
    d.polygon([(4, 42), (15, 16), (25, 16), (36, 42)], fill=shade(c, .9))
    d.polygon([(4, 42), (15, 16), (19, 16), (14, 42)], fill=shade(c, 1.25))
    d.ellipse((14, 13, 26, 19), fill=(255, 150, 40, 255))
    d.line((20, 18, 18, 28, 21, 34, 19, 41), fill=(255, 110, 30, 255), width=2)


def puppet(d, c):
    for x in (13, 20, 27):
        d.line((x, 0, 20, 14), fill=(210, 210, 225, 200))
    ball(d, (14, 8, 26, 20), (214, 178, 130))
    block(d, (15, 20, 25, 31), c)
    for a, b in (((15, 22), (9, 30)), ((25, 22), (31, 30)), ((17, 31), (15, 42)), ((23, 31), (25, 42))):
        d.line(a + b, fill=shade((214, 178, 130), .85), width=3)
    d.rectangle((17, 13, 18, 14), fill=(30, 20, 30, 255))
    d.rectangle((22, 13, 23, 14), fill=(30, 20, 30, 255))


def soul(d, c):
    d.polygon([(10, 20), (30, 20), (28, 36), (24, 32), (20, 40), (16, 32), (11, 37)], fill=shade(c, .85))
    ball(d, (9, 8, 31, 30), c)
    d.ellipse((14, 16, 17, 21), fill=(20, 20, 50, 255))
    d.ellipse((22, 16, 25, 21), fill=(20, 20, 50, 255))


def imp(d, c):
    ball(d, (11, 22, 29, 41), c)
    ball(d, (9, 8, 31, 27), c)
    d.polygon([(11, 12), (6, 2), (16, 9)], fill=shade(c, 1.3))
    d.polygon([(29, 12), (34, 2), (24, 9)], fill=shade(c, .8))
    for x in (14, 23):
        d.rectangle((x, 15, x + 3, 19), fill=(255, 245, 200, 255))
        d.rectangle((x + 1, 16, x + 2, 18), fill=(30, 20, 40, 255))


def golem(d, c):
    block(d, (10, 14, 30, 33), c)
    block(d, (14, 4, 26, 14), c)
    block(d, (3, 15, 10, 34), c)
    block(d, (30, 15, 37, 34), c)
    block(d, (11, 33, 18, 42), c)
    block(d, (22, 33, 29, 42), c)
    d.rectangle((16, 8, 18, 9), fill=(120, 230, 255, 255))
    d.rectangle((22, 8, 24, 9), fill=(120, 230, 255, 255))


def blade(d, c):
    d.polygon([(20, 2), (24, 9), (23, 29), (17, 29), (16, 9)], fill=shade(c, 1))
    d.polygon([(20, 2), (16, 9), (17, 29), (20, 29)], fill=shade(c, 1.35))
    d.rectangle((11, 29, 29, 31), fill=(200, 160, 60, 255))
    d.rectangle((18, 32, 22, 39), fill=(110, 70, 50, 255))


def cloud(d, c):
    for b in ((4, 14, 20, 28), (18, 13, 36, 28), (10, 7, 28, 24)):
        ball(d, b, c)
    d.line((20, 27, 16, 33, 22, 34, 18, 42), fill=(255, 240, 110, 255), width=2)


def rock(d, c):
    ball(d, (6, 18, 33, 42), c)
    ball(d, (10, 10, 27, 30), c)
    d.line((18, 14, 15, 26), fill=shade(c, .5))


SHAPES = {
    "rock": (rock, "#8a8070"),
    "totem": (totem, "#c04a3a"), "totem_green": (totem, "#4aa04a"), "totem_blue": (totem, "#4a80c0"), "turret": (turret, "#7a8090"),
    "crystal": (crystal, "#60c8e8"), "oak": (tree, "#4a8a3a"), "willow": (tree, "#80c070"), "thornbush": (tree, "#7a5a8a"),
    "volcano": (volcano, "#6a5048"), "puppet": (puppet, "#a04060"), "soul": (soul, "#a0c0f0"), "imp": (imp, "#9060c0"),
    "elemental": (imp, "#50a0d0"), "golem": (golem, "#8a8478"), "colossus": (golem, "#a08850"), "blade": (blade, "#b8c4d8"),
    "cloud": (cloud, "#606880"), "homunculus": (imp, "#c0d080"), "phoenix_egg": (volcano, "#c06030"), "device": (turret, "#a08050"),
}

os.makedirs(OUT, exist_ok=True)
for name, (draw, colour) in SHAPES.items():
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    draw(ImageDraw.Draw(im), rgb(colour))
    im.save(OUT + name + ".png")
