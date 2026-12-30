// Test the downloadable copy page, including files that are outputs rather than prompt inputs.
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { existsSync, mkdtempSync, readdirSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { after, test } from "node:test";
import { gunzipSync } from "node:zlib";

const root = path.resolve(import.meta.dirname, "../..");
const out = mkdtempSync(path.join(tmpdir(), "prompt-copy-"));
after(() => rmSync(out, { recursive: true }));
execFileSync("python3", [path.join(root, "tools/prompt_tool.py"), out]);
const html = readFileSync(path.join(out, "index.html"), "utf8");
const packed = html.match(/let CONFIG = "([^"]+)";/)[1];
const { lib, refs } = JSON.parse(gunzipSync(Buffer.from(packed, "base64")));
const figures = new Map(lib.characters.map(c => [c.id, c]));

test("class and race figures with a full set of sources appear as built", () => {
  const entries = ["classes", "races"].flatMap(dir => {
    const folder = path.join(root, "data", dir);
    return readdirSync(folder).filter(n => n.endsWith(".json")).flatMap(n => JSON.parse(readFileSync(path.join(folder, n))));
  });
  const layers = new Set(entries.flatMap(c => [c.figure, ...Object.values(c.figures ?? {})]));
  for (const layer of layers) {
    if (!/^ai_.*_m$/.test(layer)) continue;
    const c = figures.get(layer.slice(3));
    assert.ok(c, layer);
    const sources = ["reference", "walk", "combat_front", "combat_back"].map(sheet =>
      "assets/sprites/custom/source/" + layer + "_" + sheet + ".jpg");
    assert.deepEqual(c.sources, sources, layer);
    if (sources.every(file => existsSync(path.join(root, file)))) {
      assert.equal(c.state, "built", layer);
      assert.doesNotMatch(c.note ?? "", /Im Spiel steht bis dahin/, layer);
    }
  }
});

test("the copy page ships every character sheet it counts", () => {
  for (const c of figures.values()) {
    const present = c.sources.filter(file => existsSync(path.join(root, file)));
    assert.equal(c.have, present.length, c.id);
    for (const file of present) {
      assert.ok(refs[file], file);
      const copy = readFileSync(path.join(out, "refs", refs[file]));
      assert.ok(copy.equals(readFileSync(path.join(root, file))), file);
    }
  }
});

test("completed male figures supply four pose templates for a separate female entry", () => {
  const healer = figures.get("healer_m");
  assert.equal(healer.state, "built");
  assert.equal(healer.have, 4);
  assert.match(healer.steps[0].refs[0].file, /warrior_aron_bare_reference\.jpg$/);
  assert.equal(figures.get("mage_f").background, true); // Preserve hand-written entries.
  for (const c of figures.values()) {
    if (c.gender !== "m" || c.have !== 4) continue;
    const other = figures.get(c.id.replace(/_m$/, "_f"));
    assert.ok(other, c.id);
    assert.deepEqual(other.steps.slice(0, 4).map(s => s.refs[0].file), c.sources, c.id);
    if (!other.have) assert.equal(other.state, "open", other.id);
  }
});
