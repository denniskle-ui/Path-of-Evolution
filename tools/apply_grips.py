#!/usr/bin/env python3
"""Writes grip points copied from the grip tool into data/sprite_layers.

Usage: python3 tools/apply_grips.py [<sprite_layer_id>] <grips.json>
The JSON is what the tool copies or sends: { "layer", "class", "grips", "offgrips" } (the layer
comes from the JSON then), or older copies { row: [...] } / { "grips", "offgrips" } with the layer
given on the command line. Each block replaces the one in the sheet's entry,
one row per line, so the data file stays readable.
"""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def block(name: str, rows: dict) -> str:
    body = ",\n".join('\t\t\t\t"%s": %s' % (k, json.dumps(v)) for k, v in rows.items())
    return '"%s": {\n%s\n\t\t\t}' % (name, body)


def find_block_end(s: str, start: int) -> int:
    depth = 0
    for i in range(s.index("{", start), len(s)):
        depth += {"{": 1, "}": -1}.get(s[i], 0)
        if depth == 0:
            return i + 1
    raise ValueError("unbalanced")


def main() -> None:
    if len(sys.argv) not in (2, 3):
        sys.exit(__doc__)
    src = json.load(open(sys.argv[-1], encoding="utf-8"))
    layer = sys.argv[1] if len(sys.argv) == 3 else src.get("layer", "")
    if not layer:
        sys.exit("no sprite layer: give it on the command line or use a copy with \"layer\"")
    if any(k in src for k in ("grips", "offgrips", "headgrips")):
        blocks = {k: src[k] for k in ("grips", "offgrips", "headgrips") if k in src}
    else:
        blocks = {"grips": src}
    path = os.path.join(ROOT, "data", "sprite_layers", "custom.json")
    s = open(path, encoding="utf-8").read()
    entry = s.index('"id": "%s"' % layer)
    entry_end = s.find('\n\t{ "id"', entry)
    entry_end = len(s) if entry_end < 0 else entry_end
    for name, rows in blocks.items():
        key = s.find('"%s": {' % name, entry, entry_end)
        if key >= 0:
            end = find_block_end(s, key)
            s = s[:key] + block(name, rows) + s[end:]
        else:  # new block after the last one in the battle sheet
            close = s.rindex("} } }", entry, entry_end)
            # "} } }" closes the last block, the battle sheet and the entry: insert after the first.
            s = s[:close + 1] + ",\n\t\t\t" + block(name, rows) + " } }" + s[close + 5:]
        entry_end = s.find('\n\t{ "id"', entry)
        entry_end = len(s) if entry_end < 0 else entry_end
    json.loads(s)
    open(path, "w", encoding="utf-8").write(s)
    print("updated", layer, ", ".join(blocks))


if __name__ == "__main__":
    main()
