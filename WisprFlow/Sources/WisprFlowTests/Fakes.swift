import Foundation
import WisprFlowCore

final class FakeRecorder: AudioRecording {
    var startCount = 0
    var cannedWav: Data
    var throwOnStart: Error?
    init(cannedWav: Data) { self.cannedWav = cannedWav }
    func start() throws {
        if let e = throwOnStart { throw e }
        startCount += 1
    }
    func stop() async -> Data { cannedWav }
}

final class FakeTranscriber: Transcriber, @unchecked Sendable {
    var rawResult = "um hello world"
    var cleanResult = "Hello world."
    var transcribeError: Error?
    var cleanupError: Error?
    func transcribe(wavData: Data) async throws -> String {
        if let e = transcribeError { throw e }
        return rawResult
    }
    func cleanup(_ raw: String) async throws -> String {
        if let e = cleanupError { throw e }
        return cleanResult
    }
}

final class FakeInserter: TextInserting {
    var inserted: [String] = []
    func insert(_ text: String) { inserted.append(text) }
}

final class FakePresenter: StatusPresenting {
    var states: [FlowState] = []
    func present(_ state: FlowState) { states.append(state) }
}
