// node --test web/tests/*.test.mjs   (no real Gemini call: fetch is replaced)
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { after, beforeEach, test } from "node:test";

const root = path.resolve(import.meta.dirname, "../..");
const site = mkdtempSync(path.join(tmpdir(), "prompt-tool-"));
execFileSync("python3", [path.join(root, "tools/prompt_tool.py"), "--site", site]);
const { POST } = await import(path.join(site, "api/prompt-tool.mjs"));
after(() => rmSync(site, { recursive: true }));

const PW = "a-long-test-password";
const ARON = "assets/sprites/custom/source/ai_warrior_aron_bare_reference.jpg";
const PNG = Buffer.from("89504e470d0a1a0a00", "hex");
const ok = content => ({ status: "completed", steps: [{ type: "thought" }, { type: "model_output", content }] });
let calls, answer;

beforeEach(() => {
  process.env.PROMPT_TOOL_PASSWORD = PW;
  process.env.GEMINI_API_KEY = "test-key";
  calls = [];
  answer = () => Response.json(ok([{ type: "image", mime_type: "image/png", data: PNG.toString("base64") }]));
  globalThis.fetch = async (url, init) => { calls.push({ url, init, body: JSON.parse(init.body) }); return answer(); };
});

const post = body => POST(new Request("http://x/api/prompt-tool", { method: "POST", body: JSON.stringify(body) }));
const gen = extra => post({ action: "generate", password: PW, prompt: "a sword", refs: [], aspect: "16:9", size: "2K", ...extra });
const code = async res => [res.status, (await res.json()).code];

const monsterEntries = lib => lib.monsters.flatMap(k => [...(k.sheet ? [k.sheet] : []), ...[...k.monsters, ...(k.blank ? [k.blank] : [])].flatMap(m => m.forms)]);

test("nothing works without the right password", async () => {
  for (const action of ["config", "ref", "generate"]) {
    assert.deepEqual(await code(await post({ action, password: "wrong", prompt: "x", file: ARON })), [401, "wrong_password"]);
    assert.deepEqual(await code(await post({ action })), [401, "wrong_password"]);
  }
  assert.equal(calls.length, 0);
});

test("missing or weak settings keep the tool closed", async () => {
  process.env.PROMPT_TOOL_PASSWORD = "short";
  assert.deepEqual(await code(await post({ action: "config", password: "short" })), [503, "weak_password"]);
  delete process.env.PROMPT_TOOL_PASSWORD;
  assert.deepEqual(await code(await post({ action: "config", password: "" })), [503, "no_password_set"]);
  process.env.PROMPT_TOOL_PASSWORD = PW;
  delete process.env.GEMINI_API_KEY;
  assert.deepEqual(await code(await gen()), [503, "no_key"]);
});

test("every reference in the library is deliverable or comes from an existing earlier step", async () => {
  const config = await (await post({ action: "config", password: PW })).json();
  const owners = Object.fromEntries([...config.lib.characters, ...config.lib.items, ...config.lib.layout_items, ...monsterEntries(config.lib)].map(e => [e.id, e.steps ?? []]));
  const areaOf = Object.fromEntries(config.lib.layout_items.map(e => [e.id, e.area])); // map sheets build on a sheet of their own area
  for (const [id, steps] of Object.entries({ ...owners, design: [config.lib.design] })) {
    steps.forEach((step, i) => {
      assert.ok(Array.isArray(step.refs), `${id}/${i} has no refs`);
      for (const ref of step.refs) {
        assert.ok(ref.en && (ref.file ? config.refs[ref.file] : ref.from || ref.optional), `${id}/${i}: ${ref.name}`);
        if (ref.from) { const [o, n] = ref.from.split("/"); assert.ok(o === id ? +n < i : (id === o.replace(/_m$/, "_f") || o === id.replace(/_(rare|boss)$/, "_base") || o.endsWith("_designs") || o === "all_chest" || (areaOf[id] && areaOf[id] === areaOf[o])) && owners[o][n], ref.from); }
      }
    });
  }
  const res = await post({ action: "ref", password: PW, file: ARON });
  assert.equal(res.headers.get("content-type"), "image/jpeg");
  assert.ok((await res.arrayBuffer()).byteLength > 100000);
});

