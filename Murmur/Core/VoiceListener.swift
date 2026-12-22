import AVFoundation
import Speech

/// Listens once and returns what you said, stopping by itself when you pause.
/// Uses Apple's speech recognition, on the device when it supports the language.
@MainActor
final class VoiceListener {
    enum Failure: LocalizedError {
        case notAllowed, unavailable

        var errorDescription: String? {
            switch self {
            case .notAllowed: return "פתח את Murmur ← הגדרות ← אשר מיקרופון וזיהוי דיבור."
            case .unavailable: return "זיהוי הדיבור לא זמין כרגע. נסה שוב."
            }
        }
    }

    /// Microphone and speech recognition: both must be allowed, once, while Murmur is open.
    static var isAllowed: Bool {
        SFSpeechRecognizer.authorizationStatus() == .authorized
            && AVAudioApplication.shared.recordPermission == .granted
    }

    static func requestPermission() async -> Bool {
        let speech = await withCheckedContinuation { (done: CheckedContinuation<Bool, Never>) in
            SFSpeechRecognizer.requestAuthorization { done.resume(returning: $0 == .authorized) }
        }
        let mic = await AVAudioApplication.requestRecordPermission()
        return speech && mic
    }

    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var heard = ""
    private var lastChange = Date()
    private var finished = false

    /// - Parameters:
    ///   - pause: seconds of quiet after you speak that end the listening
    ///   - waitForSpeech: how long to wait for you to start
    ///   - maxSeconds: the longest a message can be
    func listen(locale: Locale = Locale(identifier: "he-IL"), pause: Double = 1.6,
                waitForSpeech: Double = 7, maxSeconds: Double = 45) async throws -> String {
        guard Self.isAllowed else { throw Failure.notAllowed }
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.isAvailable else {
            throw Failure.unavailable
        }

        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .measurement, options: [.duckOthers])
        try session.setActive(true, options: .notifyOthersOnDeactivation)
        defer { try? session.setActive(false, options: .notifyOthersOnDeactivation) }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        if recognizer.supportsOnDeviceRecognition { request.requiresOnDeviceRecognition = true }
        self.request = request

        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format, block: Self.tap(into: request))
        engine.prepare()
        try engine.start()

        heard = ""
        lastChange = Date()
        finished = false
        task = recognizer.recognitionTask(with: request, resultHandler: Self.handler { [weak self] text, done in
            guard let self, !self.finished else { return }
            if let text, text != self.heard {
                self.heard = text
                self.lastChange = Date()
            }
            if done { self.finished = true }
        })

        let started = Date()
        while !finished {
            try? await Task.sleep(for: .milliseconds(200))
            let now = Date()
            let quiet = now.timeIntervalSince(lastChange)
            if !heard.isEmpty && quiet >= pause { break }
            if heard.isEmpty && now.timeIntervalSince(started) >= waitForSpeech { break }
            if now.timeIntervalSince(started) >= maxSeconds { break }
        }
        stop()
        return heard.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // Built outside the main actor: the audio and speech callbacks arrive on their own threads.
    nonisolated private static func tap(into request: SFSpeechAudioBufferRecognitionRequest) -> AVAudioNodeTapBlock {
        { buffer, _ in request.append(buffer) }
    }

    nonisolated private static func handler(
        _ update: @escaping @MainActor (String?, Bool) -> Void
    ) -> (SFSpeechRecognitionResult?, Error?) -> Void {
        { result, error in
            let text = result?.bestTranscription.formattedString
            let done = (result?.isFinal ?? false) || error != nil
            Task { @MainActor in update(text, done) }
        }
    }

    private func stop() {
        finished = true
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.cancel()
        request = nil
        task = nil
    }
}
