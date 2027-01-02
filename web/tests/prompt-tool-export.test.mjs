// Test the downloadable copy page, including files that are outputs rather than prompt inputs.
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { existsSync, mkdtempSync, readdirSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { after, test } from "node:test";
import { gunzipSync, gzipSync } from "node:zlib";

const root = path.resolve(import.meta.dirname, "../..");
const out = mkdtempSync(path.join(tmpdir(), "prompt-copy-"));
after(() => rmSync(out, { recursive: true }));
execFileSync("python3", [path.join(root, "tools/prompt_tool.py"), out]);
const html = readFileSync(path.join(out, "index.html"), "utf8");
const packed = html.match(/let CONFIG = "([^"]+)";/)[1];
const { lib, refs } = JSON.parse(gunzipSync(Buffer.from(packed, "base64")));
const figures = new Map(lib.characters.map(c => [c.id, c]));

test("Pages, the update feed and the Claude ZIP all deliver the same copy page and images", () => {
  const pages = path.join(out, "pages");
  execFileSync("python3", [path.join(root, "tools/prompt_tool.py"), "--pages", pages]);
  assert.deepEqual(readdirSync(pages).sort(), ["bild-prompts.zip", "catalog-v1.json", "index.html", "refs", "sounds"]);
  const page = readFileSync(path.join(pages, "index.html"), "utf8");
  const feed = JSON.parse(readFileSync(path.join(pages, "catalog-v1.json")));
  assert.ok(Number.isFinite(Date.parse(feed.published)));
  assert.ok(page.includes(`const PUBLISHED = "${feed.published}";`));
  assert.ok(html.includes("const PUBLISHED = null;"));
  assert.ok(feed.data === packed, "Pages and the standalone page must have the same catalog");
  assert.ok(page.includes(`let CONFIG = "${packed}";`));
  assert.deepEqual(readdirSync(path.join(pages, "refs")).sort(), Object.values(refs).sort());
  for (const file of Object.keys(refs)) assert.match(file, /^assets\/.*\.(png|jpe?g|webp)$/i);
  execFileSync("python3", ["-c", `
from pathlib import Path
from zipfile import ZipFile
with ZipFile("bild-prompts.zip") as package:
    files = [Path("index.html"), *Path("refs").iterdir()]
    assert sorted(package.namelist()) == sorted(p.as_posix() for p in files)
    for file in files:
        assert package.read(file.as_posix()) == file.read_bytes(), file
`], { cwd: pages });
});

test("Claude reads newer data on open and keeps its installed copy if the update fails", async () => {
  const source = html.slice(html.indexOf("async function unpackCatalog"), html.indexOf("\nif (LIVE) {"));
  const open = new Function("window", "$", "fetch", "start", "CONFIG", "PUBLISHED", "PAGES",
    `let remoteVersion = "";\n${source}\nreturn openCopyPage().then(() => remoteVersion);`);
  const catalog = name => gzipSync(JSON.stringify({
    lib: { characters: [{ name }] }, classes: ["healer"], class_groups: ["healer"], lines: ["Test"], refs: {}
  })).toString("base64");
  const installed = "2026-12-01T10:00:00Z", published = "2026-12-02T10:00:00Z";
  const base = "https://example.org/prompts/";
  for (const [result, expected] of [
    [{ published, data: catalog("new") }, "new"],
    [{ published: installed, data: catalog("same") }, "local"],
    [{ published, data: "broken" }, "local"],
    [null, "local"]
  ]) {
    const ui = {}, calls = [], starts = [];
    const fetch = async (url, opts) => {
      calls.push({ url, opts });
      if (!result) throw new Error("offline");
      return Response.json(result);
    };
    const version = await open({ claude: { use() {} } }, id => ui[id] ??= {}, fetch,
      c => starts.push(c.lib.characters[0].name), catalog("local"), installed, base);
    assert.deepEqual(starts, [expected]);
    assert.equal(Boolean(version), expected === "new");
    assert.equal(calls.length, 1);
    assert.equal(calls[0].url, base + "catalog-v1.json");
    assert.equal(calls[0].opts.credentials, "omit");
    assert.equal(calls[0].opts.body, undefined);
    if (!result || result.data === "broken") assert.equal(ui.online.hidden, false);
  }
});

test("every sound in the tab Klang has its file, every place its two prompts", () => {
  const files = readdirSync(path.join(out, "pages", "sounds"));
  for (const e of lib.sounds.effects) for (const f of e.files) assert.ok(files.includes(f), f);
  for (const p of lib.sounds.places) { assert.equal(p.prompts.length, 2); for (const t of p.prompts) assert.match(t, /\{style\}/); }
  const codes = [...lib.sounds.places, ...lib.sounds.effects].map(x => x.code);
  assert.equal(new Set(codes).size, codes.length);
  assert.ok(files.every(f => lib.sounds.effects.some(e => e.files.includes(f))), "only effects are public, never music");
});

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

test("Every image in assets/inbox is where its list says, and the page knows it", () => {
  const inbox = path.join(root, "assets/inbox");
  const listed = readdirSync(inbox).filter(d => existsSync(path.join(inbox, d, "bilder.json")));
  assert.ok(listed.length);
  for (const pack of listed) {
    const entries = JSON.parse(readFileSync(path.join(inbox, pack, "bilder.json"), "utf8"));
    for (const e of entries) {
      const file = e.moved || `assets/inbox/${pack}/${e.file}`;
      assert.equal(readFileSync(path.join(root, file)).length, e.size, file);
      assert.deepEqual(lib.inbox[`${e.key}|${e.size}`], { path: file, done: !!e.imported });
    }
    const waiting = entries.filter(e => !e.moved).map(e => e.file).sort();
    assert.deepEqual(readdirSync(path.join(inbox, pack)).filter(f => f !== "bilder.json").sort(), waiting, pack);
  }
});
