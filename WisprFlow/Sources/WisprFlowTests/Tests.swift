import Foundation
import WisprFlowCore

// MARK: fn edge detection

func testFnEdge(_ c: Check) {
    c.group("fn edge")
    let fn = FnFlag.secondaryFn
    let fnKey = FnFlag.functionKeyCode      // 63
    let arrowKey: Int64 = 123               // left-arrow also sets the fn flag

    c.equal(FnFlag.edge(wasDown: false, newFlags: fn, keyCode: fnKey), .down)
    c.equal(FnFlag.edge(wasDown: true, newFlags: 0, keyCode: fnKey), .up)
    // still held + cmd, fn key event → no transition
    c.equal(FnFlag.edge(wasDown: true, newFlags: fn | 0x100000, keyCode: fnKey), .none)
    // other modifier only
    c.equal(FnFlag.edge(wasDown: false, newFlags: 0x100000, keyCode: fnKey), .none)
    // arrow key sets the fn flag but must NOT start dictation
    c.equal(FnFlag.edge(wasDown: false, newFlags: fn, keyCode: arrowKey), .none)
    // arrow key released while fn genuinely held must NOT stop dictation
    c.equal(FnFlag.edge(wasDown: true, newFlags: 0, keyCode: arrowKey), .none)
}

// MARK: fn gesture recognizer

func testFnGesture(_ c: Check) {
    c.group("fn gesture")

    // Hold: down, still down past holdDelay → holdStart; release → holdEnd.
    do {
        let r = FnGestureRecognizer(holdDelayMs: 200, doubleWindowMs: 350)
        c.equal(r.down(at: 0), [])
        c.equal(r.flush(now: 200), [.holdStart])
        c.equal(r.up(at: 500), [.holdEnd])
    }

    // Double-tap: two quick taps within the window → doubleTap.
    do {
        let r = FnGestureRecognizer(holdDelayMs: 200, doubleWindowMs: 350)
        c.equal(r.down(at: 0), [])
        c.equal(r.up(at: 50), [])         // first tap
        c.equal(r.down(at: 120), [])
        c.equal(r.up(at: 170), [.doubleTap])
    }

    // Lone tap then nothing → no-op after window expires.
    do {
        let r = FnGestureRecognizer(holdDelayMs: 200, doubleWindowMs: 350)
        _ = r.down(at: 0)
        c.equal(r.up(at: 50), [])
        c.equal(r.flush(now: 500), [])
    }

    // Two SLOW taps (gap > window) are not a double-tap.
    do {
        let r = FnGestureRecognizer(holdDelayMs: 200, doubleWindowMs: 350)
        _ = r.down(at: 0); _ = r.up(at: 50)
        _ = r.flush(now: 450)             // first tap expires
        c.equal(r.down(at: 500), [])
        c.equal(r.up(at: 550), [])        // not a double-tap
    }

    // Tap then hold → holdStart (not doubleTap); release → holdEnd.
    do {
        let r = FnGestureRecognizer(holdDelayMs: 200, doubleWindowMs: 350)
        _ = r.down(at: 0); _ = r.up(at: 50)
        _ = r.down(at: 120)
        c.equal(r.flush(now: 320), [.holdStart])
        c.equal(r.up(at: 600), [.holdEnd])
    }

    // A quick tap never emits holdEnd.
    do {
        let r = FnGestureRecognizer(holdDelayMs: 200, doubleWindowMs: 350)
        _ = r.down(at: 0)
        let up = r.up(at: 40)
        c.isTrue(!up.contains(.holdEnd), "quick tap must not emit holdEnd")
    }
}

// MARK: Config

