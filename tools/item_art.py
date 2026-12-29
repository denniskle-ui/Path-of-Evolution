#!/usr/bin/env python3
"""Cuts the pictures of all items out of the AI sheets and writes them into the item data.

Usage: python3 tools/item_art.py [--sheet <out.png>]   (--sheet: overview of all icons to look at)

Which item uses which picture: tools/weapon_pictures.json (German name -> sheet code.cell + tint), the
rest is listed below (OWN, STAGES). Sheets: "sources" of the items in tools/prompt_library.json.
Writes assets/sprites/weapons/icons/<item>.png (largest side ICON) for every item, and for items that
still had a stand-in also the picture for the hand with its grip point. Armor has one icon per quality
("icons" in the item's "art"), picked by ItemForge.
"""
import colorsys
import glob
import json
import os
import re
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ai_sheet_import  # noqa: E402
import ai_weapon_import as W  # noqa: E402
from ai_sheet_import import crop_alpha, downscale, shared_palette  # noqa: E402

ROOT = W.ROOT
ICON = 32
FILES = ["stage1", "stage1_base2", "stage2_spec", "stage2_spec2", "stage3"]
# Largest side in the hand and how far up the shaft the hand is, per kind.
HAND = {"staff": (29, .36), "vine_staff": (29, .36), "rod": (18, .18), "spear": (33, .34), "rapier": (24, .18),
        "dagger": (14, .18), "mace": (22, .18), "one_hand_sword": (22, .18), "axe": (24, .18), "sling": (13, .22)}
CENTER = {"flask": 13}
BOW = 31

# Tints: hue, saturation, brightness.
TINTS = {"rot": (0, .55, 1), "rostrot": (.03, .6, .9), "blutrot": (.98, .7, .8), "feuerrot": (.02, .75, 1.1),
         "lehmrot": (.05, .5, .9), "glutorange": (.07, .75, 1.1), "gold": (.13, .6, 1.15), "gelb": (.15, .6, 1.15),
         "bernstein": (.1, .6, 1), "ocker": (.11, .5, .95), "sand": (.12, .3, 1.1), "hellbraun": (.08, .4, 1.15),
         "dunkelbraun": (.07, .45, .7), "braun": (.07, .5, .85), "giftgrün": (.25, .7, 1), "schleimgrün": (.33, .6, 1.05),
         "krötengrün": (.28, .5, .8), "moosgrün": (.27, .45, .8), "waldgrün": (.36, .5, .75), "faulgrün": (.2, .5, .8),
         "grün": (.33, .5, .95), "moosgrau": (.27, .15, .8), "türkis": (.48, .5, 1.05), "hellblau": (.55, .4, 1.2),
         "himmelblau": (.55, .45, 1.2), "dunkelblau": (.62, .6, .75), "nachtblau": (.64, .6, .6), "geisterblau": (.55, .35, 1.15),
         "gewitterblau": (.62, .45, .95), "blau": (.6, .55, 1), "violett": (.76, .45, 1), "rosa": (.92, .35, 1.15),
         "weiß": (.6, .05, 1.35), "hell": (.1, .1, 1.25), "klar": (.55, .12, 1.2), "spiegelsilber": (.58, .1, 1.3),
         "silbergrau": (.6, .06, 1.15), "silber": (.6, .08, 1.25), "hellgrau": (.6, .05, 1.2), "stahlgrau": (.6, .1, .95),
         "steingrau": (.1, .06, .9), "rauchgrau": (.6, .05, .8), "nebelgrau": (.6, .08, 1.1), "aschgrau": (.1, .04, .85),
         "bleigrau": (.62, .12, .7), "dunkelgrau": (.6, .05, .6), "dunkel": (.7, .1, .6), "schwarz": (.7, .08, .45)}

