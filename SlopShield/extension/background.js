// Service worker (ES module): classifies image URLs via Groq vision, caches results.
import {
  buildVisionRequest, parseVerdict, decide, cacheKey, GROQ_CHAT_URL, DEFAULT_MODEL,
} from "./detector.js";

const mem = new Map(); // cacheKey -> { verdict, likelihood, reason }
const MAX_DIM = 768;   // downscale longest side → smaller, <4MB base64, cheaper

async function settings() {
  const d = await chrome.storage.local.get(["groqKey", "threshold", "model"]);
  return {
    key: d.groqKey || "",
    threshold: typeof d.threshold === "number" ? d.threshold : 0.7,
    model: d.model || DEFAULT_MODEL,
  };
}

// Fetch the image (worker host_permissions bypass page CORS), downscale via
// OffscreenCanvas, return a JPEG base64 data URL. Avoids Groq's server-side
// fetch, which 403s on hotlink-protected CDNs and doesn't follow redirects.
async function toDataUrl(url) {
  const resp = await fetch(url);
  if (!resp.ok) throw new Error(`image fetch ${resp.status}`);
  const bmp = await createImageBitmap(await resp.blob());
  const scale = Math.min(1, MAX_DIM / Math.max(bmp.width, bmp.height));
  const w = Math.max(1, Math.round(bmp.width * scale));
  const h = Math.max(1, Math.round(bmp.height * scale));
  const canvas = new OffscreenCanvas(w, h);
  canvas.getContext("2d").drawImage(bmp, 0, 0, w, h);
  const blob = await canvas.convertToBlob({ type: "image/jpeg", quality: 0.8 });
  const bytes = new Uint8Array(await blob.arrayBuffer());
  let bin = "";
  for (let i = 0; i < bytes.length; i++) bin += String.fromCharCode(bytes[i]);
  return `data:image/jpeg;base64,${btoa(bin)}`;
}

async function classify(url) {
  const k = cacheKey(url);
  if (mem.has(k)) return mem.get(k);

  const { key, threshold, model } = await settings();
  if (!key) return { verdict: "human", likelihood: 0, reason: "no api key" };

  try {
    const dataUrl = await toDataUrl(url);
    const res = await fetch(GROQ_CHAT_URL, {
      method: "POST",
      headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
      body: JSON.stringify(buildVisionRequest(dataUrl, model)),
    });
    if (!res.ok) return { verdict: "human", likelihood: 0, reason: `http ${res.status}` };
    const { likelihood, reason } = parseVerdict(await res.json());
    const out = { verdict: decide(likelihood, threshold), likelihood, reason };
    mem.set(k, out);
    return out;
  } catch (e) {
    return { verdict: "human", likelihood: 0, reason: e.message || "error" };
  }
}

chrome.runtime.onMessage.addListener((msg, _sender, sendResponse) => {
  if (msg?.type === "scan" && typeof msg.url === "string") {
    classify(msg.url).then(sendResponse);
    return true; // keep the channel open for the async reply
  }
});