test("every race offers every class, and every new design has a stand-alone alternative", async () => {
  const { lib, classes } = await (await post({ action: "config", password: PW })).json();
  for (const race of lib.races.filter(r => r.id && !r.fill)) {
    for (const c of classes) assert.ok(lib.characters.some(f => f.race === race.id && f.class === c.id), `${race.id}: ${c.id}`);
  }
  for (const c of lib.characters.filter(c => c.steps?.[0].text.startsWith("TASK: Design a NEW original character"))) {
    const alt = c.steps.find(s => s.wish);
    assert.equal(alt.code, c.code + ".1B");
    assert.ok(alt.text.includes("{wish}") && alt.text.includes("#FF00FF") && / hand/.test(alt.text) && alt.text.includes("- Image 1 (Aron"), c.id);
  }
});

test("race figures use their four character sheets and offer them as pose references", async () => {
  const { lib } = await (await post({ action: "config", password: PW })).json();
  for (const race of ["fluffling", "lanternling"]) {
    for (const cls of ["warrior", "mage", "archer"]) {
      const id = race + "_" + cls;
      const male = lib.characters.find(c => c.id === id + "_m");
      const female = lib.characters.find(c => c.id === id + "_f");
      const sources = ["reference", "walk", "combat_front", "combat_back"].map(sheet =>
        "assets/sprites/custom/source/ai_" + male.id + "_" + sheet + ".jpg");
      assert.deepEqual(male.sources, sources);
      assert.equal(male.have, 4, id);
      assert.equal(male.state, "built", id);
      assert.deepEqual(female.steps.slice(0, 4).map(s => s.refs[0].file), sources);
    }
  }
});

test("race prompts: delivered design with errors gets a correction, notes fit the attached images", async () => {
  const { lib } = await (await post({ action: "config", password: PW })).json();
  for (const c of lib.characters.filter(c => c.race)) {
    for (const s of c.steps) {
      assert.equal(s.text.split("{traits}").length, s.title === "Korrektur" ? 1 : 2, s.code);
      if (s.wish) assert.ok(!/human version of this class\)|another person of the same people/.test(s.text), s.code);
    }
  }
  const fix = lib.characters.find(c => c.id === "lanternling_spirit_seer_m").steps.find(s => s.code.endsWith(".1C"));
  if (fix) assert.match(fix.refs[0].file, /_design\.jpg$/);
});

test("races without hair or a normal face: no prompt asks for them, a back item stays allowed", async () => {
  const { lib } = await (await post({ action: "config", password: PW })).json();
  for (const c of lib.characters.filter(c => c.gender === "f" && ["clayling", "bellwise", "dragonling", "glimmershade", "deepfolk", "whiskerling", "foldwise", "hollowknight", "veilfolk", "threadkeeper", "stillfolk", "candlewarden"].includes(c.race))) {
    assert.ok(!/confident face|longer hairstyle|\b[Hh]e\b is a/.test(c.steps[0].text), c.id);
  }
  for (const s of lib.characters.filter(c => c.race && c.gender === "f").flatMap(c => c.steps)) assert.ok(!/\bTher\b|\b(he|him)\b/i.test(s.text), s.code);
  const pack = lib.characters.filter(c => c.race === "buttonling").flatMap(c => c.steps);
  assert.ok(pack.length && !pack.some(s => /nothing on the back/i.test(s.text)));
});

