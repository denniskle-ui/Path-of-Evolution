#!/usr/bin/env python3
"""Small hand-set icons (stand-ins until the material sheet I-MT is there) for materials and the pot
in the talk window. Usage: python3 tools/pixel_icons.py"""
import os
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = ROOT + "/assets/sprites/materials"
O = "#2b1c1c"
ICONS = {
    "forest_mushroom": ({"r": "#b5452f", "w": "#f4e6c8", "s": "#d9c49a"}, """
....OOOO....
..OOrrrrOO..
.OrrwwrrrrO.
OrrrwwrrwwrO
OrrrrrrrwwrO
OrwwrrrrrrrO
.OOOOOOOOOO.
....OwsO....
....OwsO....
...OwwssO...
...OwwssO...
....OOOO...."""),
    "wolf_meat": ({"m": "#b8463e", "l": "#dc7a66", "w": "#f3ead6"}, """
.....OOOO...
...OOllmmOO.
..OllllmmmmO
.OllmmmmmmmO
.OlmmmwwmmmO
.OmmmmwwmmmO
..OmmmmmmmO.
..OOmmmmOO..
.OwOOOOO....
OwwwO.......
OwOwO.......
.O.O........"""),
    "wolf_pelt": ({"g": "#8a8f9c", "d": "#646a78", "l": "#b9bec9"}, """
.OO......OO.
OggO.OO.OggO
.OggOllOggO.
..OgglllgO..
..OglllldO..
.OggllllddO.
.OggllllddO.
..OglllldO..
.OggllddddO.
OggOOddOOddO
OgO..OO..OdO
.O...OO...O."""),
    "spider_silk": ({"w": "#eef0f6", "s": "#b9bfd2", "b": "#8a5a34"}, """
..OOOOOOOO..
..ObbbbbbO..
...OwwwwO...
..OwswswsO..
.OwswswswsO.
.OswswswswO.
.OwswswswsO.
.OswswswswO.
..OwswswsO..
...OwwwwO...
..ObbbbbbO..
..OOOOOOOO.."""),
    "slime_gel": ({"g": "#5fae58", "l": "#a7e08f", "d": "#3d7c45"}, """
.....OO.....
....OlgO....
...OlggO....
...OlgggO...
..OllggggO..
..OlggggggO.
.OllgggggdO.
.OlggggggdO.
.OlgggggddO.
.OgggggdddO.
..OggddddO..
...OOOOOO..."""),
    "crow_feather": ({"b": "#3d4666", "l": "#6d7cab", "w": "#d8d2c4"}, """
.........OO.
.......OOlbO
......OllbbO
.....OllbbbO
....OllbwbO.
...OllbwbbO.
...OlbwbbO..
..OlbwbbO...
..ObwbbO....
..OwbOO.....
.OwOO.......
.OO........."""),
    "bat_wing": ({"p": "#6d4a86", "l": "#9a74b4", "d": "#4a3160"}, """
.OO.........
OllOO...OO..
OlplOOOOlpO.
.OplllllppO.
.OpplplppppO
..OplppplppO
..OpdpppdppO
..OdOpddOddO
...O.OOO.OO.
............
............
............"""),
    "scrap_iron": ({"i": "#8d95a1", "l": "#c3cad3", "r": "#a9623b"}, """
............
...OOO......
..OlliO.OO..
..OliiOOliO.
.OOiirOliiO.
OllOOOOiirO.
OliiiOlOOOO.
OiirrOlliiO.
.OOOOliiiirO
....OiirriiO
....OOOOOOO.
............"""),
    "wild_herb": ({"g": "#5b9a45", "l": "#93cc66", "f": "#f0d25c", "b": "#9a6a3c"}, """
..OO...OO...
.OffO.OllO..
.OffOOlggO..
..OOlOlgO.O.
.OllOggOOlO.
.OlgOgOOlgO.
..OOgggggO..
...OOggOO...
...ObbbbO...
....OggO....
...OggggO...
...OO..OO..."""),
}


