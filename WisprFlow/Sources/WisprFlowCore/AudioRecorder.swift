import AVFoundation

/// Records the microphone to a 16 kHz mono WAV (what Whisper wants) using
/// `AVAudioRecorder`, which writes a WAV container directly.
public final class AudioRecorder: NSObject, AudioRecording {
    private var recorder: AVAudioRecorder?
    private var fileURL: URL?

    public override init() { super.init() }

    public func start() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("wispr-\(UUID().uuidString).wav")
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatLinearPCM),
            AVSampleRateKey: 16_000,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
        ]
        let rec = try AVAudioRecorder(url: url, settings: settings)
        rec.record()
        recorder = rec
        fileURL = url
    }

    public func stop() async -> Data {
        guard let rec = recorder, let url = fileURL else { return Data() }
        rec.stop()
        recorder = nil
        fileURL = nil
        let data = (try? Data(contentsOf: url)) ?? Data()
        try? FileManager.default.removeItem(at: url)
        return data
    }

    /// Prompt for / check microphone access (TCC). Call once at launch.
    public static func requestPermission() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: .audio)
        default: return false
        }
    }

    public static var microphoneAuthorized: Bool {
        AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    }
}