const ORDER = ["TASK", "IMAGES", "RACE", "CLASS", "MONSTER", "CHANGES", "HER LOOK", "{traits}", "CONTENT", "HANDS", "VIEWS", "SHEET", "SIDES", "SHAPE", "SIZE", "STYLE", "BACKGROUND"];
test("every prompt has the same structure: fixed sections in one order, each once, no contradictions", async () => {
  const { lib } = await (await post({ action: "config", password: PW })).json();
  const entries = [...lib.characters, ...lib.items, ...lib.layout_items, ...lib.idea_figures, ...monsterEntries(lib)];
  const steps = [...entries.flatMap(e => e.steps ?? []), ...lib.races.flatMap(r => r.fix?.steps ?? []), lib.design,
    ...lib.monsters.flatMap(k => [k.sheet.more, k.sheet.single]), ...monsterEntries(lib).flatMap(e => e.steps.filter(s => s.alt).map(s => ({ ...s.alt, code: s.code + " alt" })))];
  assert.ok(steps.length > 1000);
  for (const s of steps) {
    const at = s.code ?? "design";
    const found = [...s.text.replace("{traits}", "{traits}\n").matchAll(/^([A-Z][A-Z ]+(?=: )|\{traits\})/gm)].map(m => m[1]);
    assert.deepEqual(found, ORDER.filter(k => found.includes(k)), at);
    for (const k of ["TASK", "IMAGES", "SIZE", "STYLE", "BACKGROUND"]) assert.ok(found.includes(k), `${at}: ${k}`);
    assert.equal(s.text.split("#FF00FF").length, 2, at);
    assert.equal(s.text.split("STRICT PIXEL GRID").length, 2, at);
    assert.ok(s.text.split("holds NOTHING").length <= 2, at);
    assert.ok(!/(first|second|third) attached|attached image|undefined|light grey background| {2}|\.\./i.test(s.text), at);
    const outfit = s.text.match(/^- Outfit.*$/m)?.[0] ?? "";
    const race = s.text.match(/^Race features:.*$/m)?.[0];
    if (race) assert.ok(!/\b(hat|helmet|circlet)\b/.test(outfit), `${at}: headgear on a race`);
    if (/ALWAYS bare|Bare feet|bare feet\.|WITHOUT boots|no shoes/.test(race ?? "")) assert.ok(!/\b(boots|shoes|sandals)\b/.test(outfit), `${at}: shoes on bare feet`);
    const images = [...s.text.matchAll(/^- Image (\d)/gm)].map(m => +m[1]);
    assert.deepEqual(images, s.refs.map((_, i) => i + 1), `${at}: images`);
    const lines = s.text.split("\n").filter(l => l.length > 40);
    assert.equal(new Set(lines).size, lines.length, `${at}: repeated line`);
  }
});

test("skill sheets: every class and monster has known animation types, only the uncovered ones need a sheet", async () => {
  const { lib, classes } = await (await post({ action: "config", password: PW })).json();
  const known = new Set(lib.skills.types.map(t => t.id));
  assert.ok(lib.skills.types.every(t => t.name && t.hero && t.monster));
  for (const list of [...Object.values(lib.skills.anims), ...Object.values(lib.skills.suggested), ...Object.values(lib.skills.covers)]) assert.ok(list.every(t => known.has(t)), list.join());
  for (const c of classes) assert.ok(lib.skills.covers[c.id]?.length, c.id);
  for (const c of lib.characters) {
    const sheets = c.steps.filter(s => s.skills);
    assert.equal(sheets.length, c.steps.some(s => s.title === "Laufen") ? 1 : 0, c.id);
    if (c.gender === "m") for (const s of sheets) assert.equal(s.text.split("{skill_rows}").length, 2, s.code);
  }
});