def draw(colors: dict, rows: str, scale: int = 2) -> Image.Image:
    lines = rows.strip("\n").split("\n")
    im = Image.new("RGBA", (max(map(len, lines)), len(lines)))
    for y, line in enumerate(lines):
        for x, c in enumerate(line):
            if c != ".":
                h = O if c == "O" else colors[c]
                im.putpixel((x, y), tuple(int(h[i:i + 2], 16) for i in (1, 3, 5)) + (255,))
    return im.resize((im.width * scale, im.height * scale), 0)


GEM = """
............
..OOOOOOOO..
.OllllmmmmO.
OlwllmmmmmdO
OllllmmmmddO
OOOOOOOOOOOO
.OllmmmmddO.
..OllmmddO..
...OlmmdO...
....OmdO....
.....OO.....
............"""
for _name, _m in {"ruby": "#e0433c", "sapphire": "#4a86e8", "emerald": "#3fbf6a", "amber": "#e8952e", "citrine": "#f2dc4a"}.items():
    _c = [int(_m[i:i + 2], 16) for i in (1, 3, 5)]
    ICONS[_name] = ({"m": _m, "l": "#%02x%02x%02x" % tuple((v + 255) // 2 for v in _c), "d": "#%02x%02x%02x" % tuple(v * 2 // 3 for v in _c), "w": "#ffffff"}, GEM)


POT = ({"b": "#8a5a34", "s": "#d9a03c", "l": "#b98253"}, """
...O..O...
..O..O....
...O..O...
OOOOOOOOOO
.OssssssO.
.OlbbbbbO.
.OlbbbbbO.
.ObbbbbbO.
..OObbOO..
....OO....""")


# Further signs of the talk window: hammer, gem, book, bottle, cog, paw.
SIGNS = [({"i": "#8d95a1", "l": "#c3cad3", "b": "#8a5a34"}, """
.OOOOOO...
OllliiiO..
OlliiiiiO.
OiiiiiOO..
.OOObO....
...ObO....
...ObO....
...ObO....
...ObO....
....O....."""), ({"m": "#4a86e8", "l": "#a4c2f3", "d": "#31599a"}, """
..........
.OOOOOOOO.
OllmmmmddO
OlmmmmmmdO
OOOOOOOOOO
.OlmmmmdO.
..OlmmdO..
...OmdO...
....OO....
.........."""), ({"r": "#8c3b2a", "w": "#f4e6c8", "g": "#d9a03c"}, """
..........
OOOOOOOOO.
OrrrrrrrwO
OrggggrrwO
OrrrrrrrwO
OrgggrrrwO
OrrrrrrrwO
OrrrrrrrwO
OwwwwwwwwO
OOOOOOOOO."""), ({"g": "#5fae58", "l": "#a7e08f", "c": "#b98253"}, """
...OOOO...
...OccO...
...OOOO...
...O..O...
..Ol..gO..
.OlgggggO.
.OlgggggO.
.OggggggO.
.OggggggO.
..OOOOOO.."""), ({"i": "#8d95a1", "l": "#c3cad3"}, """
....OO....
.O.OllO.O.
OlOlliiOiO
.OlliiiiO.
OllOOOOiiO
OllO..OiiO
.OlOOOOiO.
OiOiiiiOiO
.O.OiiO.O.
....OO...."""), ({"b": "#8a5a34", "l": "#b98253"}, """
..OO..OO..
.ObbOObbO.
OOObOObOOO
ObbOOOObbO
ObOObbOObO
.OObbbbOO.
..ObllbO..
.ObbbbbbO.
.ObbOObbO.
..OO..OO..""")]


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for name, (colors, rows) in ICONS.items():
        draw(colors, rows).save(f"{OUT}/{name}.png")
    path = ROOT + "/assets/town/dialog_icons.png"
    strip = Image.open(path).convert("RGBA")
    wide = Image.new("RGBA", (120, 10))
    wide.paste(strip.crop((0, 0, 50, 10)), (0, 0))
    wide.paste(draw(*POT, 1), (50, 0))
    for i, sign in enumerate(SIGNS):
        wide.paste(draw(*sign, 1), (60 + i * 10, 0))
    wide.save(path)