func testConfig(_ c: Check) {
    c.group("config")
    let file = #"{"groqApiKey":"file-key","sttModel":"whisper-large-v3","hudSide":"left"}"#
        .data(using: .utf8)

    // env wins over file
    if let cfg = try? Config.resolve(env: ["GROQ_API_KEY": "env-key"], fileJSON: file) {
        c.equal(cfg.groqApiKey, "env-key")
    } else { c.isTrue(false, "env-precedence resolve threw") }

    // file fallback + parsed settings
    if let cfg = try? Config.resolve(env: [:], fileJSON: file) {
        c.equal(cfg.groqApiKey, "file-key")
        c.equal(cfg.sttModel, "whisper-large-v3")
        c.equal(cfg.hudSide, .left)
        c.equal(cfg.cleanupModel, Config.defaultCleanupModel)
    } else { c.isTrue(false, "file-fallback resolve threw") }

    // defaults
    if let cfg = try? Config.resolve(env: ["GROQ_API_KEY": "k"], fileJSON: nil) {
        c.equal(cfg.sttModel, Config.defaultSTTModel)
        c.equal(cfg.hudSide, .right)
    } else { c.isTrue(false, "defaults resolve threw") }

    // missing key throws
    c.throwsError(ConfigError.missingAPIKey) {
        _ = try Config.resolve(env: [:], fileJSON: nil)
    }

    // empty env key ignored
    if let cfg = try? Config.resolve(env: ["GROQ_API_KEY": ""], fileJSON: file) {
        c.equal(cfg.groqApiKey, "file-key")
    } else { c.isTrue(false, "empty-env resolve threw") }
}

// MARK: Groq request building & parsing