test("monsters: every monster has prompts and uploads of its own, stars name its most important animations", async () => {
  const { lib, refs } = await (await post({ action: "config", password: PW })).json();
  const inGame = ["stage1", "stage2"].flatMap(f => JSON.parse(readFileSync(path.join(root, `data/monsters/${f}.json`), "utf8"))).map(m => m.id);
  const all = lib.monsters.flatMap(k => k.monsters), entries = monsterEntries(lib);
  assert.deepEqual(all.filter(m => m.game).map(m => m.id).sort(), inGame.sort());
  assert.equal(new Set(entries.map(e => e.id)).size, entries.length);
  for (const m of all) {
    assert.ok(m.name && m.stars.length === 3 || lib.monsters.find(k => k.id === m.id)?.zone_boss, m.id);
    assert.ok(m.stars.every(([t, why]) => lib.skills.types.some(x => x.id === t) && !m.covers.includes(t) && ["own", "fits"].includes(why)), m.id);
    if (m.game) assert.ok(refs[m.game], m.id);
    // nothing of one monster refers to another one
    for (const r of m.forms.flatMap(f => f.steps).flatMap(s => s.refs)) assert.ok(!r.from || r.from.startsWith(m.id + "_") || r.from.endsWith("_designs/0"), m.id + ": " + r.from);
  }
  for (const k of lib.monsters) {
    // tab "Designs": first sheet, further sheets, one design as single picture, and another design for every reference
    for (const s of [k.sheet.steps[0], k.sheet.more]) assert.ok(s.text.startsWith("TASK: Design FOUR"), k.id);
    assert.ok(k.sheet.single.text.includes("ONLY design number {n}") && k.sheet.id === k.id + "_designs", k.id);
    for (const m of k.monsters) assert.ok(m.forms.every(f => /^TASK: Design an ALTERNATIVE/.test(f.steps[0].alt.text)), m.id);
    if (k.zone_boss) { assert.ok(k.monsters[0].forms.length === 1 && k.monsters[0].forms[0].steps.length === 3 && lib.skills.anims[k.id], k.id); continue; }
    for (const m of [...k.monsters, k.blank]) assert.deepEqual(m.forms.map(f => f.form), ["base", "rare", "boss"], m.id);
    assert.ok(k.blank.forms[0].steps[0].text.includes("{name}") && k.blank.forms[0].code.endsWith("0"), k.id);
  }
});

test("further design sheets: four planned monsters each, with names and animations", async () => {
  const { lib } = await (await post({ action: "config", password: PW })).json();
  const known = lib.skills.types.map(t => t.id), names = [];
  for (const k of lib.monsters.filter(k => !k.zone_boss)) {
    assert.ok(k.sheet.more.text.includes("\n{four}\n") && k.sheet.single_more.text.includes("{n}") && k.nouns.length, k.id);
    assert.equal(k.ideas.length % 4, 0, k.id);
    for (const x of k.ideas) {
      assert.ok(x.names.length > 1 && x.look && lib.basic_attacks[x.basic], k.id);
      assert.ok(x.anims.length === 3 && x.anims.every(t => known.includes(t) && t !== x.basic), x.names[0]);
      names.push(...x.names);
    }
    assert.ok(k.blank.forms[0].steps[1].text.includes("{attack}"), k.id);
  }
  assert.equal(new Set(names).size, names.length);
  for (const f of lib.monster_features) assert.ok(f.name && f.prefixes.length && f.words.length && f.anims.every(t => known.includes(t)), f.id);
});

test("properties to click: every group and option is complete, no background color", async () => {
  const { lib } = await (await post({ action: "config", password: PW })).json();
  for (const g of lib.traits) {
    assert.ok(g.name && g.en && g.options.length > 2);
    assert.equal(new Set(g.options.map(o => o.name)).size, g.options.length, g.name);
    for (const o of g.options) {
      assert.ok(o.name && o.en, g.name);
      assert.ok(!/(?<!no )(pink|(?<!far away from )magenta)/.test(o.en), o.name);
    }
  }
});

test("combat from behind: true back view with the walk sheet attached, also for the races", async () => {
  const { lib } = await (await post({ action: "config", password: PW })).json();
  let found = 0;
  for (const c of lib.characters) for (const s of c.steps ?? []) {
    if (!s.text.includes("EVERY FRAME IS A TRUE BACK VIEW")) continue;
    found++;
    assert.ok(!s.text.includes("FRONT combat sheet") && s.text.includes("compare every cell with cell 1"), s.code);
    assert.deepEqual(s.refs.map(r => r.en.split(" (")[0]), ["the character reference", "the walk sheet"], s.code);
  }
  assert.ok(found > 15);
});

test("paths outside the library are refused", async () => {
  for (const file of ["../config.json", "project.godot", "__proto__", "toString"]) {
    assert.deepEqual(await code(await post({ action: "ref", password: PW, file })), [400, "unknown_ref"]);
  }
});

