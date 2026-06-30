# Wispr Flow (dupe)

A personal macOS voice-to-text app: **hold `fn`, talk, release** — your speech is
transcribed by Groq Whisper, cleaned up by a Groq LLM (fillers removed, corrections
resolved, punctuation/formatting added), and pasted into whatever text field has focus.
A small pill slides out beside the MacBook notch showing the logo and live status.

Built as a native Swift menu-bar agent. No Xcode required — only Command Line Tools.

## How it works

```
Idle ──hold fn──▶ Listening ──release fn──▶ Processing ──▶ Inserting ──▶ Idle
                  (mic + HUD)               (Whisper→LLM)   (clipboard+⌘V)
```

- `HotkeyMonitor` — CGEvent tap on the `fn` flag (push-to-talk)
- `AudioRecorder` — `AVAudioRecorder` → 16 kHz mono WAV
- `GroqClient` — `whisper-large-v3-turbo` transcription + `llama-3.3-70b-versatile` cleanup
- `TextInserter` — pasteboard + synthesized ⌘V (falls back to clipboard-only)
- `NotchHUD` / `LogoMark` — SwiftUI pill beside the notch
- `FlowController` — the state machine wiring it together

## 1. Configure your Groq API key

Either set an env var (for `swift run`) or write a config file (used by the built app):

```bash
mkdir -p ~/.wisprflow
cat > ~/.wisprflow/config.json <<'JSON'
{ "groqApiKey": "gsk_your_key_here", "hudSide": "right" }
JSON
```

Optional keys: `sttModel`, `cleanupModel`, `hudSide` (`"left"`/`"right"`).

## 2. Build the app

```bash
./build.sh          # produces WisprFlow.app, ad-hoc signed
open ./WisprFlow.app
```

It appears as a `waveform` icon in the menu bar (no dock icon). The menu shows live
permission status.

## 3. Grant permissions (one time)

System Settings → Privacy & Security:

- **Microphone** → enable Wispr Flow (prompted on first use)
- **Input Monitoring** → add/enable Wispr Flow  *(required to detect `fn`)*
- **Accessibility** → add/enable Wispr Flow  *(required to auto-paste with ⌘V)*

After enabling Input Monitoring/Accessibility, **quit and reopen** the app.

## 4. Free the `fn` key

System Settings → Keyboard → **"Press 🌐 key to"** → set to **Do Nothing** (or *Change
Input Source*) so holding `fn` doesn't trigger system dictation/emoji.

## 5. Use it

Put your cursor in any text field, **hold `fn`**, speak, **release**. The cleaned text
is pasted. If Accessibility isn't granted, the text is left on the clipboard — press ⌘V.

## Tests

Logic is covered by a dependency-free runner (CLT ships no XCTest):

```bash
swift run WisprFlowTests        # 41 checks: fn edge, config, Groq requests, state machine
```

## Notes / limitations

- The `fn` tap is gated on the physical fn keycode (63), so arrow/navigation keys —
  which also set the secondary-fn flag — do **not** false-trigger dictation.
- Groq bills a 10 s minimum per request.
- API key is read from env or `~/.wisprflow/config.json` only — never committed.
- Out of scope (MVP): voice edit commands, streaming partials, launch-at-login,
  notarized distribution.
