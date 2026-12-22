// Server side of the prompt tool (/prompts/): checks the password, serves prompts and reference images,
// and sends a prompt plus its references to Gemini.
//
// Environment variables (Vercel project settings, never in the repository):
//   GEMINI_API_KEY        key from Google AI Studio, project with billing
//   PROMPT_TOOL_PASSWORD  at least 12 characters; the game's site is public, so without it anyone could spend the credit
//
// POST JSON { action, password, ... }:
//   config                                   -> prompt library (JSON)
//   ref       { file }                       -> one reference image from the repository
//   generate  { prompt, refs, aspect, size } -> the generated image (streamed, so the 4.5 MB response limit does not apply)
//             refs: [{ file, label }] from the repository or [{ data, mime, label }] sent by the page (base64)
//
// api/_data/ is written by tools/prompt_tool.py --site.
import { createHash, timingSafeEqual } from "node:crypto";
import { readFile } from "node:fs/promises";
import path from "node:path";

const DATA_DIR = path.join(process.cwd(), "api", "_data");
const API_URL = "https://generativelanguage.googleapis.com/v1beta/interactions";
const MODEL = "gemini-nano-banana-3";
const MIN_PASSWORD = 12;
const MAX_PROMPT = 10000;
const MAX_REFS = 10;
const TIMEOUT_MS = 280_000;
const SIZES = ["1K", "2K"];
const ASPECTS = ["16:9", "3:2", "4:3", "1:1", "3:4", "2:3", "9:16", "21:9"];
const IMAGE_TYPES = ["image/png", "image/jpeg", "image/webp"];

class ToolError extends Error {
  constructor(status, code, message) {
    super(message);
    this.status = status;
    this.code = code;
  }
}

const digest = s => createHash("sha256").update(String(s)).digest();

async function checkPassword(given) {
  const wanted = process.env.PROMPT_TOOL_PASSWORD || "";
  if (!wanted) throw new ToolError(503, "no_password_set", "In Vercel fehlt PROMPT_TOOL_PASSWORD (danach neu deployen).");
  if (wanted.length < MIN_PASSWORD) throw new ToolError(503, "weak_password", `PROMPT_TOOL_PASSWORD braucht mindestens ${MIN_PASSWORD} Zeichen.`);
  if (typeof given !== "string" || !timingSafeEqual(digest(given), digest(wanted))) {
    await new Promise(r => setTimeout(r, 700));
    throw new ToolError(401, "wrong_password", "Das Passwort stimmt nicht.");
  }
}

const loadConfig = async () => JSON.parse(await readFile(path.join(DATA_DIR, "config.json"), "utf8"));

// Only files named in the generated config can be read, never a path from the request.
async function loadRef(config, file) {
  if (typeof file !== "string" || !Object.hasOwn(config.refs, file)) throw new ToolError(400, "unknown_ref", "Unbekanntes Referenzbild.");
  return { bytes: await readFile(path.join(DATA_DIR, "refs", config.refs[file])), mime: "image/jpeg" };
}

async function buildInput(config, body) {
  const prompt = typeof body.prompt === "string" ? body.prompt.trim() : "";
  if (!prompt) throw new ToolError(400, "no_prompt", "Der Prompt ist leer.");
  if (prompt.length > MAX_PROMPT) throw new ToolError(400, "long_prompt", `Der Prompt ist zu lang (höchstens ${MAX_PROMPT} Zeichen).`);
  const refs = Array.isArray(body.refs) ? body.refs : [];
  if (refs.length > MAX_REFS) throw new ToolError(400, "too_many_refs", `Höchstens ${MAX_REFS} Referenzbilder.`);
  const images = [];
  const labels = [];
  for (const ref of refs) {
    if (ref?.file) {
      const { bytes, mime } = await loadRef(config, ref.file);
      images.push({ type: "image", mime_type: mime, data: bytes.toString("base64") });
    } else {
      if (!IMAGE_TYPES.includes(ref?.mime) || typeof ref.data !== "string" || !/^[A-Za-z0-9+/]+={0,2}$/.test(ref.data)) {
        throw new ToolError(400, "bad_ref", "Ein Referenzbild ist kein lesbares PNG, JPG oder WebP.");
      }
      images.push({ type: "image", mime_type: ref.mime, data: ref.data });
    }
    labels.push(String(ref.label || "additional reference").replace(/\s+/g, " ").slice(0, 120));
  }
  // With several attachments the model has to know which one is which.
  const order = labels.length > 1 ? "\n\nAttached images in order: " + labels.map((l, i) => `${i + 1}) ${l}`).join("; ") + "." : "";
  return [{ type: "text", text: prompt + order }, ...images];
}