test("generate sends prompt, references and format, and returns the image", async () => {
  const res = await gen({ refs: [{ file: ARON, label: "Aron" }, { data: "AAAA", mime: "image/jpeg", label: "her look" }] });
  assert.equal(res.status, 200);
  assert.deepEqual(Buffer.from(await res.arrayBuffer()), PNG);
  const { url, init, body } = calls[0];
  assert.equal(url, "https://generativelanguage.googleapis.com/v1beta/interactions");
  assert.equal(init.headers["x-goog-api-key"], "test-key");
  assert.equal(body.model, "gemini-nano-banana-3");
  assert.deepEqual(body.response_format, { type: "image", mime_type: "image/png", aspect_ratio: "16:9", image_size: "2K" });
  assert.deepEqual(body.input.map(i => i.type), ["text", "image", "image"]);
  assert.match(body.input[0].text, /^a sword\n\nAttached images in order: 1\) Aron; 2\) her look\.$/);
  assert.ok(!init.body.includes(PW));
});

test("images over 4.5 MB arrive complete", async () => {
  const big = Buffer.alloc(6_000_000, 7);
  answer = () => Response.json(ok([{ type: "image", mime_type: "image/png", data: big.toString("base64") }]));
  assert.equal((await (await gen()).arrayBuffer()).byteLength, big.length);
});

test("bad requests never reach Gemini", async () => {
  const bad = [{ prompt: " " }, { prompt: "x".repeat(10001) }, { size: "8K" }, { aspect: "5:1" }, { refs: Array(11).fill({ file: ARON }) },
    { refs: [{ data: "AAAA", mime: "text/html" }] }, { refs: [{ data: "<>", mime: "image/png" }] }];
  for (const b of bad) assert.equal((await gen(b)).status, 400);
  assert.equal(calls.length, 0);
});

test("Gemini problems become clear messages, without retry", async () => {
  const cases = [
    [() => Response.json({ error: { message: "Quota exceeded" } }, { status: 429 }), 429, "quota"],
    [() => Response.json([{ error: { message: "API key not valid" } }], { status: 400 }), 502, "key"],
    [() => new Response("<html>", { status: 503 }), 502, "gemini_down"],
    [() => Response.json(ok([{ type: "text", text: "I can't draw that" }])), 422, "no_image"],
    [() => { throw new TypeError("network"); }, 502, "network"],
  ];
  for (const [a, status, c] of cases) {
    calls = [];
    answer = a;
    assert.deepEqual(await code(await gen()), [status, c]);
    assert.equal(calls.length, 1);
  }
});

test("proposed races: complete texts, one shared figure per class, own codes", async () => {
  const { lib, classes } = await (await post({ action: "config", password: PW })).json();
  const ideas = lib.races.filter(r => r.fill);
  assert.ok(ideas.length > 0);
  assert.ok(lib.races.every(r => r.about && r.about.length < 170));
  assert.ok(lib.races.every(r => ["game", "fav", "proto", "reserve", "out", "missing", "own"].includes(r.status)));
  for (const c of classes) {
    const f = lib.idea_figures.filter(f => f.class === c.id);
    assert.equal(f.length, 1, c.id);
    const text = f[0].steps.map(s => s.text).join("");
    for (const key of ["{design}", "{heads}", "{height}"]) assert.equal(text.split(key).length, 3, `${c.id} ${key}`);
    assert.ok(f[0].code.startsWith("{code}-") && f[0].note.includes("{start}"));
  }
  const taken = new Set(lib.characters.filter(c => c.race).map(c => c.code.split("-")[0]));
  for (const { id, fix } of ideas.filter(r => r.fix)) {
    fix.steps.forEach((s, n) => assert.ok(s.code.endsWith(".1" + "CDEF"[n]) && s.text.split("{traits}").length === 2 && /_(reference|design)\.jpg$/.test(s.refs[0].file), id));
  }
  for (const { id, kind, start, fill } of ideas) {
    assert.ok(!taken.has(fill.code) && !lib.characters.some(c => c.race === id), id);
    taken.add(fill.code);
    assert.ok(kind && classes.some(c => c.id === start) && fill.heads && fill.height, id);
    assert.ok(!/[{}]/.test(Object.values(fill).join("")), id);
    assert.ok(!/(?<!no |No |or )\b(pink|magenta)\b/.test(fill.design), id);
  }
});

