# SlopShield

A browser extension that blurs **likely AI-generated images** in your web feeds
(Instagram / X / Reddit / TikTok) with a **"🤖 Likely AI — view anyway?"** overlay.
Click to reveal any image. Best-effort, you stay in control.

## How it works
```
content.js finds feed images → background worker → (cache? → Groq vision verdict) → blur if AI
```
- **Detection:** a Groq vision model (`qwen/qwen3.6-27b` by default — it beat
  `llama-4-scout` badly on AI faces in live testing) rates each image's AI-likelihood (0–1);
  images at/above your threshold get blurred. The worker fetches each image and sends it to
  Groq as **downscaled base64** (not the URL) — this dodges CDN hotlink 403s and redirect
  failures that break Groq's server-side image fetch.
- **Pure core** (`extension/detector.js`) builds the request, parses the verdict, and decides —
  unit-tested in `detector.test.mjs`.
- Verdicts are **cached per image URL** (query/fragment stripped) to limit cost.

## Install (load unpacked)
1. `chrome://extensions` → enable **Developer mode** → **Load unpacked** → select
   `SlopShield/extension/`.
2. Open the extension's **Options**, paste your **Groq API key** (`gsk_…`), pick a threshold
   (default 0.7), save.
3. Browse a supported site — likely-AI images blur with a reveal badge.

## Tests
```bash
node SlopShield/detector.test.mjs   # pure detection logic
```

## Honest limitations
- **Accuracy is best-effort.** AI-image detection is unreliable; expect false positives and
  misses. The threshold is tunable and you can always reveal. Don't treat a verdict as proof.
- **Cost & privacy:** every *new* image triggers one Groq vision call, and that image's URL is
  sent to Groq. Mitigated by caching, a min-size filter (ignores avatars/icons), and a per-site
  toggle — but be aware on image-heavy feeds.
- **Videos/reels:** only still images and video poster frames are checked (no live frame
  sampling yet).
- **C2PA/Content Credentials:** real provenance metadata is the reliable signal but platforms
  usually strip it, so this MVP relies on the vision model. Metadata support is a future add.
- `llama-4-scout` is a **preview** model on Groq and may change; the model id is editable in
  Options.

## Roadmap
- Phase 2: Android app reusing this detection core (live overlay via AccessibilityService +
  MediaProjection, and/or a reliable Share-target "is this AI?" checker). iOS auto-overlay is
  not possible (sandbox).
