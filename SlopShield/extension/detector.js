// SlopShield detection core — PURE logic, no DOM or network.
// Shared by the extension's service worker and reusable when porting to Android.
// Exposed as an ES module; also attached to globalThis for classic worker import.

// qwen3.6-27b clearly out-detects llama-4-scout on synthetic faces in live A/B
// testing (99–100% vs 0–90%), so it's the default. Override in Options if desired.
export const DEFAULT_MODEL = "qwen/qwen3.6-27b";
export const GROQ_CHAT_URL = "https://api.groq.com/openai/v1/chat/completions";

const SYSTEM_PROMPT =
  "You are an image-forensics classifier. Judge ONLY whether the image is " +
  "AI-GENERATED or AI-edited (diffusion/GAN art, deepfakes, synthetic faces, " +
  "impossible details). Real photos/screenshots/memes are NOT AI unless clearly " +
  "synthetic. Respond as strict JSON: " +
  '{"ai_likelihood": <0..1 number>, "reason": "<short>"}. No prose, JSON only.';

// Build a Groq chat-completions request body for one image URL.
export function buildVisionRequest(imageUrl, model = DEFAULT_MODEL) {
  return {
    model,
    temperature: 0,
    response_format: { type: "json_object" },
    messages: [
      { role: "system", content: SYSTEM_PROMPT },
      {
        role: "user",
        content: [
          { type: "text", text: "Classify this image." },
          { type: "image_url", image_url: { url: imageUrl } },
        ],
      },
    ],
  };
}

// Clamp to [0,1]; non-numbers → 0.
function clamp01(n) {
  const x = typeof n === "number" ? n : Number(n);
  if (!Number.isFinite(x)) return 0;
  return x < 0 ? 0 : x > 1 ? 1 : x;
}

// Parse a Groq chat-completions response into { likelihood, reason }.
// Robust to malformed/missing content → safe { likelihood: 0 }.
export function parseVerdict(apiJson) {
  try {
    const content = apiJson?.choices?.[0]?.message?.content;
    if (!content) return { likelihood: 0, reason: "no content" };
    const obj = typeof content === "string" ? JSON.parse(content) : content;
    return {
      likelihood: clamp01(obj.ai_likelihood),
      reason: typeof obj.reason === "string" ? obj.reason : "",
    };
  } catch {
    return { likelihood: 0, reason: "parse error" };
  }
}

// Decide verdict given a likelihood and threshold. Blur when >= threshold.
export function decide(likelihood, threshold = 0.7) {
  return clamp01(likelihood) >= threshold ? "ai" : "human";
}

// Normalize a media URL into a cache key (drop query/fragment so the same
// asset served with varying tokens isn't re-queried).
export function cacheKey(url) {
  if (typeof url !== "string") return "";
  const cut = url.split("#")[0].split("?")[0];
  return cut.trim();
}

// Attach to globalThis so a classic (non-module) service worker can use it too.
if (typeof globalThis !== "undefined") {
  globalThis.SlopShield = {
    DEFAULT_MODEL, GROQ_CHAT_URL, buildVisionRequest, parseVerdict, decide, cacheKey,
  };
}
