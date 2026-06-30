import AppKit
import WisprFlowCore

// `WisprFlow selftest <wav>` — run a WAV through the Groq transcribe→cleanup
// pipeline and print the result, then exit. Verifies the cloud half (API key +
// models) without the microphone or any TCC permissions.
let arguments = CommandLine.arguments
if arguments.count >= 3, arguments[1] == "selftest" {
    let wavPath = arguments[2]
    let done = DispatchSemaphore(value: 0)
    Task {
        do {
            let config = try Config.load()
            let data = try Data(contentsOf: URL(fileURLWithPath: wavPath))
            let groq = GroqClient(config: config)
            FileHandle.standardError.write(Data("Transcribing \(data.count) bytes via \(config.sttModel)…\n".utf8))
            let raw = try await groq.transcribe(wavData: data)
            print("RAW:     \(raw)")
            let cleaned = try await groq.cleanup(raw)
            print("CLEANED: \(cleaned)")
        } catch {
            FileHandle.standardError.write(Data("selftest error: \(error)\n".utf8))
            exit(2)
        }
        done.signal()
    }
    done.wait()
    exit(0)
}

// Background agent app: no dock icon, lives in the menu bar.
// The executable's main thread is the main actor at runtime.
MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