# Items without an entry in weapon_pictures.json: id -> sheet code.cell.
OWN = {"burnt_wand": "I-ST.1", "golden_sword": "I-SW.8", "oak_wand": "I-ST.2", "fire_wand": "I-ST.4", "ice_wand": "I-ST.5",
       "wind_wand": "I-ST.6", "longbow": "I-BO.3", "old_staff": "I-HS.1", "steel_dagger": "I-DO.2",
       "old_mace": "I-KB.1", "iron_mace": "I-KB.2", "guardian_mace": "I-KB.3", "etching_dagger": "I-DW.1",
       "tailor_fan_knives": "I-WM.2", "worn_knuckles": "I-FW.1", "iron_knuckles": "I-FW.6", "tiger_claws": "I-FW.9"}
for code, row in {
        "I-SC": "buckler round_shield kite_shield heater_shield tower_shield sun_shield",
        "I-KO": "leather_quiver hunter_quiver fire_quiver ice_quiver poison_quiver elven_quiver",
        "I-KP": "iron_cap horned_helm wizard_hat silver_circlet hunter_cap ranger_bandana",
        "I-SM": "cloth_wraps leather_gloves studded_bracers steel_gauntlets archer_gloves golden_gauntlets "
                "cloth_shoes leather_boots ranger_boots steel_greaves mage_sandals winged_boots "
                "copper_studs silver_hoops pearl_earrings emerald_earrings ruby_earrings starlight_earrings "
                "bead_necklace silver_pendant iron_ring ruby_ring leather_belt arcane_amulet"}.items():
    for n, item in enumerate(row.split()):
        OWN[item] = "%s.%d" % (code, n + 1)

# Items with one picture per quality (ordinary, refined, masterly, perfect).
STAGES = {"wooden_ladle": ["I-KC.1", "I-KC.1", "I-KC.4", "I-KC.4"], "frying_pan": ["I-KC.2", "I-KC.2", "I-KC.5", "I-KC.5"],
          "rolling_pin": ["I-KC.3", "I-KC.3", "I-KC.6", "I-KC.6"]}
for item, (code, row) in {
        "iron_plate": ("I-RP", 0), "crimson_plate": ("I-RP", 0), "dark_plate": ("I-RP", 0), "golden_plate": ("I-RP", 0),
        "iron_cap": ("I-RP", 1), "steel_gauntlets": ("I-RP", 2), "steel_greaves": ("I-RP", 3),
        "leather_armor": ("I-RL", 0), "leather_gloves": ("I-RL", 2), "leather_boots": ("I-RL", 3),
        "green_robe": ("I-RT", 0), "red_robe": ("I-RT", 0), "blue_robe": ("I-RT", 0), "sand_robe": ("I-RT", 0),
        "black_robe": ("I-RT", 0), "violet_robe": ("I-RT", 0),
        "cloth_wraps": ("I-RT", 2), "cloth_shoes": ("I-RT", 3)}.items():
    STAGES[item] = ["%s.%d" % (code, row * 4 + n + 1) for n in range(4)]
# Which pixels of an armor sheet are the main material: hue, saturation, brightness.
MATERIAL = {"I-RP": ((.5, .75), (.03, .5), (.12, 1)), "I-RT": ((.2, .5), (.12, 1), (.05, 1))}

GRID = {"I-SW": (4, 2), "I-ST": (4, 2), "I-BO": (4, 2), "I-SC": (6, 2), "I-KO": (6, 2), "I-KP": (6, 2), "I-SM": (6, 4)}


def grid_of(entry: dict) -> tuple:
    text = entry.get("prompt", {}).get("grid", "")
    found = re.search(r"(\d+) columns? x (\d+) rows?", text)
    return GRID.get(entry["code"]) or (int(found.group(1)), int(found.group(2)))


def without_crumbs(m: np.ndarray) -> np.ndarray:
    labels, count = ndimage.label(m)
    sizes = np.bincount(labels.ravel())
    sizes[0] = 0
    return (sizes > sizes.max() * .012)[labels]


