import AVFoundation
import Speech
import SwiftUI
import UIKit

@main struct SkillTypePhoneApp: App {
    var body: some Scene { WindowGroup { DictationScreen() } }
}

struct DictationScreen: View {
    @StateObject private var model = Dictation()
    @StateObject private var history = TranscriptHistory()
    @Environment(\.scenePhase) private var scenePhase
    var body: some View {
        NavigationStack {
            Form {
                Section("On-device dictation") {
                    Picker("Language", selection: $model.locale) {
                        Text("English (India)").tag("en-IN")
                        Text("English (US)").tag("en-US")
                        Text("English (UK)").tag("en-GB")
                        Text("Hindi").tag("hi-IN")
                        Text("Bengali").tag("bn-IN")
                    }.disabled(model.phase != .idle && model.phase != .ready)
                    switch model.phase {
                    case .idle: Button("Record") { Task { await model.start() } }
                    case .recording: Button("Stop recording") { model.stop() }
                    case .ready:
                        Button(model.isPlaying ? "Stop preview" : "Play recording") { model.togglePlayback() }
                        Button("Transcribe on this iPhone") { Task { await model.transcribe() } }
                        Button("Discard recording", role: .destructive) { model.cancel() }
                    case .preparing: ProgressView("Requesting access")
                    case .transcribing: ProgressView("Transcribing on this iPhone")
                    }
                    if model.phase != .idle && model.phase != .ready {
                        Button("Cancel", role: .cancel) { model.cancel() }
                    }
                    if let error = model.error { Text(error).foregroundStyle(.red) }
                }
                Section("Transcript") {
                    TextEditor(text: $model.text).frame(minHeight: 140)
                        .accessibilityLabel("Transcript")
                    if !model.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Button("Copy") { UIPasteboard.general.string = model.text }
                        Button("Save edited copy") { history.save(model.text, locale: model.locale) }
                        ShareLink(item: model.text) { Label("Share", systemImage: "square.and.arrow.up") }
                    }
                }
                Section("History") { NavigationLink("Saved transcripts") { HistoryScreen(history: history) }; if let error = history.error { Text(error).foregroundStyle(.red) } }
                Text("Finished transcripts are saved on this iPhone and may be included in device backups.").font(.footnote).foregroundStyle(.secondary)
            }.navigationTitle("SkillType")
                .onAppear { model.onFinalTranscript = { text, locale in history.save(text, locale: locale) } }
        }.onChange(of: scenePhase) { _, phase in
            if phase == .background { model.cancel() }
        }
    }
}

