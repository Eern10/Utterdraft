import Carbon
import Combine
import AppKit
import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

enum Page: String, CaseIterable { case home = "Home", studio = "Studio", notetaker = "Notetaker", insights = "Insights", aiEdit = "AI Edit", command = "Agent Command", library = "History", phrases = "Dictionary", snippets = "Snippets", style = "Style", transforms = "Transforms", scratchpad = "Scratchpad", settings = "Preferences", plans = "Plans" }
enum Phase { case idle, permission, recording, recognizing }
struct Notice: Identifiable { let id = UUID(); let text: String }

@MainActor
final class Studio: NSObject, ObservableObject, AVAudioRecorderDelegate {
    @Published var page = Page.home
    @Published private(set) var phase = Phase.idle
    @Published private(set) var drafts: [Draft] = []
    @Published var selected: UUID?
    @Published private(set) var elapsed = 0.0
    @Published private(set) var levels = Array(repeating: 0.0, count: 64)
    @Published var message: String?
    @Published var notice: Notice?
    @Published private(set) var transcriptProposal: TranscriptReviewProposal?
    @Published private(set) var reviewingTranscript = false
    @Published var retryRoughTakes: Bool {
        didSet { defaults.set(retryRoughTakes, forKey: "utterdraft.review.retryRoughTakes") }
    }
    @Published private(set) var shortcutOK = true
    @Published var language: String { didSet { defaults.set(language, forKey: "language") } }
    @Published var autoInsert: Bool { didSet { defaults.set(autoInsert, forKey: "autoInsert") } }
    @Published var shortcut: Shortcut {
        didSet { defaults.set(shortcut.rawValue, forKey: "shortcut"); bindShortcut() }
    }
    private var vocabulary: VocabularyStore?
    @Published private(set) var memoryEntries = [MemoryEntry]()
    private var legacySpellings: [String:String]
    var spellings: [String:String] { rules(for:language) }
    private func rules(for locale: String) -> [String:String] {
        guard vocabulary != nil else { return legacySpellings }
        var result = [String:String]()
        for entry in memoryEntries where entry.locale == "*" { result[entry.phrase] = entry.value }
        for entry in memoryEntries where entry.locale == locale {
            if let existing = result.keys.first(where:{ $0.caseInsensitiveCompare(entry.phrase) == .orderedSame }) { result.removeValue(forKey:existing) }
            result[entry.phrase] = entry.value
        }
        return result
    }
    func addSpelling(_ from: String, _ to: String, locale: String = "*") {
        guard require(.classic) else { return }
        do {
            guard let vocabulary else { throw AppIssue("Vocabulary storage is unavailable.") }
            try vocabulary.save(locale:locale,phrase:from.trimmingCharacters(in:.whitespacesAndNewlines),value:to.trimmingCharacters(in:.whitespacesAndNewlines))
            memoryEntries = try vocabulary.entries()
        } catch { notify(error.localizedDescription) }
    }
    func removeSpelling(_ term: String, locale: String = "*") {
        do { try vocabulary?.remove(locale:locale,phrase:term); memoryEntries = try vocabulary?.entries() ?? [] }
        catch { notify(error.localizedDescription) }
    }

    @Published var profileStyles: [String:String] = [:] {
        didSet { defaults.set(profileStyles, forKey: "writingProfiles.v1") }
    }
    private var captureStyle: WritingStyle?
    func style(for profile: WritingProfile) -> WritingStyle? {
        WritingStyle(rawValue: profileStyles[profile.rawValue] ?? "")
    }
    func setStyle(_ style: WritingStyle?, for profile: WritingProfile) {
        profileStyles[profile.rawValue] = style?.rawValue
    }

    @Published var writingStyle: WritingStyle {
        didSet { defaults.set(writingStyle.rawValue, forKey: "writingStyle") }
    }
    @Published var showRecordingBar: Bool {
        didSet {
            defaults.set(showRecordingBar, forKey: "recordingBar.enabled")
            reportActivity?(phase)
        }
    }
    @Published var holdToTalk: Bool { didSet { defaults.set(holdToTalk, forKey: "holdToTalk") } }
    @Published private(set) var snippets: [String: String] {
        didSet { defaults.set(snippets, forKey: "snippets") }
    }
    private var gesture = ShortcutGesture()
    private var permissionToken: UUID?

