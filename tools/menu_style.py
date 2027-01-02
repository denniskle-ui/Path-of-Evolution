#!/usr/bin/env python3
"""Paints the pieces of the menu style (docs/entwuerfe/menue_stil_final.jpg) into assets/ui/style and the two
fonts into assets/fonts: menu_style.py [--fonts folder with Alegreya[wght].ttf and AlegreyaSC-Bold.ttf]

Every piece is one picture pixel = three units of a phone page 540 wide. StyleArt (src/presentation/ui/style_art.gd)
cuts sheets and leather into corners, edges and middle. `sheet`, `strip` and `leather` are almost white and get their
colour in the game."""
import argparse
import math
import os
import random
import zlib

import numpy as np
from PIL import Image, ImageChops, ImageDraw

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
OUT = os.path.join(ROOT, 'assets/ui/style')
ART = os.path.join(ROOT, 'assets')
rng = np.random.default_rng(4)


def hx(h):
    return np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)], float)


def smooth(h, w, s):
    g = rng.random((h // s + 2, w // s + 2))
    im = Image.fromarray((g * 255).astype('uint8')).resize((w + s, h + s), Image.BILINEAR).crop((0, 0, w, h))
    return np.array(im) / 255 - .5


def inside(w, h, r):
    "distance of every pixel to the edge of a rounded field"
    y, x = np.mgrid[0:h, 0:w] + .5
    qx, qy = np.abs(x - w / 2) - w / 2 + r, np.abs(y - h / 2) - h / 2 + r
    return r - np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) - np.minimum(np.maximum(qx, qy), 0)


def rgba(a, mask):
    return Image.fromarray(np.dstack([np.clip(a, 0, 255), mask * 255.]).astype('uint8'))


def paper(w, h, base, r, rough, edge, fade=5., amp=.10, line='#3b2616', ink=None, folds=False):
    "a sheet with an uneven edge, darker towards it"
    d = inside(w, h, r) - rough * (smooth(h, w, 9) + .5) * 1.6 - rough * rng.random((h, w)) * .35
    n = smooth(h, w, 26) * amp + smooth(h, w, 8) * amp * .7 + rng.normal(0, .010, (h, w))
    n -= edge * np.exp(-np.maximum(d, 0) / fade) * (1 + smooth(h, w, 14) * 1.2)
    a = hx(base) * (1 + np.round(n * 30)[..., None] / 30)
    for _ in range(w * h // 300):
        y, x = rng.integers(h), rng.integers(w)
        a[y, x:x + int(rng.integers(1, 5))] *= .94
    if folds:
        for q in (w // 3, 2 * w // 3):
            a[:, q] *= .88
            a[:, q + 1] *= 1.06
        for q in (h // 3, 2 * h // 3):
            a[q] *= .88
            a[q + 1] *= 1.06
    if ink is not None:
        a = a * (1 - ink[..., None]) + hx('#6b4526') * ink[..., None]
    a[(d > 0) & (d < 1.1)] = hx(line)
    return rgba(a, d > 0)


def leather(w, h, base, r, stitch=None, seam=3):
    d = inside(w, h, r)
    n = smooth(h, w, 30) * .14 + smooth(h, w, 3) * .12 + rng.normal(0, .02, (h, w)) - .30 * np.exp(-np.maximum(d, 0) / 4)
    a = hx(base) * (1 + np.round(n * 26)[..., None] / 26)
    a[(d > 0) & (d < 1.2)] = hx('#160d08')
    a[(d >= 1.2) & (d < 2.2)] *= 1.4
    if stitch:
        y, x = np.mgrid[0:h, 0:w]
        on = ((x + y) % 6) < 4
        a[(d >= seam) & (d < seam + 1) & on] = hx(stitch)
    return rgba(a, d > 0)


def field(w, base, glow, r, rim='#e0c48a', shine='#f6e3b4'):
    "a place for a thing: round or with round corners"
    d = inside(w, w, r)
    y, x = np.mgrid[0:w, 0:w]
    q = np.round(np.clip(np.hypot(x - w / 2, y - w * .45) / (w * .62), 0, 1) * 7) / 7
    a = hx(glow) * (1 - q[..., None]) + hx(base) * q[..., None]
    a *= (1 + rng.normal(0, .02, (w, w)))[..., None]
    a[d < 3.2] = hx(rim)
    a[(d < 3.2) & (x + y < w)] = hx(shine)
    a[d < 1.1] = hx('#1c110a')
    a[(d >= 3.2) & (d < 4.2)] *= .55
    return rgba(a, d > 0)


def wood(w, h, base, plank):
    a = np.zeros((h, w))
    for p in range(0, h, plank):
        tone = rng.normal(0, .05)
        for j in range(min(plank, h - p)):
            a[p + j] = tone + np.repeat(rng.normal(0, .5, w // 6 + 2), 6)[int(rng.integers(6)):][:w] * .055
        a[p] = -.36
        a[p + 1] += .13
        a[p + plank - 1] -= .13
        k = int(rng.integers(20, w - 10))
        a[p + 1:p + plank, k] = -.3
        for q in (k - 3, k + 3):
            a[p + 4, q] = a[p + plank - 5, q] = -.42
    return rgba(hx(base) * (1 + np.round(a * 14)[..., None] / 14), np.ones((h, w)))


def map_ink(w, h, seed):
    "coasts, hills, trees, a dotted way and a compass, as drawn on an old map"
    rd = random.Random(seed)
    n = smooth(h, w, 46)
    e = np.zeros((h, w))
    for k, v in ((-.12, 200), (-.17, 110), (-.22, 70)):
        m = n > k
        e = np.maximum(e, ((m != np.roll(m, 1, 0)) | (m != np.roll(m, 1, 1))) * v)
    e[0] = e[:, 0] = 0
    im = Image.fromarray(e.astype('uint8'))
    d = ImageDraw.Draw(im)
    seen = []
    for _ in range(w * h // 350):
        x, y = rd.randrange(8, w - 10), rd.randrange(14, h - 6)
        if n[y, x] < -.08 or any(abs(x - a) < 15 and abs(y - b) < 11 for a, b in seen):
            continue
        seen.append((x, y))
        if n[y, x] > .1:
            q = rd.randrange(7, 12)
            d.line((x - q, y, x, y - q, x + q, y), fill=210)
            for t in range(2, q, 2):
                d.line((x + t // 2, y - q + t, x + t // 2 + 2, y - q + t + 3), fill=140)
        elif rd.random() < .8:
            d.line((x, y, x, y - 3), fill=190)
            d.polygon((x - 3, y - 3, x, y - 9, x + 3, y - 3), outline=190)
    way = [(w * a, h * b) for a, b in ((.1, .93), (.35, .8), (.3, .6), (.62, .47), (.55, .27), (.86, .12))]
    for (a, b), (c, g) in zip(way, way[1:]):
        n_ = int(math.hypot(c - a, g - b))
        for t in range(0, n_, 7):
            u, v = t / n_, min(1, (t + 3) / n_)
            d.line((a + (c - a) * u, b + (g - b) * u, a + (c - a) * v, b + (g - b) * v), fill=255, width=2)
    cx, cy, r = w - 26, h - 62, 12
    for s, f in ((0, 210), (4, 130)):
        d.ellipse((cx - r + s, cy - r + s, cx + r - s, cy + r - s), outline=f)
    for dx, dy in ((0, -1), (1, 0), (0, 1), (-1, 0)):
        for s in (1, -1):
            d.polygon((cx + dx * (r + 5), cy + dy * (r + 5), cx - dy * 4 * s, cy + dx * 4 * s, cx, cy), outline=235, fill=235 if s > 0 else None)
    return np.array(im) / 255


def outlined(im, color):
    "one pixel of colour around the shape"
    o = Image.new('RGBA', (im.width + 4, im.height + 4))
    o.alpha_composite(im.convert('RGBA'), (2, 2))
    m = o.split()[3].point(lambda v: 255 if v > 90 else 0)
    for _ in range(1):
        s = lambda x, y: ImageChops.offset(m, x, y)
        m = ImageChops.lighter(m, ImageChops.lighter(ImageChops.lighter(s(1, 0), s(-1, 0)), ImageChops.lighter(s(0, 1), s(0, -1))))
    out = Image.new('RGBA', o.size)
    out.paste(Image.new('RGBA', o.size, color), (0, 0), m)
    out.alpha_composite(o)
    return out.crop(out.getbbox())


def small(im, side):
    im = im.crop(im.getbbox())
    s = side / max(im.size)
    if s >= 1:
        return im
    im = im.resize((max(1, round(im.width * s)), max(1, round(im.height * s))), Image.BOX)
    im.putalpha(im.split()[3].point(lambda v: 255 if v > 110 else 0))
    return im


def drawn(rows, colors):
    im = Image.new('RGBA', (max(map(len, rows)), len(rows)))
    for y, r in enumerate(rows):
        for x, c in enumerate(r):
            if c in colors:
                im.putpixel((x, y), tuple(int(v) for v in hx(colors[c])) + (255,))
    return im


BAG = ('.....kkkkkk.....', '....kBBBBBBk....', '....kBkkkkBk....', '...kkBk..kBkk...', '..kBBBBBBBBBBk..', '.kBBBBBBBBBBbbk.',
       '.kBkkkkkkkkkkbk.', '.kBBkBBBBBBkbbk.', '.kBBBkkyykkbbbk.', '.kBBBBkyykbbbbk.', '.kBBBBBkkbbbbbk.', '.kBbbbbbbbbbbok.',
       '.kBbbbbbbbbbbok.', '.kbbbbbbbbbbook.', '..kooooooooook..', '...kkkkkkkkkk...')


def nav_icons():
    icon = lambda n: Image.open(f'{ART}/sprites/weapons/icons/{n}.png').convert('RGBA')
    sheet = Image.open(f'{ART}/terrain/source/town_homes.jpg').convert('RGB').crop((100, 40, 920, 1010))
    a = np.array(sheet).astype(int)
    solid = ~((a[..., 0] > 150) & (a[..., 2] > 150) & (a[..., 1] < 110))
    swords = Image.new('RGBA', (30, 30))
    for n, flip in (('old_sword', True), ('steel_sword', False)):
        s = small(icon(n), 26)
        s = s.transpose(Image.FLIP_LEFT_RIGHT) if flip else s
        swords.alpha_composite(s, ((30 - s.width) // 2, (30 - s.height) // 2))
    return dict(town=small(Image.fromarray(np.dstack([a, solid * 255]).astype('uint8')), 24), hunt=small(swords, 24), team=small(icon('iron_cap'), 24),
                inventory=drawn(BAG, dict(k='#2a1a14', B='#a86c38', b='#7a4a26', y='#ffd75e', o='#5a3620')), archive=small(icon('storm_tome'), 24))


def piece(sheet, cols, rows, col, row, side):
    "one thing of a sheet with pink ground, small and with a light line"
    im = Image.open(f'{ART}/terrain/source/{sheet}.jpg').convert('RGB')
    w, h = im.width / cols, im.height / rows
    a = np.array(im.crop((int(col * w), int(row * h), int((col + 1) * w), int((row + 1) * h)))).astype(int)
    pink = np.minimum(a[..., 0], a[..., 2]) - a[..., 1] > 60
    return small(Image.fromarray(np.dstack([a, ~pink * 255]).astype('uint8')), side)


def world(w=182, h=352):
    """The land around the town, after the sketch "Aufbau der Welt": frost and mountains above, coast on the left, the
    forest in front of the town with the hole, grassland below. Places of the areas: "map_at" in data/areas."""
    rd = random.Random(5)
    y, x = np.mgrid[0:h, 0:w].astype(float)
    n1 = smooth(h, w, 30) * 26 + smooth(h, w, 9) * 9
    n2 = smooth(h, w, 24) * 28 + smooth(h, w, 8) * 8
    sea = (x < 32 + 13 * np.sin(y / 41) + n1) & (y > 132 + n2) | (y > h - 46 + n2 * .6) & (x < 150 + n1)
    blob = lambda cx, cy, rx, ry: np.hypot((x - cx + n1 * .7) / rx, (y - cy + n2 * .7) / ry) < 1
    frost, hills, forest, fields = blob(28, 62, 46, 52), blob(106, 56, 62, 44), blob(112, 164, 46, 50), blob(92, 262, 46, 32)
    c = np.ones((h, w, 3)) * hx('#d3bd88')
    for m, col in ((hills, '#b99f72'), (frost, '#cfd6cf'), (fields, '#d9c56f'), (forest, '#93a263')):
        c[m] = hx(col)
    c[sea] = hx('#6f9a9c')
    shore = sea & ~(np.roll(sea, 4, 1) & np.roll(sea, -4, 1) & np.roll(sea, 4, 0) & np.roll(sea, -4, 0))
    c[shore] = hx('#93b5ae')
    c[sea & (y % 8 == 0) & ((x + y * 2) % 19 < 6)] *= 1.16
    line = '#3d2a1a'
    c[(sea != np.roll(sea, 1, 0)) | (sea != np.roll(sea, 1, 1))] = hx(line)
    im = Image.fromarray(np.clip(c, 0, 255).astype('uint8'))
    d = ImageDraw.Draw(im)
    river = [(112, 88), (124, 104), (117, 122), (135, 142), (131, 162), (147, 178), (153, 200)]
    for wide, col in ((6, line), (4, '#6f9a9c')):
        d.line(river, fill=col, width=wide, joint='curve')
    d.ellipse((101, 79, 124, 92), fill='#6f9a9c', outline=line)
    seen = []

    def free(px, py, a, b):
        if any(abs(px - p) < a and abs(py - q) < b for p, q in seen):
            return False
        seen.append((px, py))
        return True
    keep = [(152, 206, 28, 26), (92, 168, 24, 21), (112, 46, 24, 19), (92, 264, 22, 18), (30, 58, 21, 18), (30, 196, 24, 20)]
    for px, py in sorted([(rd.randrange(6, w - 6), rd.randrange(12, h - 6)) for _ in range(4600)], key=lambda p: p[1]):
        if sea[py, px] or any(abs(px - a) < r and abs(py - b) < q for a, b, r, q in keep):
            continue
        if min(math.hypot(px - a, py - b) for a, b in river) < 10:
            continue
        if hills[py, px] or frost[py, px]:
            if free(px, py, 13, 8):
                q = rd.randrange(7, 12)
                left, right = ('#e9eeea', '#a9b9c0') if frost[py, px] else ('#a98e66', '#7f6748')
                d.polygon((px - q, py, px, py - q - 2, px + q, py), fill=left, outline=line)
                d.polygon((px, py - q - 2, px + q, py, px + 1, py), fill=right)
                d.line((px, py - q - 2, px + q, py), fill=line)
                d.polygon((px - 3, py - q + 1, px, py - q - 2, px + 3, py - q + 1), fill='#f4f1e2')
        elif forest[py, px]:
            if free(px, py, 6, 5):
                d.polygon((px - 4, py, px, py - 10, px + 4, py), fill=rd.choice(['#4d6b3e', '#5d7b46', '#3f5b39']), outline='#24331f')
                d.line((px, py, px, py + 1), fill=line)
        elif fields[py, px]:
            if free(px, py, 15, 9):
                d.polygon((px - 7, py, px - 3, py - 4, px + 8, py - 4, px + 4, py), fill=rd.choice(['#c9a94a', '#a9ae5c', '#e0cc7a']), outline='#8a6d3a')
                d.line((px - 3, py - 1, px, py - 4), fill='#8a6d3a')
        elif rd.random() < .05 and free(px, py, 12, 10):
            d.ellipse((px - 3, py - 7, px + 3, py - 1), fill='#86965a', outline='#24331f')
            d.line((px, py - 1, px, py + 1), fill=line)
    grain = np.array(paper(w, h, '#d3bd88', 5, 1.2, .35, folds=True)).astype(float)
    a = np.array(im) * grain[..., :3] / hx('#d3bd88')
    out = rgba(a, grain[..., 3] > 0)
    homes = Image.open(f'{ART}/terrain/source/town_homes.jpg').convert('RGB')
    for box, at in (((100, 40, 920, 1010), (143, 182)), ((1110, 170, 1970, 980), (127, 192)), ((1090, 1060, 1960, 1990), (160, 190))):
        q = np.array(homes.crop(box)).astype(int)
        solid = ~((q[..., 0] > 150) & (q[..., 2] > 150) & (q[..., 1] < 110))
        out.alpha_composite(outlined(small(Image.fromarray(np.dstack([q, solid * 255]).astype('uint8')), 17), line), at)
    d = ImageDraw.Draw(out)
    d.ellipse((141, 205, 161, 217), fill='#7a5a38', outline=line)
    d.ellipse((143, 206, 159, 215), fill='#120b0a')
    return out


def hole(w=182, h=352):
    """Cut through the hole below the town: layers of earth, the shaft in the middle and a cave for every area, the
    deeper the further down. Places of the areas: "map_at" in data/areas."""
    rd = random.Random(8)
    y, x = np.mgrid[0:h, 0:w].astype(float)
    wave = smooth(h, w, 34) * 20 + smooth(h, w, 10) * 7
    line = '#1a100c'
    c = np.ones((h, w, 3)) * hx('#8fa15c')
    for top, col in ((16, '#a5804f'), (60, '#8a6844'), (112, '#6f6a5e'), (176, '#575f66'), (232, '#5a4038'), (290, '#3a2a30')):
        c[y > top + wave] = hx(col)
        c[np.abs(y - top - wave) < 1] = hx(line)
    fleck = (rng.random((h, w)) < .035) & (y > 22 + wave)
    for dy, f in ((0, 1.28), (1, .72)):
        c[np.roll(fleck, dy, 0) & (y > 22 + wave)] *= f
    edge = smooth(h, w, 12) * 12 + smooth(h, w, 5) * 5
    shaft = np.abs(x - 91 + edge * .5) < 17 + edge * .6 + np.maximum(0, 14 - y) * 1.2
    open_ = shaft & (y > 8)
    glow = np.zeros((h, w, 3))
    for cx, cy, rx, ry, col in ((38, 84, 34, 27, '#7a5a34'), (144, 158, 34, 29, '#2f6f86'), (40, 226, 35, 29, '#b8481e')):
        cave = np.hypot((x - cx + edge * .6) / rx, (y - cy + edge * .5) / ry) < 1
        way = (np.abs(y - cy - 12 + edge * .4) < 7) & (x > min(cx, 91)) & (x < max(cx, 91))
        open_ |= cave | way
        glow += np.maximum(0, 1 - np.hypot((x - cx) / (rx * 1.3), (y - cy - 6) / (ry * 1.3)))[..., None] * hx(col)
    dark = np.ones((h, w, 3)) * hx('#1b1312') * (1 - y / h * .6)[..., None] + glow * .8
    c[open_] = dark[open_]
    rim = open_ & ~(np.roll(open_, 2, 0) & np.roll(open_, -2, 0) & np.roll(open_, 2, 1) & np.roll(open_, -2, 1))
    c[rim] = hx(line)
    c *= np.clip(1.12 - np.maximum(0, y - 250) / 160, .3, 1)[..., None]
    im = Image.fromarray(np.clip(c, 0, 255).astype('uint8'))
    d = ImageDraw.Draw(im)
    for cx, cy, col, shine in ((144, 158, '#4f9db0', '#a8dbe0'), (40, 226, '#e8702a', '#ffd06a')):  # water and glowing rock
        d.ellipse((cx - 21, cy + 15, cx + 21, cy + 23), fill=col, outline=line)
        for i in range(5):
            q = cx - 15 + rd.randrange(26)
            d.line((q, cy + 17 + i, q + 5, cy + 17 + i), fill=shine)
    d.line((165, 132, 165, 174), fill='#a8dbe0', width=3)
    d.line((167, 132, 167, 174), fill='#4f9db0', width=2)
    for py in range(20, 268, 7):  # ladder down the shaft
        d.line((88, py, 94, py), fill='#a8743c')
    for px in (87, 95):
        d.line((px, 16, px, 268), fill='#7d5029')
    grain = np.array(paper(w, h, '#d3bd88', 5, 1.2, .35, folds=True)).astype(float)
    return rgba(np.array(im) * grain[..., :3] / hx('#d3bd88'), grain[..., 3] > 0)


def area_spot(sheet, col, row, base, glow, cols=6, rows=4):
    im = field(36, base, glow, 18)
    p = outlined(piece(sheet, cols, rows, col, row, 24), '#fcf1d2')
    im.alpha_composite(p, ((36 - p.width) // 2, (36 - p.height) // 2))
    return im


def fonts(folder):
    "the two fonts with Latin letters, figures of one height, and nothing else"
    from fontTools import subset
    from fontTools.ttLib import TTFont
    from fontTools.varLib import instancer
    want = list(range(0x20, 0x17f)) + [0x2013, 0x2014, 0x2018, 0x2019, 0x201a, 0x201c, 0x201d, 0x201e, 0x2022, 0x2026, 0x2039, 0x203a, 0xd7, 0x2212]
    for src, name in (('Alegreya[wght].ttf', 'alegreya'), ('AlegreyaSC-Bold.ttf', 'alegreya_sc')):
        f = TTFont(next(p for p in (os.path.join(folder, src), os.path.join(folder, src.replace('[', '%5B').replace(']', '%5D'))) if os.path.exists(p)))
        if 'fvar' in f:
            f = instancer.instantiateVariableFont(f, {'wght': 600})
        gsub = f['GSUB'].table
        for tag in ('lnum', 'tnum'):
            looks = {i for r in gsub.FeatureList.FeatureRecord if r.FeatureTag == tag for i in r.Feature.LookupListIndex}
            for i in sorted(looks):
                for st in gsub.LookupList.Lookup[i].SubTable:
                    sub = getattr(st, 'ExtSubTable', st)
                    for table in f['cmap'].tables:
                        for c in range(0x30, 0x3a):
                            if c in table.cmap and table.cmap[c] in getattr(sub, 'mapping', {}):
                                table.cmap[c] = sub.mapping[table.cmap[c]]
        o = subset.Options(flavor='woff2', layout_features=['kern', 'mark', 'mkmk'])
        s = subset.Subsetter(o)
        s.populate(unicodes=want)
        s.subset(f)
        f.flavor = 'woff2'
        f.save(f'{ART}/fonts/{name}.woff2')


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--fonts')
    arg = p.parse_args()
    os.makedirs(OUT, exist_ok=True)

    def save(name, make):
        global rng
        rng = np.random.default_rng(zlib.crc32(name.encode()))  # one piece can change without the others
        make().save(f'{OUT}/{name}.png', optimize=True)
    save('sheet', lambda: paper(76, 76, '#ffffff', 5, .5, .22))
    save('strip', lambda: paper(60, 30, '#ffffff', 6, .5, .22, 2.5))
    save('map', lambda: paper(174, 348, '#cdb784', 4, 1.4, .36, ink=map_ink(174, 348, 11) * .32, folds=True))
    save('desk', lambda: paper(76, 76, '#cdb784', 5, .9, .36))
    save('leather', lambda: leather(60, 30, '#ffffff', 5))
    save('leather_red', lambda: leather(60, 30, '#8a2c21', 6, '#e7b98a'))
    save('leather_brown', lambda: leather(60, 30, '#4c2f1d', 6, '#c99b5a'))
    save('seal', lambda: leather(32, 32, '#8a2c21', 16, '#e7b98a', 4))
    save('medal', lambda: paper(32, 32, '#f2e2b6', 15, .3, .28, line='#3a0f0b'))
    save('wood', lambda: wood(182, 92, '#5d3a22', 23))
    for kind, base, glow in (('weapon', '#5a1d18', '#a8483a'), ('armor', '#243a4d', '#5b8099'), ('jewel', '#2c4530', '#65895a'), ('plain', '#3f2c1d', '#7c6044')):
        save('round_' + kind, lambda: field(36, base, glow, 18))
        save('field_' + kind, lambda: field(30, base, glow, 7))
    save('field_empty', lambda: field(30, '#241812', '#4a382b', 7, '#8a7350', '#a68c62'))
    pin = Image.new('RGBA', (11, 12))
    q = ImageDraw.Draw(pin)
    for box, c in (((0, 1, 10, 11), '#2a190f'), ((1, 1, 9, 9), '#c4923f'), ((2, 2, 5, 5), '#ffe6a0')):
        q.ellipse(box, fill=c)
    save('pin', lambda: pin)
    save('world', world)
    save('hole', hole)
    for name, *what in (('green_forest', 'green_forest_deco', 2, 1, '#243a2c', '#6f8f60'), ('stone_hills', 'stone_hills_deco', 1, 2, '#4d4031', '#a3906c'),
                        ('beach', 'beach_deco', 0, 0, '#2a5560', '#8fc0bd'), ('volcano', 'volcano_deco', 4, 1, '#3a1712', '#8e3f2a'),
                        ('collapsed_shaft', 'collapsed_shaft_special', 3, 1, '#3b2a1c', '#a07a4a', 5, 2), ('waterfall_grotto', 'waterfall_grotto_special', 1, 1, '#1d3542', '#5f98a8', 5, 2)):
        save('area_' + name, lambda: area_spot(*what))
    for name, im in nav_icons().items():
        save('nav_' + name, lambda: outlined(im, '#321e12'))
        save('nav_' + name + '_on', lambda: outlined(im, '#fff0cd'))
    if arg.fonts:
        fonts(arg.fonts)