class Sheets:
    """Cells of a sheet: every connected piece belongs to the cell its middle lies in."""

    def __init__(self) -> None:
        self.entries = {e["code"]: e for e in json.load(open(os.path.join(ROOT, "tools", "prompt_library.json")))["items"]}
        self.done = {}

    def load(self, code: str) -> dict:
        if code in self.done:
            return self.done[code]
        entry = self.entries[code]
        rgb = np.array(Image.open(os.path.join(ROOT, entry["sources"][0])).convert("RGB")).astype(np.int16)
        cols, rows = grid_of(entry)
        if np.ptp(rgb[5, 5]) < 12:
            self.done[code] = self.on_grey(rgb, cols, rows)
            return self.done[code]
        fg = ndimage.binary_opening(~W.weapon_magenta_mask(rgb), iterations=1)
        near = ndimage.binary_dilation(fg, iterations=6)
        labels, count = ndimage.label(near)
        h, w = fg.shape
        cells = {}
        for i, box in enumerate(ndimage.find_objects(labels), 1):
            m = (labels[box] == i) & fg[box]
            if m.sum() < 60:
                continue
            cy = (box[0].start + box[0].stop) / 2
            cx = (box[1].start + box[1].stop) / 2
            n = min(rows - 1, int(cy / h * rows)) * cols + min(cols - 1, int(cx / w * cols))
            cells.setdefault(n + 1, np.zeros(fg.shape, bool))[box] |= m
        out = {}
        for n, m in cells.items():
            m = without_crumbs(m)
            ys, xs = np.where(m)
            box = (slice(ys.min(), ys.max() + 1), slice(xs.min(), xs.max() + 1))
            out[n] = (W.remove_spill(rgb[box], m[box]), m[box])
        self.done[code] = out
        return out

    @staticmethod
    def on_grey(rgb: np.ndarray, cols: int, rows: int) -> dict:
        """The oldest sheets have a grey background, some with lines between the cells."""
        out = {}
        h, w = rgb.shape[0] / rows, rgb.shape[1] / cols
        for n in range(cols * rows):
            y, x = n // cols * h, n % cols * w
            part = rgb[int(y + 8):int(y + h - 8), int(x + 8):int(x + w - 8)]
            m = ndimage.binary_opening(~ai_sheet_import.flat_background_mask(part), iterations=1)
            m = without_crumbs(m)
            ys, xs = np.where(m)
            box = (slice(ys.min(), ys.max() + 1), slice(xs.min(), xs.max() + 1))
            out[n + 1] = (part[box], m[box])
        return out

    def cell(self, pic: str) -> tuple:
        code, n = pic.split(".")
        return self.load(code)[int(n)]


def hsv(img: np.ndarray) -> np.ndarray:
    return np.array(Image.fromarray(np.ascontiguousarray(img[..., :3]), "RGB").convert("HSV")).astype(float) / 255.0


def to_rgb(c: np.ndarray, like: np.ndarray, where: np.ndarray) -> np.ndarray:
    rgb = np.array(Image.fromarray((np.clip(c, 0, 1) * 255).round().astype(np.uint8), "HSV").convert("RGB"))
    out = like.copy()
    out[where, :3] = rgb[where]
    return out


def tint(img: np.ndarray, name: str) -> np.ndarray:
    """Colors the gem, flame or liquid of a picture; one without such a part is colored as a whole."""
    c = hsv(img)
    h, s, v = c[..., 0], c[..., 1], c[..., 2]
    on = img[..., 3] > 0
    body = on & (v >= .22)
    if name == "regenbogen":
        glow = body & (s > .35) & ~((h > .02) & (h < .12) & (v < .8))
        yy, xx = np.mgrid[0:img.shape[0], 0:img.shape[1]]
        span = max(1, np.ptp((xx + yy)[glow])) if glow.any() else 1
        low = (xx + yy)[glow].min() if glow.any() else 0
        c[..., 0] = np.where(glow, ((xx + yy - low) / span * .8) % 1.0, h)
        c[..., 1] = np.where(glow, np.maximum(s, .55), s)
        return to_rgb(c, img, glow)
    th, ts, tv = TINTS[name]
    glow = body & (v > .4) & (s > .42) & ~((h > .015) & (h < .125) & (v < .82))
    if ts < .2 or glow.sum() < body.sum() * .05:
        glow = body
    # Everything else keeps its color, only a little of the new one shines on it.
    c[..., 0] = np.where(glow, th, h)
    c[..., 1] = np.where(glow, np.minimum(1, s * .45 + ts * .75), s)
    c[..., 2] = np.where(glow, np.minimum(1, v * tv), v)
    return to_rgb(c, img, glow)