    func saveSnippet(name: String, body: String) -> Bool {
        guard require(.standard) else { return false }; let key = WritingTools.snippetName(name)
        guard !key.isEmpty, !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        snippets[key] = body
        return true
    }
    func removeSnippet(_ name: String) { snippets.removeValue(forKey: name) }

    func trySample() {
        guard let url = Bundle.main.url(forResource: "Sample", withExtension: "wav") else {
            notify("The sample recording is missing from this copy."); return
        }
        importAudio(url, languageOverride: "en", title: "Sample · JFK address")
    }

    func export(_ draft: Draft) {
        guard require(.standard) else { return }; let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = "UtterDraft transcript.txt"
        if panel.runModal() == .OK, let url = panel.url {
            do { try draft.text.write(to: url, atomically: true, encoding: .utf8); message = "Transcript exported." }
            catch { notify(error.localizedDescription) }
        }
    }

    @Published var preferQualitySpeech: Bool {
        didSet { defaults.set(preferQualitySpeech, forKey: "skilltype.qualitySpeech.v1") }
    }
    private let qualityModel: URL?
    var qualitySpeechAvailable: Bool {
        guard let qualityModel else { return false }
        return FileManager.default.isReadableFile(atPath: qualityModel.path)
    }
    var offlineSpeechLabel: String { preferQualitySpeech && qualitySpeechAvailable ? "Whisper · Turbo" : "Whisper · Base" }

    @Published var reduceNoise: Bool { didSet { defaults.set(reduceNoise, forKey: "skilltype.noiseReduction.v1") } }
    @Published var useCloud: Bool { didSet { defaults.set(useCloud,forKey:"cloudRoute") } }
    @Published var tone: String { didSet { defaults.set(tone,forKey:"cloudTone") } }
    private var destination = ""
    private var focusChanged = false
    let billing: BillingStore
    private var billingChanges: AnyCancellable?
    private func require(_ plan: Plan) -> Bool {
        if billing.allows(plan) { return true }
        page = .plans; showWindow?(); return false
    }
    private let defaults: UserDefaults
    let library: Library?
    let engine: LocalEngine
    @Published var commandInput = ""
    private var recordingCommand = false
    @Published var editSource = ""
    @Published var editProposal = ""
    @Published private(set) var editShortcutOK = true
    @Published var shareAppContext: Bool { didSet { defaults.set(shareAppContext, forKey:"shareAppContext") } }
    private var editTarget: InsertionTarget?
    private var originalSelection = ""
    var hasEditTarget: Bool { editTarget != nil }
    private let editKey = GlobalShortcut(identifier:2)
    private func editShortcut() {
        guard !busy else { return }
        if let editTarget, !editProposal.isEmpty {
            guard editSource == originalSelection, editTarget.replaceSelection(originalSelection, with:editProposal) else {
                page = .aiEdit; showWindow?(); notify("The selection has changed. Your preview is available to copy."); self.editTarget = nil; return
            }
            self.editTarget = nil; editProposal = ""; originalSelection = ""; return
        }
        guard let target = InsertionTarget.capture(), let text = target.selectedText(), !text.isEmpty else {
            page = .aiEdit; showWindow?(); notify("Select text in a supported editable field and allow Accessibility, or paste text into AI Edit."); return
        }
        editTarget = target; originalSelection = text; editSource = text; editProposal = ""; page = .aiEdit; showWindow?()
    }

    func saveCommand(_ plan: CommandPlan) throws {
        guard let library else { throw AppIssue("The local library is unavailable.") }
        let saved = try plan.save(in:library, approved:plan.id)
        display(saved); selected = saved.id
    }