function geminiError(status, payload) {
  const err = (Array.isArray(payload) ? payload[0] : payload)?.error ?? {};
  const detail = String(err.message || "").slice(0, 300);
  if (status === 429 || status === 402) return new ToolError(429, "quota", `Gemini lehnt ab: Guthaben leer oder Limit erreicht. ${detail}`);
  if (status === 401 || status === 403 || /api key/i.test(detail)) return new ToolError(502, "key", `Gemini nimmt den API-Schlüssel nicht an. ${detail}`);
  if (status >= 500) return new ToolError(502, "gemini_down", `Gemini ist gerade gestört oder überlastet. ${detail}`);
  return new ToolError(502, "gemini", `Gemini meldet einen Fehler (${status}). ${detail}`);
}

function readImage(result) {
  const content = (result.steps ?? []).filter(s => s.type === "model_output").flatMap(s => s.content ?? []);
  const image = content.filter(c => c.type === "image" && c.data).at(-1);
  if (image) return { bytes: Buffer.from(image.data, "base64"), mime: IMAGE_TYPES.includes(image.mime_type) ? image.mime_type : "image/png" };
  const text = content.filter(c => c.type === "text").map(c => c.text).join(" ").trim().slice(0, 300);
  throw new ToolError(422, "no_image", "Gemini hat kein Bild geliefert" + (text ? `: ${text}` : ". Vermutlich hat ein Inhaltsfilter gegriffen."));
}

async function generate(config, body) {
  const key = process.env.GEMINI_API_KEY;
  if (!key) throw new ToolError(503, "no_key", "In Vercel fehlt GEMINI_API_KEY (danach neu deployen).");
  if (!SIZES.includes(body.size) || !ASPECTS.includes(body.aspect)) throw new ToolError(400, "bad_format", "Größe oder Seitenverhältnis wird nicht unterstützt.");
  const input = await buildInput(config, body);
  let res;
  let payload;
  try {
    // Deliberately no automatic retry: every call can cost money.
    res = await fetch(API_URL, {
      method: "POST",
      headers: { "Content-Type": "application/json", "x-goog-api-key": key },
      body: JSON.stringify({
        model: MODEL,
        input,
        store: false,
        response_format: { type: "image", mime_type: "image/png", aspect_ratio: body.aspect, image_size: body.size },
      }),
      signal: AbortSignal.timeout(TIMEOUT_MS),
    });
    payload = await res.json();
  } catch (e) {
    if (e.name === "TimeoutError") throw new ToolError(504, "timeout", "Gemini hat zu lange gebraucht.");
    if (!res) throw new ToolError(502, "network", "Gemini ist nicht erreichbar.");
    payload = {};
  }
  if (!res.ok) throw geminiError(res.status, payload);
  return readImage(payload);
}

function imageResponse({ bytes, mime }) {
  const CHUNK = 256 * 1024;
  let pos = 0;
  const stream = new ReadableStream({
    pull(controller) {
      if (pos >= bytes.length) return controller.close();
      controller.enqueue(new Uint8Array(bytes.subarray(pos, pos + CHUNK)));
      pos += CHUNK;
    },
  });
  return new Response(stream, { headers: { "Content-Type": mime, "Cache-Control": "no-store" } });
}

export async function POST(request) {
  try {
    let body;
    try {
      body = await request.json();
    } catch {
      throw new ToolError(400, "bad_json", "Ungültige Anfrage.");
    }
    await checkPassword(body?.password);
    const config = await loadConfig();
    if (body.action === "config") return Response.json(config, { headers: { "Cache-Control": "no-store" } });
    if (body.action === "ref") return imageResponse(await loadRef(config, body.file));
    if (body.action === "generate") return imageResponse(await generate(config, body));
    throw new ToolError(400, "bad_action", "Unbekannte Aktion.");
  } catch (e) {
    if (!(e instanceof ToolError)) console.error("prompt-tool:", e?.name, e?.message);
    const known = e instanceof ToolError;
    return Response.json(
      { code: known ? e.code : "internal", error: known ? e.message : "Unerwarteter Fehler im Prompt-Tool." },
      { status: known ? e.status : 500, headers: { "Cache-Control": "no-store" } },
    );
  }
}