def recolor(img: np.ndarray, code: str, to: dict) -> np.ndarray:
    hue, sat, val = MATERIAL[code]
    c = hsv(img)
    h, s, v = c[..., 0], c[..., 1], c[..., 2]
    on = (img[..., 3] > 0) & (h >= hue[0]) & (h <= hue[1]) & (s >= sat[0]) & (s <= sat[1]) & (v >= val[0]) & (v <= val[1])
    c[..., 0] = np.where(on, to.get("hue", h), h)
    c[..., 1] = np.where(on, np.minimum(1, s * to.get("sat", 1.0) + to.get("sat_add", 0.0)), s)
    c[..., 2] = np.where(on, np.minimum(1, v * to.get("val", 1.0)), v)
    return to_rgb(c, img, on)


def shrink(cell: tuple, side: int) -> np.ndarray:
    rgb, m = cell
    return crop_alpha(shared_palette([crop_alpha(downscale(rgb, m, max(m.shape) / side))])[0])


def turned(cell: tuple, degrees: float) -> tuple:
    """Bows are drawn aslant on the newer sheets, in the hand they stand upright, string on the left."""
    rgb, m = cell
    rgba = np.dstack([np.clip(rgb, 0, 255), m * 255]).astype(np.uint8)
    out = np.array(Image.fromarray(np.ascontiguousarray(rgba), "RGBA").rotate(degrees, Image.NEAREST, expand=True))
    ys, xs = np.where(out[..., 3] > 127)
    out = out[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    return out[..., :3].astype(np.int16), out[..., 3] > 127


def strung(img: np.ndarray, drawn: bool) -> np.ndarray:
    """The string is too thin to survive the shrinking: draws it again from limb to limb."""
    pic = Image.fromarray(np.ascontiguousarray(img), "RGBA")
    h, w = img.shape[:2]
    on = img[..., 3] > 0
    half = on[:, w // 2:] if drawn else on
    off = w // 2 if drawn else 0
    top, low = h // 6, h - 1 - h // 6
    ends = [(off + int(np.where(half[y])[0].min()), y) for y in (top, low)]
    way = [ends[0], (0, h // 2), ends[1]] if drawn else ends
    ImageDraw.Draw(pic).line(way, fill=(214, 208, 190, 255))
    return np.array(pic)


def save(img: np.ndarray, rel: str) -> str:
    Image.fromarray(np.ascontiguousarray(img), "RGBA").save(os.path.join(ROOT, rel))
    return "res://" + rel


def names() -> dict:
    out = {}
    for path in glob.glob(os.path.join(ROOT, "data", "i18n", "*.json")):
        for t in json.load(open(path)):
            if re.fullmatch(r"items\.\w+", t.get("id", "")):
                out[t["id"][6:]] = t["de"]
    return out


def hand(sheets: Sheets, item: dict, pic: str, tone: str) -> dict:
    """The picture for the hand of an item that had a stand-in, with its grip point."""
    kind = item["weapon_type"] if "weapon_type" in item else item.get("item_type", "")
    rel = "assets/sprites/weapons/%s" % item["id"]
    paint = (lambda i: tint(i, tone)) if tone else (lambda i: i)
    if kind == "bow":
        out = {}
        for key, where, angle in (("", pic, 45), ("_drawn", "I-MW.9", 45)):
            img = strung(paint(shrink(turned(sheets.cell(where), angle), BOW)), key != "")
            out[key] = {"sprite": save(img, rel + key + ".png"), "size": [img.shape[1], img.shape[0]], "grip": W.grip_point(img, "bow")}
        return dict(out[""], drawn=out["_drawn"])
    if kind in CENTER:
        img, grip = paint(shrink(sheets.cell(pic), CENTER[kind])), "center"
    else:
        side, along = HAND[kind]
        img, grip = paint(shrink(sheets.cell(pic), side)), "diagonal:%s" % along
    return {"sprite": save(img, rel + ".png"), "size": [img.shape[1], img.shape[0]], "grip": W.grip_point(img, grip)}


def main() -> None:
    ai_sheet_import.PALETTE_COLORS = 64
    pictures = {}
    for p in json.load(open(os.path.join(ROOT, "tools", "weapon_pictures.json")))["items"]:
        pictures.setdefault(p["name"], p)
    de, sheets, shown = names(), Sheets(), []
    for name in FILES:
        path = os.path.join(ROOT, "data", "items", name + ".json")
        items = json.load(open(path))
        for item in items:
            art = item.get("art")
            if not art:
                continue
            ident = item["id"]
            rel = "assets/sprites/weapons/icons/%s" % ident
            if ident in STAGES:
                to = art.get("recolor", {}).get("armor", {}) if STAGES[ident][0].startswith(("I-RP", "I-RT")) else {}
                art["icons"] = []
                for n, pic in enumerate(STAGES[ident]):
                    if pic in STAGES[ident][:n]:
                        art["icons"].append(art["icons"][-1])
                        continue
                    img = shrink(sheets.cell(pic), ICON)
                    if to:
                        img = recolor(img, pic.split(".")[0], to)
                    shown.append((ident, img))
                    art["icons"].append(save(img, rel + ("_%d" % (n + 1) if n else "") + ".png"))
                art["icon"] = art["icons"][0]
                pic, tone = STAGES[ident][0], ""
            else:
                p = {"pic": OWN[ident]} if ident in OWN else pictures.get(de.get(ident, ""))
                if p is None:
                    print("no picture for", ident, de.get(ident))
                    continue
                pic, tone = p["pic"], p.get("tint", "")
                img = shrink(sheets.cell(pic), ICON)
                if tone:
                    img = tint(img, tone)
                shown.append((ident, img))
                art["icon"] = save(img, rel + ".png")
            kind = item.get("weapon_type", "")
            if pic.split(".")[0] in NEW or (tone and (kind in HAND or kind in CENTER)):
                art.update(hand(sheets, item, pic, tone))
            art.pop("standin", None)
        write_items(path, items)
    if "--sheet" in sys.argv:
        overview(shown, sys.argv[sys.argv.index("--sheet") + 1])


NEW = {"I-HW", "I-RW", "I-DW", "I-SV", "I-KW", "I-MW", "I-KC"}


def write_items(path: str, items: list) -> None:
    """Replaces only the "art" of each item, the rest of the file keeps its layout."""
    text = open(path).read()
    read = json.JSONDecoder()
    at = 0
    for item in items:
        if "art" not in item:
            continue
        at = text.index('"id": "%s"' % item["id"], at)
        start = text.index('"art": ', at) + 7
        _, length = read.raw_decode(text[start:])
        text = text[:start] + json.dumps(item["art"], ensure_ascii=False) + text[start + length:]
    open(path, "w").write(text)


def overview(shown: list, path: str) -> None:
    cols, side = 24, ICON + 6
    sheet = Image.new("RGB", (cols * side, -(-len(shown) // cols) * side), "#4a3224")
    for n, (_, img) in enumerate(shown):
        i = Image.fromarray(np.ascontiguousarray(img), "RGBA")
        sheet.paste(i, (n % cols * side + (side - i.width) // 2, n // cols * side + (side - i.height) // 2), i)
    sheet.resize((sheet.width * 2, sheet.height * 2), Image.NEAREST).save(path)


if __name__ == "__main__":
    main()