@MainActor final class Dictation: ObservableObject {
    enum Phase { case idle, preparing, recording, ready, transcribing }
    @Published var phase: Phase = .idle
    @Published var text = ""
    @Published var locale = "en-IN"
    @Published var error: String?
    var onFinalTranscript: ((String, String) -> Void)?
    @Published private(set) var isPlaying = false
    private var generation = UUID()
    private var recorder: AVAudioRecorder?
    private var player: AVAudioPlayer?
    private var playbackDeadline: Task<Void, Never>?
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
        guard phase == .recording, audioURL != nil else { return }
        deadline?.cancel()
        recorder?.stop()
        recorder = nil
        deactivate()
        phase = .ready
    }

    func togglePlayback() {
        guard phase == .ready, let url = audioURL else { return }
        if isPlaying { stopPlayback(); return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, options: .mixWithOthers)
            try session.setActive(true)
            activeSession = true
            let output = try AVAudioPlayer(contentsOf: url)
            player = output
            guard output.play() else { throw CocoaError(.fileReadUnknown) }
            isPlaying = true
            error = nil
            playbackDeadline = Task { [weak self] in
                try? await Task.sleep(for: .seconds(output.duration))
                guard !Task.isCancelled else { return }
                self?.stopPlayback()
            }
        } catch {
            stopPlayback()
            self.error = "Couldn’t play the recording. Discard this take and record again."
        }
    }

    private func stopPlayback() {
        playbackDeadline?.cancel()
        playbackDeadline = nil
        player?.stop()
        player = nil
        if isPlaying || phase == .ready { deactivate() }
        isPlaying = false
    }

    func transcribe() async {
        guard phase == .ready, let url = audioURL else { return }
        stopPlayback()
        phase = .preparing
        error = nil
        let id = UUID()
        generation = id
        let speech = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        guard id == generation else { return }
        guard speech == .authorized else {
            recognitionFailed("Allow Speech Recognition in Settings to transcribe.")
            return
        }
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: locale)),
              recognizer.supportsOnDeviceRecognition, recognizer.isAvailable else {
            recognitionFailed("On-device recognition is unavailable for this language. Try another language without re-recording.")
            return
        }
        self.recognizer = recognizer
        phase = .transcribing
        let selectedLocale = locale
        let request = SFSpeechURLRecognitionRequest(url: url)
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = false
        recognition = recognizer.recognitionTask(with: request) { [weak self] result, failure in
            let final = result?.isFinal == true ? result?.bestTranscription.formattedString : nil
            let errorMessage = failure.map { Self.recognitionMessage(for: $0 as NSError, locale: selectedLocale) }
            Task { @MainActor in
                guard let self, self.generation == id else { return }
                if let final, !final.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    self.text = final
                    self.onFinalTranscript?(final, selectedLocale)
                    self.cancel()
                } else if let errorMessage {
                    self.recognitionFailed(errorMessage)
                } else if final != nil {
                    self.recognitionFailed("No speech detected. Play the recording to check the microphone.")
                }
            }
        }
        deadline = Task { [weak self] in
            try? await Task.sleep(for: .seconds(25))
            guard !Task.isCancelled, let self, self.generation == id else { return }
            self.recognitionFailed("Transcription timed out. Retry this recording.")
        }
    }

    private func recognitionFailed(_ message: String) {
        generation = UUID()
        deadline?.cancel()
        deadline = nil
        recognition?.cancel()
        recognition = nil
        recognizer = nil
        phase = .ready
        error = message
    }

    func cancel() {
        error = nil
        stopPlayback()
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
    nonisolated private static func recognitionMessage(for error: NSError, locale: String) -> String {
        var current: NSError? = error
        for _ in 0..<4 {
            guard let issue = current else { break }
            if issue.domain == "kLSRErrorDomain", [101, 102].contains(issue.code) {
                let language = Locale(identifier: "en").localizedString(forIdentifier: locale) ?? locale
                #if targetEnvironment(simulator)
                return "The simulator is missing the on-device speech model for \(language). Try another language or test on a physical iPhone."
                #else
                return "The on-device speech model for \(language) isn’t available. Try another language."
                #endif
            }
            if issue.domain == "kAFAssistantErrorDomain", issue.code == 1110 {
                return "No speech detected. Check the microphone and try again."
            }
            if issue.domain == "kLSRErrorDomain", issue.code == 201 {
                return "Speech recognition is disabled. Check your device’s Dictation settings."
            }
            current = issue.userInfo[NSUnderlyingErrorKey] as? NSError
        }
        return "On-device speech recognition failed. Try again or choose another language."
    }

    private func fail(_ message: String) { cancel(); error = message }
}
struct TranscriptEntry: Identifiable, Codable {
    let id: UUID
    let date: Date
    let locale: String
    let text: String
}

@MainActor final class TranscriptHistory: ObservableObject {
    @Published private(set) var entries: [TranscriptEntry] = []
    @Published var error: String?
    private var fileURL: URL?
    private var canWrite = false
    init() {
        do {
            let folder = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true).appendingPathComponent("SkillType", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent("history.json")
            fileURL = url
            if FileManager.default.fileExists(atPath: url.path) {
                entries = try JSONDecoder().decode([TranscriptEntry].self, from: Data(contentsOf: url))
            }
            canWrite = true
        } catch {
            self.error = "History could not be opened. Existing data was not changed."
        }
    }
    
    func save(_ text: String, locale: String) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        commit([TranscriptEntry(id: UUID(), date: Date(), locale: locale, text: text)] + entries)
    }
    
    func delete(_ offsets: IndexSet) {
        var next = entries
        next.remove(atOffsets: offsets)
        commit(next)
    }
    
    private func commit(_ next: [TranscriptEntry]) {
        guard canWrite, let fileURL else { if error == nil { error = "History is unavailable." }; return }
        do {
            let data = try JSONEncoder().encode(next)
            try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            entries = next
            error = nil
        } catch {
            self.error = "History could not be saved. Please try again."
        }
    }
}
struct HistoryScreen: View {
    @ObservedObject var history: TranscriptHistory
    var body: some View {
        List {
            if history.entries.isEmpty && history.error == nil { Text("No saved transcripts yet.").foregroundStyle(.secondary) }
            ForEach(history.entries) { entry in NavigationLink { HistoryDetail(entry: entry) } label: { VStack(alignment: .leading, spacing: 4) { Text(entry.text).lineLimit(2); Text(entry.date, style: .date).font(.caption).foregroundStyle(.secondary) } } }.onDelete(perform: history.delete)
            if let error = history.error { Text(error).foregroundStyle(.red) }
            Text("Saved on this iPhone and may be included in device backups.").font(.footnote).foregroundStyle(.secondary)
        }.navigationTitle("History")
    }
}
struct HistoryDetail: View {
    let entry: TranscriptEntry
    var body: some View {
        Form {
            Section("Transcript") { Text(entry.text).textSelection(.enabled) }
            Section { Button("Copy") { UIPasteboard.general.string = entry.text }; ShareLink(item: entry.text) { Label("Share", systemImage: "square.and.arrow.up") } }
            Section("Saved") { Text(entry.date, style: .date); Text(entry.locale).font(.caption) }
        }.navigationTitle("Transcript")
    }
}
