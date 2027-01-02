#!/usr/bin/env python3
"""Cuts the sound effects of the game and writes its list of music and effects.

Usage: python3 tools/sounds.py                 only the lists: data/sounds/*.json and data/credits/sounds.json
       python3 tools/sounds.py <folder>        also the effects, out of the unpacked packages in this folder
                                               (one folder or file per entry of "packs")

Everything is described in tools/sound_library.json: places with their prompts, effects with their sources
("from", path inside the folder) and released pieces of music ("pieces": id, name, file in assets/music, places).
Effects become mono OGG of equal loudness in assets/sounds/<id>_<n>.ogg, without silence at the start; loops
("loop") stay as they are, the game fades their end into their beginning.
Music in assets/music is public as soon as it is committed: only pieces that Den has released.
"""
import json
import os
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets/sounds")


def run(*args: str) -> str:
    return subprocess.run(["ffmpeg", "-hide_banner", "-nostdin", "-y", *args], capture_output=True, text=True, check=True).stderr


def loudness(path: str, chain: str) -> tuple:
    """Loudest stretch of 100 ms and peak, in dB."""
    log = run("-i", path, "-af", chain + ",asetnsamples=4410,astats=metadata=1:reset=1,ametadata=print:key=lavfi.astats.Overall.RMS_level", "-f", "null", "-")
    levels = [float(x) for x in re.findall(r"RMS_level=(-?[\d.]+)", log)]
    peak = float(re.search(r"max_volume: (-?[\d.]+)", run("-i", path, "-af", chain + ",volumedetect", "-f", "null", "-")).group(1))
    return max(levels), peak


def cut(src: str, out: str, e: dict) -> None:
    chain = "aformat=sample_rates=44100:channel_layouts=mono"
    if not e.get("loop"):
        chain += ",silenceremove=start_periods=1:start_threshold=-45dB"
        if "cut" in e:
            chain += ",atrim=0:%s,afade=t=out:st=%s:d=%s" % (e["cut"], e["cut"] * 0.6, e["cut"] * 0.4)
    level, peak = loudness(src, chain)
    gain = min((-26 if e.get("loop") else -16) - level, -1.5 - peak)
    chain += ",volume=%.1fdB" % gain
    run("-i", src, "-af", chain, "-c:a", "libvorbis", "-q:a", "3" if e.get("loop") else "4", "-map_metadata", "-1", out)


def find(folder: str, src: str) -> str:
    """A file of a package, wherever it lies in there."""
    pack, _, name = src.partition("/")
    if not name:
        return os.path.join(folder, pack)
    return next(os.path.join(d, name) for d, _, files in os.walk(os.path.join(folder, pack)) if name in files and "__MACOSX" not in d)


def write(rel: str, rows: list) -> None:
    path = os.path.join(ROOT, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write("[\n" + ",\n".join("\t" + json.dumps(r, ensure_ascii=False) for r in rows) + "\n]\n")


def main() -> None:
    with open(os.path.join(ROOT, "tools/sound_library.json"), encoding="utf-8") as f:
        lib = json.load(f)
    if len(sys.argv) > 1:
        os.makedirs(OUT, exist_ok=True)
        with ThreadPoolExecutor(4) as pool:
            list(pool.map(lambda job: cut(*job), [(find(sys.argv[1], src), os.path.join(OUT, "%s_%d.ogg" % (e["id"], n)), e)
                                                  for e in lib["effects"] for n, src in enumerate(e["from"], 1)]))
    of_place = {place: "piece_" + p["id"] for p in lib["pieces"] for place in p["places"]}
    write("data/sounds/places.json", [{"id": p["id"], "kind": "place", "piece": of_place.get(p["id"], ""), "like": p.get("like", ""), "ambience": p.get("ambience", "")} for p in lib["places"]])
    write("data/sounds/pieces.json", [{"id": "piece_" + p["id"], "kind": "piece", "file": p["file"], "volume": p.get("volume", 1.0)} for p in lib["pieces"]])
    write("data/sounds/effects.json", [{"id": e["id"], "kind": "effect", "files": ["%s_%d.ogg" % (e["id"], n) for n in range(1, len(e["from"]) + 1)], "volume": e["volume"]} for e in lib["effects"]])
    used = {}
    for e in lib["effects"]:
        for src in e["from"]:
            used.setdefault(src.split("/")[0], []).append(e["id"])
    write("data/credits/sounds.json", [{"id": "sounds/" + re.sub(r"\W+", "_", k).lower().strip("_"), "used_as": sorted(set(v)), "authors": [lib["packs"][k]["author"]], "licenses": [lib["packs"][k]["license"]], "urls": [lib["packs"][k]["url"]]} for k, v in used.items()])


if __name__ == "__main__":
    main()
