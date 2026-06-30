import Foundation

/// State of the dictation pipeline.
public enum FlowState: Equatable, Sendable {
    case idle
    case listening
    case processing
    case inserting
    case error(String)
}

// MARK: - Collaborator protocols (injected so the controller is testable)

public protocol AudioRecording: AnyObject {
    func start() throws
    /// Stop recording and return the captured WAV bytes.
    func stop() async -> Data
}

public protocol Transcriber: Sendable {
    func transcribe(wavData: Data) async throws -> String
    func cleanup(_ raw: String) async throws -> String
}

public protocol TextInserting: AnyObject {
    func insert(_ text: String)
}

@MainActor
public protocol StatusPresenting: AnyObject {
    func present(_ state: FlowState)
}

/// How the current recording was started — determines what stops it.
public enum ListenMode: Sendable { case hold, toggle }

/// Drives Idle → Listening → Processing → Inserting → Idle.
///
/// Two entry styles, mapped from fn gestures:
/// - **Hold** (push-to-talk): `beginListening(mode: .hold)` on hold-start, `endHold()`
///   on release.
/// - **Toggle** (hands-free): `toggle()` starts recording and stays listening; the next
///   `toggle()` stops and processes. A release/hold does not stop a toggle recording.
@MainActor
public final class FlowController {
    public private(set) var state: FlowState = .idle
    public private(set) var mode: ListenMode = .hold

    private let recorder: AudioRecording
    private let groq: Transcriber
    private let inserter: TextInserting
    private let presenter: StatusPresenting?
    /// Discard captures smaller than this (≈ a fraction of a second of 16k mono) so
    /// an accidental fn tap doesn't fire a Groq request.
    private let minAudioBytes: Int

    public init(recorder: AudioRecording,
                groq: Transcriber,
                inserter: TextInserting,
                presenter: StatusPresenting? = nil,
                minAudioBytes: Int = 6000) {
        self.recorder = recorder
        self.groq = groq
        self.inserter = inserter
        self.presenter = presenter
        self.minAudioBytes = minAudioBytes
    }

    /// Start recording in the given mode (defaults to push-to-talk hold).
    public func beginListening(mode: ListenMode = .hold) {
        guard state == .idle else { return }
        do {
            try recorder.start()
            self.mode = mode
            set(.listening)
        } catch {
            set(.error("Mic error: \(error.localizedDescription)"))
            resetSoon()
        }
    }

    /// Hold released — only stops a recording that was started by holding.
    public func endHold() async {
        guard state == .listening, mode == .hold else { return }
        await endListeningAndProcess()
    }

    /// Double-tap — toggle hands-free recording on, or stop+process if already on.
    public func toggle() async {
        switch state {
        case .idle:
            beginListening(mode: .toggle)
        case .listening where mode == .toggle:
            await endListeningAndProcess()
        default:
            break   // ignore double-tap during a hold or while processing
        }
    }

    /// fn released — run the full transcribe → cleanup → insert pipeline.
    public func endListeningAndProcess() async {
        guard state == .listening else { return }
        set(.processing)

        let wav = await recorder.stop()
        guard wav.count >= minAudioBytes else {
            set(.idle)                       // too short, silently drop
            return
        }

        do {
            let raw = try await groq.transcribe(wavData: wav)
            let cleaned = try await groq.cleanup(raw)
            guard !cleaned.isEmpty else { set(.idle); return }
            set(.inserting)
            inserter.insert(cleaned)
            set(.idle)
        } catch GroqError.httpError(let code) {
            set(.error("Groq HTTP \(code)"))
            resetSoon()
        } catch {
            set(.error("Error: \(error.localizedDescription)"))
            resetSoon()
        }
    }

    private func set(_ newState: FlowState) {
        state = newState
        presenter?.present(newState)
    }

    /// Clear an error back to idle after a short beat (HUD shows the error first).
    private func resetSoon() {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            if case .error = state { set(.idle) }
        }
    }
}
