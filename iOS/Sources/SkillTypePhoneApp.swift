import AVFoundation
import Speech
import SwiftUI
import UIKit

@main struct SkillTypePhoneApp: App {
    var body: some Scene { WindowGroup { DictationScreen() } }
}

struct DictationScreen: View {
    @StateObject private var model = Dictation()
    @Environment(\.scenePhase) private var scenePhase
    var body: some View {
        NavigationStack {
            Form {
                Section("On-device dictation") {
                    Picker("Language", selection: $model.locale) {
                        Text("English (India)").tag("en-IN")
                        Text("Hindi").tag("hi-IN")
                        Text("Bengali").tag("bn-IN")
                    }.disabled(model.phase != .idle)
                    switch model.phase {
                    case .idle: Button("Record") { Task { await model.start() } }
                    case .recording: Button("Stop and transcribe") { model.stop() }
                    case .preparing: ProgressView("Requesting access")
                    case .transcribing: ProgressView("Transcribing on this iPhone")
                    }
                    if model.phase != .idle {
                        Button("Cancel", role: .cancel) { model.cancel() }
                    }
                    if let error = model.error { Text(error).foregroundStyle(.red) }
                }
                Section("Transcript") {
                    TextEditor(text: $model.text).frame(minHeight: 140)
                        .accessibilityLabel("Transcript")
                    if !model.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Button("Copy") { UIPasteboard.general.string = model.text }
                        ShareLink(item: model.text) { Label("Share", systemImage: "square.and.arrow.up") }
                    }
                }
            }.navigationTitle("SkillType")
        }.onChange(of: scenePhase) { _, phase in
            if phase == .background { model.cancel() }
        }
    }
}

@MainActor final class Dictation: ObservableObject {
    enum Phase { case idle, preparing, recording, transcribing }
    @Published var phase: Phase = .idle
    @Published var text = ""
    @Published var locale = "en-IN"
    @Published var error: String?
    private var generation = UUID()
    private var recorder: AVAudioRecorder?
    private var recognizer: SFSpeechRecognizer?
    private var recognition: SFSpeechRecognitionTask?
    private var audioURL: URL?
    private var deadline: Task<Void, Never>?
    private var activeSession = false

    func start() async {
        guard phase == .idle else { return }
        phase = .preparing
        error = nil
        let id = generation
        let microphone = await AVAudioApplication.requestRecordPermission()
        guard id == generation else { return }
        guard microphone else { fail("Allow microphone access in Settings to record."); return }
        let speech = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        guard id == generation else { return }
        guard speech == .authorized else { fail("Allow Speech Recognition in Settings to transcribe."); return }
        guard let engine = SFSpeechRecognizer(locale: Locale(identifier: locale)),
              engine.supportsOnDeviceRecognition, engine.isAvailable else {
            fail("On-device recognition is unavailable for this language on this iPhone.")
            return
        }
        recognizer = engine
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement)
            try session.setActive(true)
            activeSession = true
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("skilltype-\(id).wav")
            audioURL = url
            let r = try AVAudioRecorder(url: url, settings: [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: 16_000,
                AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: 16
            ])
            recorder = r
            guard r.record(forDuration: 55) else { fail("The microphone could not start."); return }
            phase = .recording
            deadline = Task { [weak self] in
                try? await Task.sleep(for: .seconds(54))
                guard !Task.isCancelled, let self, self.generation == id else { return }
                self.stop()
            }
        } catch { fail("The microphone could not start.") }
    }

    func stop() {
        guard phase == .recording, let url = audioURL, let recognizer else { return }
        deadline?.cancel()
        recorder?.stop()
        recorder = nil
        deactivate()
        phase = .transcribing
        let id = generation
        let request = SFSpeechURLRecognitionRequest(url: url)
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = false
        recognition = recognizer.recognitionTask(with: request) { [weak self] result, failure in
            let final = result?.isFinal == true ? result?.bestTranscription.formattedString : nil
            let failed = failure != nil
            Task { @MainActor in
                guard let self, self.generation == id else { return }
                if let final, !final.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    self.text = final
                    self.cancel()
                } else if failed || final != nil { self.fail("No speech could be transcribed. Try a shorter recording.") }
            }
        }
        deadline = Task { [weak self] in
            try? await Task.sleep(for: .seconds(25))
            guard !Task.isCancelled, let self, self.generation == id else { return }
            self.fail("Transcription timed out. Try again.")
        }
    }

    func cancel() {
        generation = UUID()
        deadline?.cancel()
        deadline = nil
        recorder?.stop()
        recorder = nil
        recognition?.cancel()
        recognition = nil
        recognizer = nil
        if let audioURL { try? FileManager.default.removeItem(at: audioURL) }
        audioURL = nil
        deactivate()
        phase = .idle
    }
    private func deactivate() {
        guard activeSession else { return }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        activeSession = false
    }
    private func fail(_ message: String) { cancel(); error = message }
}
