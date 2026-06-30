// Pure-logic tests for detector.js — run: node SlopShield/detector.test.mjs
import {
  buildVisionRequest, parseVerdict, decide, cacheKey, DEFAULT_MODEL,
} from "./extension/detector.js";

let pass = 0;
const fails = [];
const eq = (name, a, b) => {
  if (JSON.stringify(a) === JSON.stringify(b)) pass++;
  else fails.push(`✘ ${name}: expected ${JSON.stringify(b)}, got ${JSON.stringify(a)}`);
};
const ok = (name, cond) => { cond ? pass++ : fails.push(`✘ ${name}`); };

// buildVisionRequest
const req = buildVisionRequest("https://x/img.jpg");
eq("req model default", req.model, DEFAULT_MODEL);
eq("req json mode", req.response_format.type, "json_object");
const userContent = req.messages.at(-1).content;
ok("req has image_url", userContent.some(p => p.type === "image_url" && p.image_url.url === "https://x/img.jpg"));
eq("req custom model", buildVisionRequest("u", "qwen/qwen3.6-27b").model, "qwen/qwen3.6-27b");

// parseVerdict
eq("parse normal",
  parseVerdict({ choices: [{ message: { content: '{"ai_likelihood":0.9,"reason":"synthetic face"}' } }] }),
  { likelihood: 0.9, reason: "synthetic face" });
eq("parse clamps >1",
  parseVerdict({ choices: [{ message: { content: '{"ai_likelihood":5}' } }] }).likelihood, 1);
eq("parse clamps <0",
  parseVerdict({ choices: [{ message: { content: '{"ai_likelihood":-2}' } }] }).likelihood, 0);
eq("parse malformed json",
  parseVerdict({ choices: [{ message: { content: "not json" } }] }).likelihood, 0);
eq("parse missing", parseVerdict({}).likelihood, 0);
eq("parse non-number likelihood",
  parseVerdict({ choices: [{ message: { content: '{"ai_likelihood":"high"}' } }] }).likelihood, 0);

// decide — threshold boundaries at 0.7
eq("decide below", decide(0.69, 0.7), "human");
eq("decide at", decide(0.70, 0.7), "ai");
eq("decide above", decide(0.71, 0.7), "ai");
eq("decide custom thr", decide(0.5, 0.4), "ai");

// cacheKey — strip query/fragment
eq("cacheKey strips query", cacheKey("https://cdn/x.jpg?token=abc&w=5"), "https://cdn/x.jpg");
eq("cacheKey strips fragment", cacheKey("https://cdn/x.jpg#frag"), "https://cdn/x.jpg");
eq("cacheKey non-string", cacheKey(null), "");

// report
if (fails.length === 0) { console.log(`✓ all ${pass} checks passed`); process.exit(0); }
else { console.log(`${fails.length} failure(s), ${pass} passed:`); fails.forEach(f => console.log("  " + f)); process.exit(1); }
