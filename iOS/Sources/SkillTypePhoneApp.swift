import AVFoundation
import EventKit
import Speech
import SwiftUI
import UIKit
import UserNotifications

@main struct SkillTypePhoneApp: App {
    @AppStorage("skilltype.appearance") private var appearance = "System"
    var body: some Scene {
        WindowGroup {
            SkillTypeHome().preferredColorScheme(appearance == "Light" ? .light : appearance == "Dark" ? .dark : nil)
        }
    }
}

private enum PhonePalette {
    static let paper = Color(red: 0.969, green: 0.961, blue: 0.937)
    static let ink = Color(red: 0.082, green: 0.145, blue: 0.133)
    static let teal = Color(red: 0.031, green: 0.40, blue: 0.353)
    static let mint = Color(red: 0.867, green: 0.945, blue: 0.910)
    static let night = Color(red: 0.051, green: 0.098, blue: 0.094)
}

private struct SkillTypeMark: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 13).fill(PhonePalette.teal)
            HStack(spacing: 3) {
                ForEach(Array([9.0, 16, 24, 16, 9].enumerated()), id: \.offset) { bar in
                    Capsule().fill(.white).frame(width: 3, height: bar.element)
                }
            }
        }
        .frame(width: 44, height: 44)
        .accessibilityHidden(true)
    }
}

private struct SkillTypeIntro: View {
    let finish: () -> Void
    @State private var phase = 0
    private let scales: [CGFloat] = [1, 0.48, 1.28, 0.06]
    private let fills: [Double] = [0.18, 0.26, 0.34, 0.0]

    var body: some View {
        ZStack {
            PhonePalette.night.ignoresSafeArea()
            Ellipse()
                .fill(PhonePalette.teal.opacity(fills[phase]))
                .frame(width: 176, height: 110)
                .blur(radius: 24)
                .scaleEffect(scales[phase])
                .accessibilityHidden(true)
            VStack(spacing: 13) {
                SkillTypeMark().scaleEffect(1.45).padding(10)
                Text("SkillType")
                    .font(.system(.largeTitle, design: .default, weight: .bold))
                    .foregroundStyle(.white)
            }
            .scaleEffect(x: scales[phase], y: scales[phase] * (phase == 1 ? 0.76 : 1))
            .opacity(phase == 3 ? 0.12 : 1)
            .accessibilityHidden(true)
        }
        .safeAreaInset(edge: .bottom, alignment: .trailing) {
            Button(action: finish) {
                Text("Skip intro").font(.subheadline.weight(.semibold))
                    .foregroundStyle(PhonePalette.ink)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .background(PhonePalette.mint, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.trailing, 24)
        }
        .task {
            do {
                try await Task.sleep(for: .milliseconds(140))
                withAnimation(.easeInOut(duration: 0.23)) { phase = 1 }
                try await Task.sleep(for: .milliseconds(250))
                withAnimation(.easeOut(duration: 0.29)) { phase = 2 }
                try await Task.sleep(for: .milliseconds(320))
                withAnimation(.easeIn(duration: 0.28)) { phase = 3 }
                try await Task.sleep(for: .milliseconds(310))
                finish()
            } catch { return }
        }
    }
}

struct SkillTypeHome: View {
    private enum Tab: Hashable { case home, history, meetings, tools }
    @StateObject private var history = TranscriptHistory()
    @StateObject private var tools = WritingTools()
    @State private var tab = Tab.home
    @State private var launchFinished = false
    @AppStorage("skilltype.appearance") private var appearance = "System"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    private var surface: Color { scheme == .dark ? PhonePalette.night : PhonePalette.paper }
    private var cardSurface: Color { scheme == .dark ? Color(uiColor: .secondarySystemGroupedBackground) : .white }
    private var accent: Color { scheme == .dark ? PhonePalette.mint : PhonePalette.teal }
    private var showIntro: Bool { !launchFinished && !reduceMotion }

    var body: some View {
        ZStack {
            TabView(selection: $tab) {
                NavigationStack { home }
                    .tabItem { Label("Home", systemImage: "house") }
                    .tag(Tab.home)
                NavigationStack { HistoryScreen(history: history) }
                    .tabItem { Label("History", systemImage: "clock") }
                    .tag(Tab.history)
                NavigationStack { NotetakerHome(history: history, tools: tools, meetingsTab: true) }
                    .tabItem { Label("Meetings", systemImage: "calendar") }
                    .tag(Tab.meetings)
                NavigationStack { toolList }
                    .tabItem { Label("Tools", systemImage: "square.grid.2x2") }
                    .tag(Tab.tools)
            }
            .tint(accent)
            .accessibilityHidden(showIntro)
            .allowsHitTesting(!showIntro)
            if showIntro {
                SkillTypeIntro(finish: finishLaunch).transition(.opacity).zIndex(1)
            }
        }
        .onAppear { if reduceMotion { launchFinished = true } }
        .onChange(of: reduceMotion) { _, enabled in if enabled { launchFinished = true } }
    }