func testGroqRequests(_ c: Check) {
    c.group("groq requests")

    let req = GroqRequest.transcription(apiKey: "secret",
                                        model: "whisper-large-v3-turbo",
                                        wavData: Data("RIFFfakewav".utf8),
                                        boundary: "BOUND")
    c.equal(req.url, GroqEndpoint.transcriptions)
    c.equal(req.httpMethod, "POST")
    c.equal(req.value(forHTTPHeaderField: "Authorization"), "Bearer secret")
    c.equal(req.value(forHTTPHeaderField: "Content-Type"), "multipart/form-data; boundary=BOUND")
    let body = String(decoding: req.httpBody ?? Data(), as: UTF8.self)
    c.isTrue(body.contains("name=\"model\""), "missing model field")
    c.isTrue(body.contains("whisper-large-v3-turbo"), "missing model value")
    c.isTrue(body.contains("name=\"file\"; filename=\"audio.wav\""), "missing file part")
    c.isTrue(body.contains("--BOUND--"), "missing closing boundary")

    if let text = try? GroqRequest.parseTranscription(Data(#"{"text":"hello world"}"#.utf8)) {
        c.equal(text, "hello world")
    } else { c.isTrue(false, "parseTranscription threw") }

    if let creq = try? GroqRequest.cleanup(apiKey: "secret",
                                           model: "llama-3.3-70b-versatile",
                                           rawText: "um hello"),
       let cbody = creq.httpBody,
       let json = (try? JSONSerialization.jsonObject(with: cbody)) as? [String: Any],
       let messages = json["messages"] as? [[String: String]] {
        c.equal(creq.url, GroqEndpoint.chatCompletions)
        c.equal(json["model"] as? String ?? "", "llama-3.3-70b-versatile")
        c.equal(messages.first?["role"] ?? "", "system")
        c.equal(messages.first?["content"] ?? "", GroqRequest.cleanupSystemPrompt)
        // raw transcript is wrapped in tags but must still be present verbatim
        c.isTrue((messages.last?["content"] ?? "").contains("um hello"), "user msg missing transcript")
        c.isTrue((messages.last?["content"] ?? "").contains("<transcript>"), "user msg missing wrapper")
    } else { c.isTrue(false, "cleanup request build failed") }

    let cleanData = Data(#"{"choices":[{"message":{"role":"assistant","content":"  Hi.  "}}]}"#.utf8)
    if let cleaned = try? GroqRequest.parseCleanup(cleanData) {
        c.equal(cleaned, "Hi.")
    } else { c.isTrue(false, "parseCleanup threw") }

    c.throwsError(GroqError.emptyResponse) {
        _ = try GroqRequest.parseCleanup(Data(#"{"choices":[]}"#.utf8))
    }
}

// MARK: FlowController state machine

@MainActor
func testFlowController(_ c: Check) async {
    c.group("flow controller")

    func make(wav: Data = Data(count: 8000))
        -> (FlowController, FakeRecorder, FakeTranscriber, FakeInserter, FakePresenter) {
        let rec = FakeRecorder(cannedWav: wav)
        let groq = FakeTranscriber()
        let ins = FakeInserter()
        let pres = FakePresenter()
        return (FlowController(recorder: rec, groq: groq, inserter: ins, presenter: pres),
                rec, groq, ins, pres)
    }

    // happy path
    do {
        let (ctrl, rec, _, ins, pres) = make()
        ctrl.beginListening()
        c.equal(ctrl.state, .listening)
        c.equal(rec.startCount, 1)
        await ctrl.endListeningAndProcess()
        c.equal(ctrl.state, .idle)
        c.equal(ins.inserted, ["Hello world."])
        c.equal(pres.states, [.listening, .processing, .inserting, .idle])
    }

    // re-entrant fn-down ignored
    do {
        let (ctrl, rec, _, _, _) = make()
        ctrl.beginListening()
        ctrl.beginListening()
        c.equal(rec.startCount, 1)
    }

    // too-short audio dropped, no Groq call, nothing inserted
    do {
        let (ctrl, _, _, ins, _) = make(wav: Data(count: 100))
        ctrl.beginListening()
        await ctrl.endListeningAndProcess()
        c.equal(ctrl.state, .idle)
        c.isTrue(ins.inserted.isEmpty, "should not insert on short audio")
    }

    // transcription error → error state, nothing inserted
    do {
        let (ctrl, _, groq, ins, _) = make()
        groq.transcribeError = GroqError.httpError(401)
        ctrl.beginListening()
        await ctrl.endListeningAndProcess()
        c.equal(ctrl.state, .error("Groq HTTP 401"))
        c.isTrue(ins.inserted.isEmpty, "should not insert on error")
    }

    // process ignored when not listening
    do {
        let (ctrl, _, _, ins, _) = make()
        await ctrl.endListeningAndProcess()
        c.equal(ctrl.state, .idle)
        c.isTrue(ins.inserted.isEmpty, "should not insert when idle")
    }

    // toggle on → listening (toggle mode); toggle off → process + insert.
    do {
        let (ctrl, _, _, ins, _) = make()
        await ctrl.toggle()
        c.equal(ctrl.state, .listening)
        c.equal(ctrl.mode, .toggle)
        await ctrl.toggle()
        c.equal(ctrl.state, .idle)
        c.equal(ins.inserted, ["Hello world."])
    }

    // endHold does NOT stop a toggle recording (only a double-tap does).
    do {
        let (ctrl, _, _, ins, _) = make()
        await ctrl.toggle()
        await ctrl.endHold()                 // simulate a stray hold-release
        c.equal(ctrl.state, .listening)      // still recording
        c.isTrue(ins.inserted.isEmpty, "endHold must not stop toggle recording")
    }

    // endHold stops a hold recording.
    do {
        let (ctrl, _, _, ins, _) = make()
        ctrl.beginListening(mode: .hold)
        await ctrl.endHold()
        c.equal(ctrl.state, .idle)
        c.equal(ins.inserted, ["Hello world."])
    }

    // double-tap ignored during a hold recording.
    do {
        let (ctrl, _, _, ins, _) = make()
        ctrl.beginListening(mode: .hold)
        await ctrl.toggle()                  // should be ignored
        c.equal(ctrl.state, .listening)
        c.isTrue(ins.inserted.isEmpty, "toggle must not fire mid-hold")
    }
}