    private let hotkey = GlobalShortcut()
    @Published private(set) var livePreview = ""
    private var localPreview: Task<Void, Never>?
    private var cancelledFinal: UUID?
    private var liveSpeech: LiveSpeech?
    private var recorder: AVAudioRecorder?
    private var timer: Timer?
    private var current: UUID?
    private var target: InsertionTarget?
    private(set) var external = false
    var showWindow: (() -> Void)?
    @Published var appearance: SkillTypeAppearance {
        didSet {
            defaults.set(appearance.rawValue, forKey: SkillTypeAppearance.preferenceKey)
            applyAppearance?(appearance)
        }
    }
    var applyAppearance: ((SkillTypeAppearance) -> Void)?
    var reportActivity: ((Phase) -> Void)?
    var draft: Draft? { drafts.first { $0.id == selected } }
    var busy: Bool { phase != .idle }

    init(root: URL, engine: LocalEngine, defaults: UserDefaults = .standard, billingConfig: BillingConfig = .bundled(), qualityModel: URL? = nil) {
        retryRoughTakes = defaults.bool(forKey: "utterdraft.review.retryRoughTakes")
        shareAppContext = defaults.bool(forKey:"shareAppContext")
        useCloud = defaults.bool(forKey:"cloudRoute"); tone = defaults.string(forKey:"cloudTone") ?? "Neutral"
        billing = BillingStore(config: billingConfig,defaults:defaults)
        self.engine = engine
        self.defaults = defaults
        self.qualityModel = qualityModel
        self.preferQualitySpeech = defaults.bool(forKey: "skilltype.qualitySpeech.v1")
        self.reduceNoise = defaults.object(forKey: "skilltype.noiseReduction.v1") as? Bool ?? true
        self.appearance = SkillTypeAppearance(rawValue: defaults.string(forKey: SkillTypeAppearance.preferenceKey) ?? "") ?? .system
        self.writingStyle = WritingStyle(rawValue: defaults.string(forKey: "writingStyle") ?? "") ?? .original
        self.profileStyles = defaults.dictionary(forKey:"writingProfiles.v1") as? [String:String] ?? [:]
        self.showRecordingBar = defaults.object(forKey: "recordingBar.enabled") as? Bool ?? true
        self.holdToTalk = defaults.bool(forKey: "holdToTalk")
        self.snippets = defaults.dictionary(forKey: "snippets") as? [String: String] ?? [:]
        self.legacySpellings = defaults.dictionary(forKey: "spellings") as? [String: String] ?? [:]
        let savedLanguage = defaults.string(forKey:"language") ?? "en"
        self.language = LanguageChoice.all.contains { $0.id == savedLanguage } ? savedLanguage : "auto"
        self.shortcut = Shortcut(rawValue: defaults.string(forKey: "shortcut") ?? "") ?? .space
        self.autoInsert = defaults.object(forKey: "autoInsert") as? Bool ?? true
        var problem: Error?
        do { self.library = try Library(root) } catch { self.library = nil; problem = error }
        super.init()
        if library != nil {
            do { vocabulary = try VocabularyStore(root:root,legacy:legacySpellings); memoryEntries = try vocabulary!.entries() }
            catch { problem = error }
        }
        billingChanges = billing.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
        do { drafts = try library?.all() ?? []; selected = drafts.first?.id }
        catch { problem = error }
        if let problem { notify(problem.localizedDescription) }
    }

    func bindShortcut() {
        hotkey.action = { [weak self] pressed in
            guard let self else { return }
            let action = pressed ? self.gesture.press(hold: self.holdToTalk, idle: self.phase == .idle, recording: self.phase == .recording) : self.gesture.release()
            switch action {
            case .start:
                let outside = NSWorkspace.shared.frontmostApplication?.processIdentifier != ProcessInfo.processInfo.processIdentifier
                self.toggle(external: outside)
            case .finish:
                if self.phase == .permission {
                    self.permissionToken = nil; self.target = nil; self.external = false; self.setPhase(.idle)
                } else if self.phase == .recording { self.finishRecording() }
            case .none: break
            }
        }
        shortcutOK = hotkey.register(shortcut)
        editKey.action = { [weak self] pressed in if pressed { self?.editShortcut() } }
        editShortcutOK = editKey.register(key:UInt32(kVK_ANSI_E), modifiers:UInt32(controlKey | optionKey))
    }

    func notify(_ text: String) { notice = Notice(text: text) }
    private func setPhase(_ value: Phase) { phase = value; reportActivity?(value) }