    private func finishLaunch() {
        withAnimation(.easeOut(duration: 0.22)) { launchFinished = true }
    }

    private var home: some View {
        page {
            HStack(spacing: 12) {
                SkillTypeMark()
                Text("SkillType").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                themeToggle
            }
            VStack(alignment: .leading, spacing: 13) {
                Text("ON-DEVICE DICTATION")
                    .font(.caption.weight(.semibold)).tracking(1.2).foregroundStyle(PhonePalette.mint)
                Text("Say it.\nMake it yours.")
                    .font(.largeTitle.bold()).foregroundStyle(.white)
                    .accessibilityAddTraits(.isHeader)
                Text("Turn a quick thought into editable text.")
                    .font(.subheadline).foregroundStyle(PhonePalette.mint)
                NavigationLink {
                    DictationScreen(history: history, tools: tools)
                } label: {
                    Text("Start dictation").font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .foregroundStyle(PhonePalette.ink)
                        .background(PhonePalette.mint, in: RoundedRectangle(cornerRadius: 17))
                }
                .buttonStyle(.plain)
                .padding(.top, 5)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .background(PhonePalette.ink, in: RoundedRectangle(cornerRadius: 24))
            VStack(alignment: .leading, spacing: 10) {
                Text("Quick tools").font(.title3.bold()).accessibilityAddTraits(.isHeader)
                notetaker
                scratchpad
                Button { tab = .history } label: {
                    feature("Recent transcripts", "Open History to review your saved text.", emphasized: true)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var themeToggle: some View {
        let dark = scheme == .dark
        return Button {
            appearance = dark ? "Light" : "Dark"
        } label: {
            Image(systemName: dark ? "sun.max.fill" : "moon")
                .font(.body.weight(.semibold))
                .foregroundStyle(accent)
                .frame(width: 44, height: 44)
                .background(cardSurface, in: Circle())
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(dark ? "Switch to Light mode" : "Switch to Dark mode")
        .accessibilityIdentifier("skilltype.theme.toggle")
    }

    private var toolList: some View {
        page {
            VStack(alignment: .leading, spacing: 6) {
                Text("WORKSPACE").font(.caption.weight(.semibold)).tracking(1.2).foregroundStyle(accent)
                Text("Tools").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                Text("Keep the extra features one tap away.").foregroundStyle(.secondary)
            }
            VStack(spacing: 10) {
                notetaker
                scratchpad
                NavigationLink { WritingLibrary(tools: tools, kind: .dictionary) } label: {
                    feature("Dictionary", "Save names and technical terms.")
                }
                NavigationLink { WritingLibrary(tools: tools, kind: .snippets) } label: {
                    feature("Snippets", "Reuse text you type often.")
                }
                NavigationLink { PhoneStyleScreen() } label: {
                    feature("Style", "Choose appearance and transcript formatting.")
                }
                NavigationLink { TransformScreen(source: "") } label: {
                    feature("Transforms", "Preview changes before applying them.")
                }
                NavigationLink { InsightsScreen(history: history) } label: {
                    feature("Insights", "See saved transcripts and word counts.")
                }
                NavigationLink { KeyboardGuide() } label: {
                    feature("Keyboard", "Set up the SkillType typing keyboard.")
                }
            }
            .buttonStyle(.plain)
        }
    }

    private var notetaker: some View {
        NavigationLink { NotetakerHome(history: history, tools: tools) } label: {
            feature("Notetaker", "Capture a short clip or write a meeting note.")
        }.buttonStyle(.plain)
    }
    private var scratchpad: some View {
        NavigationLink { ScratchpadScreen(tools: tools) } label: {
            feature("Scratchpad", "A place for thoughts you want to keep.")
        }.buttonStyle(.plain)
    }

    private func page<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 21, content: content)
                .frame(maxWidth: 500)
                .padding(.horizontal, 24)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity)
        }
        .background(surface.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .toolbarBackground(surface, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
    }

    private func feature(_ title: String, _ detail: String, emphasized: Bool = false) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(detail).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer(minLength: 2)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold)).foregroundStyle(accent).accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(minHeight: 70)
        .background(emphasized ? (scheme == .dark ? PhonePalette.teal.opacity(0.30) : PhonePalette.mint) : cardSurface,
                    in: RoundedRectangle(cornerRadius: 18))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct KeyboardGuide: View {
    var body: some View {
        List {
            Section("Set up the keyboard") {
                Text("1. Open Settings → General → Keyboard → Keyboards.")
                Text("2. Tap Add New Keyboard and select SkillType.")
                Text("3. In a text field, use the globe key to switch to SkillType.")
            }
            Section("Typing only") {
                Text("The keyboard doesn’t use the microphone or need Full Access. To dictate, open Dictation in the SkillType app, then copy or share your transcript.")
            }
        }
        .navigationTitle("Keyboard")
        .toolbar(.visible, for: .navigationBar)
    }
}

struct DictationScreen: View {
    @StateObject private var model = Dictation()
    @ObservedObject var history: TranscriptHistory
    @ObservedObject var tools: WritingTools
    var noteMode = false
    @State private var saveNoteSheet = false
    @State private var noteTitle = ""
    @State private var noteSaved = false
    @AppStorage("skilltype.transcriptStyle") private var transcriptStyle = "Original"
    @Environment(\.scenePhase) private var scenePhase
    var body: some View {
            Form {
                Section(noteMode ? "Short meeting clip" : "On-device dictation") {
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
                        if noteMode {
                            Button(noteSaved ? "Save another note" : "Save as meeting note") {
                                noteTitle = ""
                                saveNoteSheet = true
                            }
                        } else {
                            Button("Save edited copy") { history.save(model.text, locale: model.locale) }
                        }
                        if transcriptStyle != "Original" {
                            Button("Apply selected style") { model.text = PhoneTextTransform.clean(model.text, singleLine: transcriptStyle == "Single line") }
                        }
                        NavigationLink("Preview a transform") {
                            TransformScreen(source: model.text) { model.text = $0 }
                        }
                        if !tools.dictionary.isEmpty {
                            Button("Apply dictionary corrections") { model.text = tools.apply(to: model.text) }
                        }
                        ShareLink(item: model.text) { Label("Share", systemImage: "square.and.arrow.up") }
                    }
                }
                if noteMode {
                    if noteSaved { Label("Saved to Notetaker", systemImage: "checkmark.circle").foregroundStyle(.secondary) }
                    Text("Record only with everyone’s consent. Clips stop after about 55 seconds. Nothing is saved as a note until you choose Save as meeting note.").font(.footnote).foregroundStyle(.secondary)
                } else {
                    Section("History") { NavigationLink("Saved transcripts") { HistoryScreen(history: history) }; if let error = history.error { Text(error).foregroundStyle(.red) } }
                    Text("Finished transcripts are saved on this iPhone and may be included in device backups.").font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle(noteMode ? "Record a clip" : "Dictation")
            .toolbar(.visible, for: .navigationBar)
            .sheet(isPresented: $saveNoteSheet) {
                NavigationStack {
                    Form {
                        TextField("Meeting title", text: $noteTitle)
                        if let error = tools.error { Text(error).foregroundStyle(.red) }
                    }
                    .navigationTitle("Save meeting note")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { saveNoteSheet = false }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Save") {
                                if tools.add(noteTitle, model.text, kind: .notes) {
                                    noteSaved = true
                                    saveNoteSheet = false
                                }
                            }.disabled(noteTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                                       model.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                }
            }
            .onChange(of: model.text) { _, _ in noteSaved = false }
            .onAppear {
                model.onFinalTranscript = noteMode ? nil : { text, locale in history.save(text, locale: locale) }
            }
            .onDisappear {
                if model.phase == .preparing || model.phase == .recording || model.phase == .transcribing { model.cancel() }
            }
            .onChange(of: scenePhase) { _, phase in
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
            if issue.domain == "kAFAssistantErrorDomain", issue.code == 1101 {
                #if targetEnvironment(simulator)
                return "The simulator’s on-device speech service disconnected. You can still play this recording. Use a physical iPhone to test transcription."
                #else
                return "The on-device speech service disconnected. Your recording is still available. Try transcribing it again."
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
        }.navigationTitle("History").toolbar(.visible, for: .navigationBar)
    }
}
struct HistoryDetail: View {
    let entry: TranscriptEntry
    var body: some View {
        Form {
            Section("Transcript") { Text(entry.text).textSelection(.enabled) }
            Section { Button("Copy") { UIPasteboard.general.string = entry.text }; ShareLink(item: entry.text) { Label("Share", systemImage: "square.and.arrow.up") } }
            Section("Saved") { Text(entry.date, style: .date); Text(entry.locale).font(.caption) }
        }.navigationTitle("Transcript").toolbar(.visible, for: .navigationBar)
    }
}


struct WritingEntry: Identifiable, Codable {
    var id = UUID()
    let title: String
    let text: String
}

enum WritingKind {
    case dictionary, snippets, notes
    var title: String {
        switch self {
        case .dictionary: return "Dictionary"
        case .snippets: return "Snippets"
        case .notes: return "Notetaker"
        }
    }
    var titlePrompt: String {
        switch self {
        case .dictionary: return "Heard as"
        case .snippets: return "Name"
        case .notes: return "Meeting title"
        }
    }
    var bodyPrompt: String {
        switch self {
        case .dictionary: return "Replace with"
        case .snippets: return "Text to copy"
        case .notes: return "Notes and next steps"
        }
    }
}

@MainActor final class WritingTools: ObservableObject {
    private struct Content: Codable {
        var dictionary: [WritingEntry] = []
        var snippets: [WritingEntry] = []
        var notes: [WritingEntry]? = []
        var scratchpad = ""
    }

    @Published private var content = Content()
    @Published private(set) var error: String?
    private var file: URL?
    private var canSave = false
    var dictionary: [WritingEntry] { content.dictionary }
    var snippets: [WritingEntry] { content.snippets }
    var scratchpad: String { content.scratchpad }

    init() {
        do {
            let dir = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                  appropriateFor: nil, create: true)
                .appendingPathComponent("SkillType", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let url = dir.appendingPathComponent("writing-tools.json")
            if FileManager.default.fileExists(atPath: url.path) {
                content = try JSONDecoder().decode(Content.self, from: Data(contentsOf: url))
            }
            file = url
            canSave = true
        } catch {
            self.error = "Writing tools could not be opened. Existing data was not changed."
        }
    }

    func items(_ kind: WritingKind) -> [WritingEntry] {
        switch kind {
        case .dictionary: return dictionary
        case .snippets: return snippets
        case .notes: return content.notes ?? []
        }
    }

    func add(_ title: String, _ text: String, kind: WritingKind) -> Bool {
        let key = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, !body.isEmpty else { return false }
        var next = content
        let entry = WritingEntry(title: key, text: body)
        if kind == .dictionary {
            next.dictionary.removeAll { $0.title.caseInsensitiveCompare(key) == .orderedSame }
            next.dictionary.insert(entry, at: 0)
        } else if kind == .notes {
            next.notes = [entry] + (next.notes ?? [])
        } else {
            next.snippets.insert(entry, at: 0)
        }
        return save(next)
    }

    func delete(_ entry: WritingEntry, kind: WritingKind) {
        var next = content
        if kind == .dictionary { next.dictionary.removeAll { $0.id == entry.id } }
        else if kind == .notes { next.notes?.removeAll { $0.id == entry.id } }
        else { next.snippets.removeAll { $0.id == entry.id } }
        _ = save(next)
    }

    func saveNote(_ text: String) -> Bool {
        var next = content
        next.scratchpad = text
        return save(next)
    }

    func apply(to text: String) -> String {
        let rules = dictionary.sorted { $0.title.count > $1.title.count }
        guard !rules.isEmpty else { return text }
        let terms = rules.map { NSRegularExpression.escapedPattern(for: $0.title) }.joined(separator: "|")
        guard let matcher = try? NSRegularExpression(
            pattern: "(?<![\\p{L}\\p{M}\\p{N}_])(?:" + terms + ")(?![\\p{L}\\p{M}\\p{N}_])",
            options: .caseInsensitive
        ) else { return text }
        var output = text
        for match in matcher.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let original = Range(match.range, in: text),
                  let range = Range(match.range, in: output),
                  let rule = rules.first(where: { $0.title.caseInsensitiveCompare(String(text[original])) == .orderedSame })
            else { continue }
            output.replaceSubrange(range, with: rule.text)
        }
        return output
    }

    private func save(_ next: Content) -> Bool {
        guard canSave, let file else { return false }
        do {
            try JSONEncoder().encode(next).write(to: file, options: [.atomic, .completeFileProtection])
            content = next
            error = nil
            return true
        } catch {
            self.error = "Changes could not be saved. Please try again."
            return false
        }
    }
}

struct WritingLibrary: View {
    @ObservedObject var tools: WritingTools
    let kind: WritingKind
    @State private var title = ""
    @State private var text = ""
    @State private var search = ""

    var body: some View {
        List {
            Section {
                TextField(kind.titlePrompt, text: $title)
                TextField(kind.bodyPrompt, text: $text, axis: .vertical)
                Button("Save") {
                    if tools.add(title, text, kind: kind) { title = ""; text = "" }
                }
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                          text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if kind == .dictionary {
                Section { Text("In Dictation, choose Apply dictionary corrections to update the editable transcript. Original saved transcripts are unchanged.").font(.footnote) }
            }
            if kind == .notes {
                Section { Text("SkillType doesn’t join or record meetings automatically. Notes may be included in device backups.").font(.footnote) }
            }
            Section("Saved") {
                ForEach(tools.items(kind).filter {
                    search.isEmpty || $0.title.localizedCaseInsensitiveContains(search) ||
                    $0.text.localizedCaseInsensitiveContains(search)
                }) { entry in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(entry.title).font(.headline)
                        Text(entry.text).foregroundStyle(.secondary)
                        if kind != .dictionary {
                            Button("Copy") { UIPasteboard.general.string = entry.text }.buttonStyle(.borderless)
                        }
                    }
                    .swipeActions {
                        Button("Delete", role: .destructive) { tools.delete(entry, kind: kind) }
                    }
                }
                if let error = tools.error { Text(error).foregroundStyle(.red) }
            }
        }
        .searchable(text: $search)
        .navigationTitle(kind.title)
        .toolbar(.visible, for: .navigationBar)
    }
}

struct ScratchpadScreen: View {
    @ObservedObject var tools: WritingTools
    @State private var draft = ""

    var body: some View {
        Form {
            Section("Quick note") {
                TextEditor(text: $draft).frame(minHeight: 220).accessibilityLabel("Quick note")
                Button("Save note") { _ = tools.saveNote(draft) }.disabled(draft == tools.scratchpad)
                Button("Copy") { UIPasteboard.general.string = draft }.disabled(draft.isEmpty)
                if let error = tools.error { Text(error).foregroundStyle(.red) }
            }
        }
        .navigationTitle("Scratchpad")
        .toolbar(.visible, for: .navigationBar)
        .onAppear { draft = tools.scratchpad }
    }
}

struct InsightsScreen: View {
    @ObservedObject var history: TranscriptHistory

    var body: some View {
        List {
            Section("Saved on this iPhone") {
                LabeledContent("Transcripts", value: history.entries.count.formatted())
                LabeledContent("Words", value: history.entries.reduce(0) { total, item in
                    total + item.text.split(whereSeparator: \.isWhitespace).count
                }.formatted())
                LabeledContent("Days with saved transcripts", value: Set(history.entries.map {
                    Calendar.current.startOfDay(for: $0.date)
                }).count.formatted())
            }
            Section {
                Text("Counts are based on saved transcripts, including any edited copies you save.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Insights")
        .toolbar(.visible, for: .navigationBar)
    }
}


enum PhoneTextTransform {
    static func clean(_ text: String, singleLine: Bool) -> String {
        if singleLine { return text.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
        let lines = text.components(separatedBy: .newlines).map { line in
            line.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct TransformScreen: View {
    @State private var input: String
    @State private var singleLine = false
    @Environment(\.dismiss) private var dismiss
    private let onApply: ((String) -> Void)?

    init(source: String, onApply: ((String) -> Void)? = nil) {
        _input = State(initialValue: source)
        self.onApply = onApply
    }

    var body: some View {
        let preview = PhoneTextTransform.clean(input, singleLine: singleLine)
        Form {
            Section("Original") {
                TextEditor(text: $input).frame(minHeight: 112).accessibilityLabel("Original text")
            }
            Section("Transform") {
                Picker("Cleanup", selection: $singleLine) {
                    Text("Tidy spacing").tag(false)
                    Text("Single line").tag(true)
                }
            }
            Section("Preview") {
                Text(preview.isEmpty ? "Enter text to preview the result." : preview).textSelection(.enabled)
                Button("Copy preview") { UIPasteboard.general.string = preview }.disabled(preview.isEmpty)
                if let onApply {
                    Button("Apply to transcript") { onApply(preview); dismiss() }.disabled(preview.isEmpty)
                }
            }
        }
        .navigationTitle("Transforms")
        .toolbar(.visible, for: .navigationBar)
    }
}

struct PhoneStyleScreen: View {
    @AppStorage("skilltype.appearance") private var appearance = "System"
    @AppStorage("skilltype.transcriptStyle") private var style = "Original"

    var body: some View {
        Form {
            Section("Transcript style") {
                Picker("Formatting", selection: $style) {
                    Text("Original").tag("Original")
                    Text("Tidy spacing").tag("Tidy spacing")
                    Text("Single line").tag("Single line")
                }
                Text("Use Apply selected style in Dictation. Saved originals are not changed.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Appearance") {
                Picker("Appearance", selection: $appearance) {
                    Text("System").tag("System")
                    Text("Light").tag("Light")
                    Text("Dark").tag("Dark")
                }
            }
        }
        .navigationTitle("Style")
        .toolbar(.visible, for: .navigationBar)
    }
}


struct NotetakerHome: View {
    @ObservedObject var history: TranscriptHistory
    @ObservedObject var tools: WritingTools
    var meetingsTab = false

    var body: some View {
        List {
            if meetingsTab { PhoneCalendarSection() }
            Section("New meeting note") {
                NavigationLink {
                    DictationScreen(history: history, tools: tools, noteMode: true)
                } label: {
                    Label("Record a short meeting clip", systemImage: "mic")
                }
                NavigationLink {
                    WritingLibrary(tools: tools, kind: .notes)
                } label: {
                    Label("Write or browse notes", systemImage: "note.text")
                }
            }
            Section {
                Text("Record only with everyone’s consent. SkillType records in the foreground only and uses on-device transcription.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle(meetingsTab ? "Meetings" : "Notetaker")
        .toolbar(.visible, for: .navigationBar)
    }
}

private enum PhoneMeetingProvider: String {
    case googleMeet = "Google Meet"
    case teams = "Teams"
    case zoom = "Zoom"
    case webex = "Webex"
    case goTo = "GoTo Meeting"

    private static func matches(_ value: String, pattern: String) -> Bool {
        value.range(of: pattern, options: .regularExpression) != nil
    }

    static func validated(_ raw: URL?) -> (provider: Self, url: URL)? {
        guard let raw, let c = URLComponents(url: raw, resolvingAgainstBaseURL: false),
              c.scheme?.lowercased() == "https", let host = c.host?.lowercased(),
              c.user == nil, c.password == nil, c.port == nil else { return nil }
        let path = c.percentEncodedPath
        let lowerPath = path.lowercased()
        guard !path.contains("\\") && !lowerPath.contains("%5c") else { return nil }
        if host == "meet.google.com", matches(lowerPath, pattern: #"^/[a-z]{3}-[a-z]{4}-[a-z]{3}/?$"#) {
            guard let canonical = URL(string: "https://meet.google.com/" + lowerPath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))) else { return nil }
            return (.googleMeet, canonical)
        }
        if ["teams.microsoft.com", "teams.live.com", "teams.cloud.microsoft"].contains(host),
           matches(lowerPath, pattern: #"^/(l/meetup-join|meet)/[^/]+(?:/[^/]*)?/?$"#) {
            return (.teams, raw)
        }
        if matches(host, pattern: #"^(?:[a-z0-9-]+\.)*(?:zoom\.us|zoom\.com|zoomgov\.com)$"#),
           matches(lowerPath, pattern: #"^/(?:(?:j|wc/join)/[0-9]{9,12}|my/[a-z0-9._-]+)/?$"#) {
            return (.zoom, raw)
        }
        if matches(host, pattern: #"^(?:[a-z0-9-]+\.)*webex\.com$"#),
           matches(lowerPath, pattern: #"^/(?:(?:meet|join)/[a-z0-9._-]+|j\.php)/?$"#) {
            return (.webex, raw)
        }
        if ["meet.goto.com", "global.gotomeeting.com", "app.gotomeeting.com"].contains(host),
           matches(lowerPath, pattern: #"^/(?:join/)?[0-9]{9}/?$"#) {
            return (.goTo, raw)
        }
        return nil
    }

    static func eventLink(url: URL?, location: String?, notes: () -> String?) -> (provider: Self, url: URL)? {
        if let good = validated(url) { return good }
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        func firstMatch(_ text: String?) -> (provider: PhoneMeetingProvider, url: URL)? {
            guard let text, !text.isEmpty, text.count <= 12_000 else { return nil }
            let span = NSRange(text.startIndex..<text.endIndex, in: text)
            return detector.matches(in: text, range: span).lazy.compactMap { validated($0.url) }.first
        }
        return firstMatch(location) ?? firstMatch(notes())
    }
}

private struct PhoneCalendarOption: Identifiable {
    let id: String
    let title: String
    let source: String
}

private struct PhoneMeeting: Identifiable {
    let id: String
    let title: String
    let start: Date
    let join: (provider: PhoneMeetingProvider, url: URL)?
}

@MainActor
private final class PhoneMeetingCalendar: ObservableObject {
    @Published private(set) var access = EKEventStore.authorizationStatus(for: .event)
    @Published private(set) var options: [PhoneCalendarOption] = []
    @Published private(set) var meetings: [PhoneMeeting] = []
    @Published private(set) var requesting = false
    @Published private(set) var error: String?
    private let store = EKEventStore()

    func connect(selected: String) async {
        guard !requesting else { return }
        error = nil
        requesting = true
        defer { requesting = false }
        do {
            _ = try await store.requestFullAccessToEvents()
        } catch {
            self.error = "Calendar access couldn't be enabled. Check iPhone Settings and try again."
        }
        reload(selected: selected)
    }

    func reload(selected: String) {
        access = EKEventStore.authorizationStatus(for: .event)
        guard access == .fullAccess else { options = []; meetings = []; return }
        options = store.calendars(for: .event)
            .map { PhoneCalendarOption(id: $0.calendarIdentifier, title: $0.title, source: $0.source.title) }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        guard !selected.isEmpty, let calendar = store.calendar(withIdentifier: selected),
              options.contains(where: { $0.id == selected }) else { meetings = []; return }
        let now = Date()
        guard let end = Calendar.current.date(byAdding: .day, value: 14, to: now) else { meetings = []; return }
        let predicate = store.predicateForEvents(withStart: now, end: end, calendars: [calendar])
        let events = store.events(matching: predicate)
            .filter { !$0.isAllDay && $0.status != .canceled && $0.endDate > now }
            .sorted { $0.startDate < $1.startDate }
            .prefix(30)
        meetings = events.enumerated().map { index, event in
            PhoneMeeting(id: "\(event.eventIdentifier ?? "event")-\(event.startDate.timeIntervalSinceReferenceDate)-\(index)",
                         title: (event.title ?? "").isEmpty ? "Untitled meeting" : (event.title ?? ""),
                         start: event.startDate, join: PhoneMeetingProvider.eventLink(url: event.url, location: event.location) { event.notes })
        }
    }
}

private struct PhoneCalendarSection: View {
    @StateObject private var calendar = PhoneMeetingCalendar()
    @AppStorage("skilltype.selectedMeetingCalendar") private var selectedCalendar = ""
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @AppStorage("skilltype.rememberedMeetingProviders") private var remembered = ""
    @State private var pendingJoin: (provider: PhoneMeetingProvider, url: URL)?
    @State private var confirmingJoin = false
    @AppStorage("skilltype.meetingReminderLead") private var reminderLead = 0
    @StateObject private var reminders = PhoneMeetingReminders()

    private var trustedProviders: Set<String> {
        Set(remembered.split(separator: "|").map(String.init))
    }

    var body: some View {
        Section("Upcoming meetings") {
            Text("Apple Calendar")
                .font(.subheadline.weight(.semibold))
            switch calendar.access {
            case .fullAccess:
                if calendar.options.isEmpty {
                    Text("No calendars found. Add an account in iPhone Calendar settings.")
                } else {
                    Picker("Calendar", selection: $selectedCalendar) {
                        Text("Choose a calendar").tag("")
                        ForEach(calendar.options) { option in
                            Text("\(option.title) · \(option.source)").tag(option.id)
                        }
                    }
                    if selectedCalendar.isEmpty {
                        Text("Choose the calendar you want SkillType to read.")
                    } else if calendar.meetings.isEmpty {
                        Text("No timed meetings in the next 14 days.")
                    } else {
                        ForEach(calendar.meetings) { meeting in
                            VStack(alignment: .leading, spacing: 5) {
                                Text(meeting.title).font(.headline)
                                Text(meeting.start.formatted(date: .abbreviated, time: .shortened))
                                    .font(.footnote).foregroundStyle(.secondary)
                                if let join = meeting.join {
                                    Button {
                                        if trustedProviders.contains(join.provider.rawValue) {
                                            openURL(join.url)
                                        } else {
                                            pendingJoin = join
                                            confirmingJoin = true
                                        }
                                    } label: {
                                        Label("Join \(join.provider.rawValue)", systemImage: "video")
                                    }
                                    .buttonStyle(.borderless)
                                    .font(.subheadline.weight(.semibold))
                                }
                            }.padding(.vertical, 3)
                        }
                    }
                }
            case .denied, .restricted:
                Text("Calendar access is off. You can change it in iPhone Settings.")
                if calendar.access == .denied {
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                }
            default:
                Button {
                    Task { await calendar.connect(selected: selectedCalendar) }
                } label: {
                    if calendar.requesting { ProgressView("Requesting access…") }
                    else { Label("Connect Calendar", systemImage: "calendar") }
                }.disabled(calendar.requesting)
                Text("iOS asks for full Calendar access. SkillType only reads events from the calendar you choose. It never changes, joins or records meetings automatically.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if !remembered.isEmpty {
                Button("Reset remembered join permissions") { remembered = "" }
                    .font(.footnote)
            }
            if let error = calendar.error { Text(error).font(.footnote).foregroundStyle(.secondary) }
        }
        .confirmationDialog(
            "Open meeting?",
            isPresented: $confirmingJoin,
            titleVisibility: .visible,
            presenting: pendingJoin
        ) { join in
            Button("Open once") { openURL(join.url) }
            Button("Always allow for \(join.provider.rawValue)") {
                remembered = trustedProviders.union([join.provider.rawValue]).sorted().joined(separator: "|")
                openURL(join.url)
            }
            Button("Cancel", role: .cancel) {}
        } message: { join in
            Text("This opens \(join.provider.rawValue). SkillType never joins or records automatically, even if you remember this choice.")
        }
        Section("Meeting reminders") {
            Picker("Remind me", selection: $reminderLead) {
                Text("Off").tag(0)
                Text("10 minutes before").tag(10)
                Text("1 day before").tag(1_440)
            }
            .onChange(of: reminderLead) { _, lead in
                let meetings = calendar.meetings
                reminders.schedule(meetings, lead: lead, requestPermission: true)
            }
            Text("Reminders use the last events SkillType synced. Open Meetings again after a calendar change. A reminder never opens or records a meeting.")
                .font(.footnote).foregroundStyle(.secondary)
            if let message = reminders.message {
                Text(message).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .task { refresh() }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in refresh() }
        .onChange(of: selectedCalendar) { _, _ in refresh() }
        .onChange(of: scenePhase) { _, current in if current == .active { refresh() } }
    }

    private func refresh() {
        calendar.reload(selected: selectedCalendar)
        if calendar.access == .fullAccess && !selectedCalendar.isEmpty &&
            !calendar.options.contains(where: { $0.id == selectedCalendar }) {
            selectedCalendar = ""
        }
        reminders.schedule(calendar.meetings, lead: reminderLead)
    }
}

@MainActor
private final class PhoneMeetingReminders: ObservableObject {
    @Published private(set) var message: String?
    private let center = UNUserNotificationCenter.current()
    private static let prefix = "skilltype.meeting."
    private var sync: Task<Void, Never>?
    private var requesting = false

    func schedule(_ meetings: [PhoneMeeting], lead: Int, requestPermission: Bool = false) {
        // Scene changes during the system prompt must not cancel the permission request.
        if requesting && !requestPermission && lead != 0 { return }
        sync?.cancel()
        requesting = requestPermission && lead > 0
        sync = Task {
            defer { if !Task.isCancelled { requesting = false } }
            let pending = await center.pendingNotificationRequests()
            guard !Task.isCancelled else { return }
            let existing = pending.filter { $0.identifier.hasPrefix(Self.prefix) }
            guard lead > 0 else {
                center.removePendingNotificationRequests(withIdentifiers: existing.map(\.identifier))
                message = nil
                return
            }

            let settings = await center.notificationSettings()
            guard !Task.isCancelled else { return }
            var granted = [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus)
            if settings.authorizationStatus == .notDetermined && requestPermission {
                granted = (try? await center.requestAuthorization(options: [.alert])) ?? false
            }
            guard !Task.isCancelled else { return }
            guard granted else {
                center.removePendingNotificationRequests(withIdentifiers: existing.map(\.identifier))
                message = "Notifications are off. Allow SkillType notifications in iPhone Settings."
                return
            }

            message = nil
            let now = Date()
            let targets = meetings.compactMap { meeting -> (String, Date)? in
                guard meeting.start > now else { return nil }
                let fire = meeting.start.addingTimeInterval(-Double(lead) * 60)
                guard fire > now else { return nil }
                return (Self.prefix + String(lead) + "." + meeting.id, fire)
            }
            let wanted = Set(targets.map(\.0))
            center.removePendingNotificationRequests(withIdentifiers: existing.map(\.identifier).filter { !wanted.contains($0) })
            let alreadyQueued = Set(existing.map(\.identifier))
            for (id, fire) in targets where !alreadyQueued.contains(id) {
                guard !Task.isCancelled else { return }
                let interval = fire.timeIntervalSinceNow
                guard interval > 0 else { continue }
                let content = UNMutableNotificationContent()
                content.title = "Upcoming meeting"
                content.body = "Open SkillType to see your meeting details."
                do {
                    try await center.add(UNNotificationRequest(
                        identifier: id,
                        content: content,
                        trigger: UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
                    ))
                } catch {
                    guard !Task.isCancelled else { return }
                    message = "A reminder couldn't be scheduled. Open Meetings again to retry."
                }
                if Task.isCancelled { return }
            }
        }
    }
}
