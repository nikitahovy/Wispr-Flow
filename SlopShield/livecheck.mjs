// Live end-to-end check of the detection backend (mirrors background.js) using
// the Groq key from ~/.wisprflow/config.json. Proves model + prompt + parsing work.
import { readFileSync } from "node:fs";
import { homedir } from "node:os";
import {
  buildVisionRequest, parseVerdict, decide, GROQ_CHAT_URL,
} from "./extension/detector.js";

const cfg = JSON.parse(readFileSync(`${homedir()}/.wisprflow/config.json`, "utf8"));
const key = cfg.groqApiKey;

const images = [
  ["real photo (picsum)", "https://picsum.photos/seed/realphoto42/640"],
  ["AI face (thispersondoesnotexist)", "https://thispersondoesnotexist.com/"],
];

// Mirror the worker: fetch image bytes ourselves, send as base64 (not URL).
async function toDataUrl(url) {
  const resp = await fetch(url);
  if (!resp.ok) throw new Error(`image fetch ${resp.status}`);
  const buf = Buffer.from(await resp.arrayBuffer());
  return `data:image/jpeg;base64,${buf.toString("base64")}`;
}

for (const [label, url] of images) {
  try {
    const dataUrl = await toDataUrl(url);
    const res = await fetch(GROQ_CHAT_URL, {
      method: "POST",
      headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
      body: JSON.stringify(buildVisionRequest(dataUrl)),
    });
    if (!res.ok) { console.log(`${label}: HTTP ${res.status} — ${(await res.text()).slice(0,200)}`); continue; }
    const { likelihood, reason } = parseVerdict(await res.json());
    console.log(`${label}: ${decide(likelihood)} (${(likelihood*100).toFixed(0)}%) — ${reason}`);
  } catch (e) {
    console.log(`${label}: ERROR ${e.message}`);
  }
}