    func toggle(external: Bool = false, commandInput: Bool = false) {
        if phase == .recording { finishRecording(); return }
        guard phase == .idle, library != nil else { return }
        if external && InsertionTarget.focusedFieldIsSecure() {
            showWindow?()
            notify("Dictation is paused in password fields. Move to a regular text field and try again.")
            return
        }
        guard require(.basic) else { return }
        captureStyle = external ? style(for: WritingProfile.classify(NSWorkspace.shared.frontmostApplication?.bundleIdentifier)) : nil
        recordingCommand = commandInput
        focusChanged = false
        destination = external && useCloud && shareAppContext ? NSWorkspace.shared.frontmostApplication?.localizedName ?? "" : ""
        self.external = external
        target = external && autoInsert ? InsertionTarget.capture() : nil
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: beginRecording()
        case .notDetermined:
            let token = UUID(); permissionToken = token
            setPhase(.permission)
            AVCaptureDevice.requestAccess(for: .audio) { [weak self] granted in
                Task { @MainActor in
                    guard let self, self.permissionToken == token else { return }
                    self.permissionToken = nil
                    if granted { self.beginRecording() } else { self.permissionDenied() }
                }
            }
        default: permissionDenied()
        }
    }

    func applicationActivated(_ pid: pid_t) {
        if let target, pid != target.pid { focusChanged = true }
    }

    private func permissionDenied() {
        setPhase(.idle); target = nil; external = false
        showWindow?()
        notify("Allow UtterDraft in System Settings → Privacy & Security → Microphone, then start again. You can also import an audio file.")
    }

    private func put(_ draft: Draft) throws {
        guard let library else { throw AppIssue("The local library is unavailable.") }
        try library.save(draft)
        display(draft)
    }

    private func display(_ draft: Draft) {
        if let index = drafts.firstIndex(where: { $0.id == draft.id }) { drafts[index] = draft }
        else { drafts.insert(draft, at: 0) }
    }

    private func beginRecording() {
        guard let library else { return }
        if external && InsertionTarget.focusedFieldIsSecure() {
            setPhase(.idle); target = nil; external = false
            showWindow?()
            notify("Dictation is paused in password fields. Move to a regular text field and try again.")
            return
        }
        var created: Draft?
        do {
            let draft = try library.create(source: recordingCommand ? "Spoken command" : "Microphone", language:language)
            created = draft
            let route = useCloud && !recordingCommand ? try billing.cloudRoute(context:["app":external ? destination : "", "tone":tone,
                "style":billing.allows(.classic) ? (captureStyle ?? writingStyle).rawValue : WritingStyle.original.rawValue],
                vocabulary:billing.allows(.classic) ? spellings : [:]) : nil
            let settings: [String: Any] = [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16000,
                AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false]
            let input = try AVAudioRecorder(url: library.audio(draft.id), settings: settings)
            input.isMeteringEnabled = true; input.delegate = self
            guard input.prepareToRecord(), input.record() else { throw AppIssue("The microphone could not start. Check your Mac’s sound input and try again.") }
            recorder = input; current = draft.id; display(draft)
            livePreview = ""
            if let route {
                let live = LiveSpeech()
                liveSpeech = live
                live.start(route: route, file: library.audio(draft.id), language: draft.language) { [weak self] text in
                    guard self?.current == draft.id, self?.phase == .recording else { return }
                    self?.livePreview = text
                }
            }
            // Studio comparison uses only the finalized, untrimmed local take.
            if route == nil && (external || recordingCommand) {
                let file = library.audio(draft.id)
                localPreview = Task { [weak self, engine] in
                    await LocalPreview.follow(file, engine: engine, language: draft.language) { [weak self] text in
                        guard self?.current == draft.id, self?.phase == .recording else { return }
                        self?.livePreview = text
                    }
                }
            }
            elapsed = 0; levels = Array(repeating: 0, count: 64)
            page = recordingCommand ? .command : .studio; message = nil
            setPhase(.recording)
            timer = Timer.scheduledTimer(withTimeInterval: 0.09, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.meter() }
            }
        } catch {
            if let created { try? library.remove(created.id) }
            setPhase(.idle); target = nil; external = false
            showWindow?(); notify(error.localizedDescription)
        }
    }

    private func meter() {
        guard let recorder, phase == .recording else { return }
        recorder.updateMeters()
        elapsed = recorder.currentTime
        let amplitude = Double(max(0, min(1, (recorder.averagePower(forChannel: 0) + 60) / 60)))
        levels.removeFirst(); levels.append(amplitude)
    }

    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        Task { @MainActor in
            guard self.recorder === recorder, self.phase == .recording else { return }
            if flag { self.finishRecording() }
            else { self.preserveInterruptedRecording() }
        }
    }

    nonisolated func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: Error?) {
        Task { @MainActor in
            guard self.recorder === recorder else { return }
            self.preserveInterruptedRecording()
        }
    }

    private func closeRecording() -> Draft? {
        guard let id = current, var draft = drafts.first(where: { $0.id == id }), phase == .recording else { return nil }
        localPreview?.cancel(); localPreview = nil
        timer?.invalidate(); timer = nil
        draft.duration = max(elapsed, recorder?.currentTime ?? 0)
        recorder?.delegate = nil; recorder?.stop(); recorder = nil
        return draft
    }

    var canCancelLiveFinal: Bool { phase == .recognizing && liveSpeech != nil }
    func cancelLiveRecording() {
        if canCancelLiveFinal { cancelledFinal = current; liveSpeech?.cancel(); return }
        guard var draft = closeRecording() else { return }
        liveSpeech?.cancel(); liveSpeech = nil; livePreview = ""
        draft.problem = "Live dictation cancelled. Your audio is available to retry."
        do { try put(draft) } catch { display(draft); notify(error.localizedDescription) }
        current = nil; target = nil; external = false; selected = draft.id; elapsed = 0
        setPhase(.idle)
    }

    private func preserveInterruptedRecording() {
        guard var draft = closeRecording() else { return }
        liveSpeech?.cancel(); liveSpeech = nil; livePreview = ""
        draft.problem = "The microphone stopped unexpectedly. Retry to transcribe any audio that was saved."
        do { try put(draft) }
        catch { display(draft); notify(error.localizedDescription) }
        current = nil; target = nil; external = false; elapsed = 0
        selected = draft.id; page = .studio
        setPhase(.idle)
        showWindow?()
    }

    func finishRecording() {
        guard let draft = closeRecording() else { return }
        recognize(draft, commandCapture:recordingCommand)
    }

    func pickAudio() {
        guard !busy else { return }
        let panel = NSOpenPanel()
        panel.title = "Transcribe an audio file"; panel.prompt = "Transcribe"
        panel.allowedContentTypes = [.wav, .aiff, .mp3, .mpeg4Audio, .audio]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let source = panel.url { importAudio(source) }
    }

    func importAudio(_ source: URL, languageOverride: String? = nil, title: String? = nil) {
        guard !busy, let library, (source == Bundle.main.url(forResource:"Sample",withExtension:"wav") || require(.basic)) else { return }
        do {
            let draft = try library.create(source: title ?? source.lastPathComponent, language: languageOverride ?? language)
            external = false; target = nil; page = .studio
            display(draft); recognize(draft, importing: source)
        } catch { notify(error.localizedDescription) }
    }

    func retry(_ draft: Draft) {
        guard !busy, draft.pending, require(.basic) else { return }
        var updated = draft
        updated.language = language
        target = nil; external = false; page = .studio
        recognize(updated)
    }

    private func recognize(_ draft: Draft, importing source: URL? = nil, commandCapture: Bool = false) {
        guard let library else { return }
        let url = library.audio(draft.id), engine = self.engine
        let style: WritingStyle = billing.allows(.classic) ? (external ? captureStyle ?? writingStyle : writingStyle) : .original, rules = billing.allows(.classic) ? rules(for:draft.language) : [:], expansions = billing.allows(.standard) ? snippets : [:]
        current = draft.id; selected = draft.id; message = nil
        setPhase(.recognizing)
        let live = liveSpeech
        let reduceNoise = self.reduceNoise
        // Studio diagnostic bypass: keep the speech gate for external insertion
        // and spoken commands. Imported and cloud paths are unchanged.
        let requireSpeech = source == nil && (draft.source == "Spoken command" || (external && draft.source == "Microphone"))
        let qualityEngine = preferQualitySpeech && qualitySpeechAvailable ? qualityModel.map { LocalEngine(executable: engine.executable, model: $0) } : nil
        let canRetryTake = retryRoughTakes && !external && !commandCapture && source == nil
            && live == nil && !useCloud && draft.source == "Microphone"
        livePreview = ""
        Task {
            do {
                let route = !commandCapture && live == nil && useCloud && draft.source != "Sample · JFK address" ? try billing.cloudRoute(context:["app":external ? destination : "", "tone":tone,"style":style.rawValue],vocabulary:rules) : nil
                let (text, formatted, duration, warning) = try await Task.detached(priority: .userInitiated) {
                    if let source { try engine.convert(source, to: url) }
                    if let live {
                        let result = try await live.finish()
                        return (result.raw,result.formatted,try engine.inspect(url),result.warning)
                    }
                    if let route {
                        let duration = try engine.inspect(url)
                        let result = try await route.transcribe(url,language:draft.language)
                        return (result.raw,result.formatted,duration,result.warning)
                    }
                    if let qualityEngine {
                        do {
                            let (raw, duration) = try qualityEngine.transcribe(
                                url, language: draft.language, reduceNoise: reduceNoise, requireSpeech: requireSpeech)
                            return (raw, raw, duration, nil as String?)
                        } catch LocalSpeechIssue.noSpeech {
                            throw LocalSpeechIssue.noSpeech
                        } catch {
                            // Infrastructure/model failures can retry with Base, still with VAD.
                        }
                    }
                    let (raw, duration) = try engine.transcribe(
                        url, language: draft.language, reduceNoise: reduceNoise, requireSpeech: requireSpeech)
                    return (raw,raw,duration,nil as String?)
                }.value
                guard cancelledFinal != draft.id else { throw CancellationError() }
                if let warning { notify(warning) }
                var completed = draft
                completed.original = text
                let command = WritingTools.snippetName(text)
                let snippet = command.hasPrefix("insert ") ? expansions[String(command.dropFirst(7))] : nil
                completed.text = commandCapture || warning != nil ? text : snippet ?? WritingTools.output(style == .polish ? text : formatted, language: draft.language, style: style, spellings: rules, snippets: [:])
                completed.wasAutoEdited = !commandCapture && completed.text != text
                completed.duration = duration; completed.problem = nil
                if canRetryTake, TranscriptReviewAgent.shouldRetry(text, language: draft.language, duration: duration,
                    scriptMismatch: LanguageChoice.needsScriptReview(text, locale: draft.language)) {
                    // One alternate pass before deleting audio under the normal storage policy.
                    let alternateEngine = qualityEngine ?? engine
                    let secondPass = await Task.detached(priority: .utility) {
                        try? alternateEngine.transcribe(url, language: draft.language, reduceNoise: !reduceNoise,
                                                        requireSpeech: true).0
                    }.value
                    if let secondPass, TranscriptReviewAgent.signature(secondPass) != TranscriptReviewAgent.signature(text),
                       !LanguageChoice.needsScriptReview(secondPass, locale: draft.language) {
                        completed.transcriptRetry = secondPass
                    }
                }
                guard cancelledFinal != draft.id else { throw CancellationError() }
                try put(completed)
                do { try FileManager.default.removeItem(at: url) }
                catch { notify("Your transcript is saved. The source audio could not be removed from its local folder.") }
                let review = LanguageChoice.needsScriptReview(text, locale:draft.language)
                if commandCapture && !review { commandInput = text; page = .command }
                if review {
                    page = .studio; message = "The recognizer returned a different script for Hindi. Review the saved transcript before using it."
                    if external { showWindow?() }
                } else if external {
                    var result = InsertionResult.unavailable
                    if autoInsert, let target {
                        result = focusChanged ? .targetChanged : target.insert(completed.text, language: draft.language)
                    }
                    message = result.activity
                    if result != .inserted { page = .studio; showWindow?() }
                } else { message = "Saved on this Mac." }
            } catch {
                live?.cancel()
                var failed = draft; failed.problem = cancelledFinal == draft.id ? "Live dictation cancelled. Your audio is available to retry." : error.localizedDescription
                do { try put(failed) } catch { display(failed); notify("The draft could not be saved. Check available disk space.") }
                if error is LocalSpeechIssue { message = error.localizedDescription }
                if external { showWindow?() }
            }
            liveSpeech = nil; cancelledFinal = nil
            current = nil; target = nil; external = false
            elapsed = 0; setPhase(.idle)
        }
    }

    func reviewTranscript(_ draft: Draft) {
        guard !busy, !reviewingTranscript, !draft.pending, !draft.text.isEmpty else { return }
        let baseline = draft.text
        let input = LocalGraphReview.input(for: draft, rules: rules(for: draft.language))
        let approved = input.transcript
        transcriptProposal = nil
        reviewingTranscript = true
        message = "Reviewing on this Mac…"
        Task {
            defer { reviewingTranscript = false }
            let output = await LocalGraphReview.propose(input)
            let result = output?.status == "ok" ? output?.candidate : nil
            guard selected == draft.id, drafts.first(where: { $0.id == draft.id })?.text == baseline else { return }
            let terms = output?.terms ?? 0
            let context = terms == 1 ? "1 Dictionary match" : "\(terms) Dictionary matches"
            if let result, result != baseline, TranscriptReviewAgent.accepts(result, basedOn: approved) {
                transcriptProposal = .init(draftID: draft.id, baseline: baseline, candidate: result,
                                           source: terms > 0 ? "Local agent · " + context : "Local agent · formatting")
                message = "Suggestion ready. Nothing has been replaced."
            } else if approved != baseline {
                transcriptProposal = .init(draftID: draft.id, baseline: baseline, candidate: approved, source: "Your Dictionary")
                message = "Dictionary suggestion ready. Nothing has been replaced."
            } else {
                if output?.status == "too_long" {
                    message = "This draft is too long for local review. Try a shorter take. Your transcript is unchanged."
                } else if output?.status == "model_missing" {
                    message = "The local review model qwen2.5:1.5b is missing. Your transcript is unchanged."
                } else if output?.status == "offline" {
                    message = "Ollama didn’t respond. Try local review again. Your transcript is unchanged."
                } else if output == nil {
                    message = "Local review couldn’t finish. Check the Mac review runtime. Your transcript is unchanged."
                } else if result == baseline {
                    message = terms > 0 ? "Reviewed locally with \(context). No changes needed." : "Reviewed locally. No changes needed."
                } else if output?.status == "rejected" {
                    message = "The model returned an invalid or unsafe edit. Your transcript is unchanged."
                } else {
                    message = "No safe formatting changes suggested. Your transcript is unchanged."
                }
            }
        }
    }

    func useTranscriptProposal(_ proposal: TranscriptReviewProposal) {
        guard !busy, transcriptProposal == proposal, selected == proposal.draftID,
              let latest = drafts.first(where: { $0.id == proposal.draftID }),
              latest.text == proposal.baseline else { return }
        if edit(latest, text: proposal.candidate) { transcriptProposal = nil }
    }

    func dismissTranscriptProposal() { transcriptProposal = nil }

    func edit(_ draft: Draft, text: String) -> Bool {
        var updated = draft; updated.text = text
        do { try put(updated); message = "Changes saved."; return true }
        catch { notify(error.localizedDescription); return false }
    }

    func copy(_ text: String) {
        let board = NSPasteboard.general
        board.clearContents()
        if board.setString(text, forType: .string) { message = "Copied to clipboard." }
        else { notify("The clipboard could not accept this text. Select and copy it from the editor.") }
    }

    func delete(_ draft: Draft) {
        guard current != draft.id else { return }
        do {
            try library?.remove(draft.id)
            drafts.removeAll { $0.id == draft.id }
            if selected == draft.id { selected = drafts.first?.id }
            message = nil
        } catch { notify(error.localizedDescription) }
    }

    func stopForQuit() {
        localPreview?.cancel()
        liveSpeech?.cancel()
        timer?.invalidate(); recorder?.delegate = nil; recorder?.stop(); recorder = nil
    }
}