test("gallery: every rating belongs to a delivered design, delivered designs are not listed as open", async () => {
  const { lib, refs } = await (await post({ action: "config", password: PW })).json();
  const ratings = JSON.parse(readFileSync(path.join(root, "tools/design_ratings.json"), "utf8"));
  const pics = lib.races.flatMap(r => r.pics.map(p => ({ ...p, race: r })));
  for (const p of pics) {
    assert.ok(refs[p.file] && !["missing", "own"].includes(p.race.status), p.file);
    assert.ok(["top", "good", "rework", "reserve", "out", undefined].includes(p.rating), p.file);
  }
  for (const key of Object.keys(ratings).filter(k => k !== "_info")) assert.ok(pics.some(p => `${p.race.id}_${p.class}_m` === key), key);
});

test("status filter: the latest upload counts before the state in the repository", () => {
  const page = readFileSync(path.join(root, "tools/prompt_tool_template.html"), "utf8");
  const source = page.match(/function needOf\([\s\S]*?\n\}/)[0];
  const need = (statuses, steps, state) => new Function("uploadsOf", source + "; return needOf;")(key => statuses[key.split("/")[1]] ? [{ status: statuses[key.split("/")[1]] }] : [])("x", steps, state);
  assert.equal(need([], 1, "open"), "todo");
  assert.equal(need(["new"], 1, "open"), "wait");
  assert.equal(need(["redo"], 1, "received"), "redo");
  assert.equal(need(["taken"], 1, "open"), "got");
  assert.equal(need(["taken"], 2, "open"), "part");
  assert.equal(need([], 4, "design"), "part");
  assert.equal(need(["taken"], 1, "built"), "done");
});

test("races: the chosen peoples stand under \"Im Spiel\", all others by their best rating", async () => {
  const { lib } = await (await post({ action: "config", password: PW })).json();
  const group = Object.fromEntries(lib.races.map(r => [r.name, r.status]));
  for (const name of ["Mensch", "Puschel", "Laternlinge", "Herdleute", "Glockenweise", "Drachlinge", "Tiefenvolk", "Schnurrbartlinge", "Schemen"]) assert.equal(group[name], "game", name);
  assert.deepEqual([group["Luchsohren"], group["Eichlinge"], group["Moosbärte"], group["Launenmasken"], group["Tonlinge"]], ["fav", "proto", "reserve", "out", "missing"]);
});

test("every weapon W1-W283 and off-hand item O1-O15 has exactly one picture on a sheet that exists or is planned", async () => {
  const { readFile } = await import("node:fs/promises");
  const root = new URL("../../", import.meta.url);
  const data = JSON.parse(await readFile(new URL("tools/weapon_pictures.json", root)));
  const lib = JSON.parse(await readFile(new URL("tools/prompt_library.json", root)));
  const nrs = data.items.map(w => w.nr);
  const want = [...Array.from({ length: 283 }, (_, i) => `W${i + 1}`), ...Array.from({ length: 15 }, (_, i) => `O${i + 1}`)];
  assert.deepEqual([...nrs].sort(), [...want].sort());
  const count = Object.fromEntries(lib.items.map(e => [e.code, Number(e.title.match(/\((\d+)\)/)?.[1] ?? 99)]));
  for (const w of data.items) {
    const [code, cell] = w.pic.split(".");
    assert.ok(code in count || code in data.planned_sheets, `${w.nr}: sheet ${code}`);
    assert.ok(Number(cell) >= 1 && Number(cell) <= (count[code] ?? 8), `${w.nr}: cell ${w.pic}`);
  }
});

test("overview: every class has a German name and stands in a group", async () => {
  const { classes, class_groups: groups } = await (await post({ action: "config", password: PW })).json();
  const ids = groups.map(g => g.id);
  for (const c of classes) {
    assert.notEqual(c.name, c.id, c.id);
    assert.ok(c.groups.length && c.groups.every(g => ids.includes(g)) && c.step >= 0, c.id);
  }
  for (const g of groups) assert.ok(classes.some(c => c.groups.includes(g.id)), g.id);
});
