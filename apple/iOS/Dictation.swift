import AVFoundation
import Speech
import SwiftUI

/// On-device-if-possible dictation for the capture bar: `SFSpeechRecognizer` fed by `AVAudioEngine`'s mic tap.
/// Needs only the speech and microphone usage strings, no entitlement.
@MainActor @Observable
final class Dictation {
    private(set) var listening = false
    var error: String?

    @ObservationIgnored private var engine: AVAudioEngine?
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?

    /// Starts listening, calling `heard` with the whole transcript so far; a second call stops.
    func toggle(heard: @escaping @MainActor @Sendable (String) -> Void) async {
        if listening { stop(); return }
        error = nil
        guard await Self.authorize() else {
            error = "Allow Speech Recognition and the Microphone for Nook in Settings."
            return
        }
        do {
            try start(heard)
        } catch {
            stop()
            self.error = "Dictation isn't available right now."
        }
    }

    func stop() {
        engine?.stop()
        engine?.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.finish()
        engine = nil
        request = nil
        task = nil
        listening = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func start(_ heard: @escaping @MainActor @Sendable (String) -> Void) throws {
        guard let recognizer = SFSpeechRecognizer(), recognizer.isAvailable else { throw DictationError.unavailable }
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .measurement, options: .duckOthers)
        try session.setActive(true, options: .notifyOthersOnDeactivation)

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        if recognizer.supportsOnDeviceRecognition { request.requiresOnDeviceRecognition = true }
        let engine = AVAudioEngine()
        let input = engine.inputNode
        input.installTap(onBus: 0, bufferSize: 1024, format: input.outputFormat(forBus: 0), block: Self.feed(request))
        engine.prepare()
        try engine.start()

        self.engine = engine
        self.request = request
        task = recognizer.recognitionTask(with: request, resultHandler: Self.results(heard: heard) { [weak self] in self?.stop() })
        listening = true
    }

    // Built outside the main actor: the audio tap and the recognizer call back on their own queues.
    private nonisolated static func feed(_ request: SFSpeechAudioBufferRecognitionRequest) -> AVAudioNodeTapBlock {
        nonisolated(unsafe) let request = request
        return { buffer, _ in request.append(buffer) }
    }

    private nonisolated static func results(heard: @escaping @MainActor @Sendable (String) -> Void,
                                            done: @escaping @MainActor @Sendable () -> Void) -> (SFSpeechRecognitionResult?, Error?) -> Void {
        { result, error in
            let text = result?.bestTranscription.formattedString
            let final = (result?.isFinal ?? false) || error != nil
            Task { @MainActor in
                if let text { heard(text) }
                if final { done() }
            }
        }
    }

    private nonisolated static func authorize() async -> Bool {
        let speech = await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
            SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0 == .authorized) }
        }
        guard speech else { return false }
        return await AVAudioApplication.requestRecordPermission()
    }

    enum DictationError: Error { case unavailable }
}
