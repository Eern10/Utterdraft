import SwiftUI
import AppKit
import ApplicationServices
import AVFoundation

enum SkillTypeAppearance: String, CaseIterable, Identifiable {
    case light = "Light", dark = "Dark", system = "System"
    static let preferenceKey = "skilltype.appearance.v1"
    var id: Self { self }
    var appKit: NSAppearance? {
        switch self {
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        case .system: return nil
        }
    }
}

extension Color {
    static func adaptive(_ light: (Double, Double, Double), _ dark: (Double, Double, Double)) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let rgb = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: rgb.0, green: rgb.1, blue: rgb.2, alpha: 1)
        })
    }
    static let paper = adaptive((0.974, 0.969, 0.948), (0.086, 0.116, 0.103))
    static let rail = adaptive((0.937, 0.933, 0.906), (0.137, 0.172, 0.156))
    static let ink = adaptive((0.115, 0.157, 0.147), (0.925, 0.953, 0.929))
    static let muted = adaptive((0.32, 0.365, 0.334), (0.66, 0.73, 0.68))
    static let rule = adaptive((0.81, 0.821, 0.775), (0.277, 0.337, 0.301))
    static let ember = Color(red: 0.66, green: 0.255, blue: 0.16)
    static let warningInk = adaptive((0.66, 0.255, 0.16), (1, 0.65, 0.51))
    static let pale = adaptive((0.91, 0.93, 0.865), (0.23, 0.31, 0.25))
    static let bannerBase = Color(red: 0.115, green: 0.157, blue: 0.147)
    static let raised = adaptive((1, 1, 1), (0.17, 0.21, 0.19))
}
func clockText(_ seconds: Double) -> String { String(format: "%02d:%02d", Int(max(0,seconds))/60, Int(max(0,seconds))%60) }

struct Mark: View {
    var body: some View {
        HStack(spacing: 2.6) {
            ForEach(Array([9.0,18,11,25,16].enumerated()), id: \.offset) { item in
                Capsule().fill(Color.paper).frame(width: 3.3, height: item.element)
            }
        }.frame(width: 40, height: 40).background(Color.ink, in: RoundedRectangle(cornerRadius: 11))
    }
}

struct SmallLabel: View {
    let text: String
    var body: some View { Text(text.uppercased()).font(.system(size: 10, weight: .semibold, design: .monospaced)).tracking(1.4).foregroundStyle(Color.muted) }
}

struct ActionStyle: ButtonStyle {
    var primary = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 13, weight: .medium))
            .padding(.horizontal, 15).frame(height: 35)
            .foregroundStyle(primary ? Color.white : Color.ink)
            .background(primary ? Color.ember : Color.paper, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(primary ? .clear : Color.rule, lineWidth: 1))
            .opacity(configuration.isPressed ? 0.72 : 1)
    }
}

struct StudioView: View {
    @ObservedObject var app: Studio
    @AppStorage("skilltype.workspaceTourSeen") private var tourSeen = false
    @State private var showTour = false
    @State private var editing: Draft?
    @State private var removing: Draft?
    @State private var showingTranscriptReview = false
    @State private var query = ""
    @State private var microphoneAccess = AVCaptureDevice.authorizationStatus(for: .audio)
    @State private var insertionAccess = AXIsProcessTrusted()
    var body: some View {
        HStack(spacing: 0) {
            sidebar.frame(width: 176)
            Rectangle().fill(Color.rule).frame(width: 1)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center) {
                    Text(app.page == .studio ? "Dictation studio" : app.page.rawValue)
                        .font(.system(size: 33, weight: .medium, design: .serif))
                    Spacer()
                    if app.page == .studio || app.page == .library {
                        Button { app.pickAudio() } label: { Label("Import audio", systemImage: "square.and.arrow.down") }
                            .buttonStyle(ActionStyle()).disabled(app.busy)
                    }
                }.padding(.bottom, 20)
                switch app.page {
                case .home: SkillTypeHome(app: app) { showTour = true }
                case .notetaker: LocalNotetaker(app: app)
                case .insights: UsageInsights(drafts: app.drafts)
                case .aiEdit: EditWorkspace(app:app)
                case .command: CommandWorkspace(app:app)
                case .studio: recordingPage
                case .library: history
                case .phrases: WritingCollection(app: app, dictionary: true)
                case .snippets: WritingCollection(app: app, dictionary: false)
                case .style: StyleProfiles(app: app)
                case .transforms: TransformsScreen(app: app)
                case .scratchpad: LocalNotetaker(app: app, scratch: true)
                case .settings: WorkspaceSettings(app: app) { preferences }
                case .plans: Plans(billing:app.billing)
                }
            }.padding(.horizontal, 28).padding(.top, 20).padding(.bottom, 22)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .background(Color.paper).foregroundStyle(Color.ink)
        .tint(Color.ember).frame(minWidth: 784, minHeight: 552)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await app.billing.refresh(automatic:true) }
            microphoneAccess = AVCaptureDevice.authorizationStatus(for: .audio)
            insertionAccess = AXIsProcessTrusted()
        }
        .onAppear { if !tourSeen { showTour = true } }
        .sheet(isPresented: $showTour, onDismiss: { tourSeen = true }) {
            WorkspaceTour(shortcut: app.shortcut.rawValue) { page in
                tourSeen = true
                showTour = false
                if let page { app.page = page }
            }
        }
        .sheet(item: $editing) { draft in Editor(app: app, draft: draft) }
        .alert("Delete this draft?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })) {
            Button("Delete", role: .destructive) { if let removing { app.delete(removing) }; removing = nil }
            Button("Cancel", role: .cancel) { removing = nil }
        } message: { Text("Its transcript and any remaining audio will be removed from this Mac.") }
        .alert(item: $app.notice) { value in Alert(title: Text("UtterDraft"), message: Text(value.text), dismissButton: .default(Text("OK"))) }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) { Mark(); Text("UtterDraft").font(.system(size: 23, weight: .semibold, design: .serif)) }
                .padding(.bottom, 36)
            ScrollView { VStack(alignment: .leading, spacing: 0) {
            ForEach(Page.allCases, id: \.self) { page in
                Button { app.page = page } label: {
                    HStack(spacing: 10) {
                        Image(systemName: page == .home ? "square.grid.2x2" : page == .studio ? "waveform" : page == .notetaker ? "note.text" : page == .insights ? "chart.bar.xaxis" : page == .library ? "clock.arrow.circlepath" : page == .phrases ? "text.book.closed" : page == .snippets ? "scissors" : page == .style ? "textformat" : page == .transforms ? "wand.and.stars" : page == .scratchpad ? "square.and.pencil" : "slider.horizontal.3")
                            .font(.system(size: 14, weight: .medium)).frame(width: 18)
                        Text(page.rawValue).font(.system(size: 13, weight: app.page == page ? .semibold : .regular))
                        Spacer()
                    }.padding(.horizontal, 12).frame(height: 37).contentShape(Rectangle())
                    .background(app.page == page ? Color.ink : .clear, in: RoundedRectangle(cornerRadius: 8))
                    .foregroundStyle(app.page == page ? Color.paper : Color.muted)
                }.buttonStyle(.plain).padding(.bottom, 5)
            }
            } }.scrollIndicators(.hidden)
            Spacer(minLength: 8)
            Button { showTour = true } label: {
                Label("Quick start", systemImage: "sparkles").font(.system(size: 12, weight: .medium))
            }.buttonStyle(.plain).padding(.bottom, 14)
            Rectangle().fill(Color.rule).frame(height: 1).padding(.bottom, 14)
            Label("On-device engine", systemImage: "cpu").font(.system(size: 12, weight: .semibold))
            Text(app.offlineSpeechLabel).font(.system(size: 11, design: .monospaced)).foregroundStyle(Color.muted).padding(.leading, 21).padding(.top, 4)
        }.padding(.horizontal, 13).padding(.vertical, 23).frame(maxHeight: .infinity).background(Color.rail)
    }

    private var recordingPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        HStack(spacing: 7) {
                            Circle().fill(app.phase == .recording ? Color.ember : Color.muted).frame(width: 7, height: 7)
                            Text(phaseTitle).font(.system(size: 14, weight: .semibold))
                        }
                        Spacer()
                        Text(clockText(app.elapsed)).monospacedDigit().font(.system(size: 14, design: .monospaced))
                    }.padding([.horizontal,.top], 17)
                    if app.phase == .recording {
                        HStack {
                            Text(app.livePreview.isEmpty ? "Listening for live transcription…" : app.livePreview)
                            Spacer()
                            Button("Cancel", action: app.cancelLiveRecording)
                        }.padding(.horizontal, 17)
                    }
                    if app.canCancelLiveFinal {
                        Button("Cancel transcription", action: app.cancelLiveRecording).padding(.horizontal, 17)
                    }
                    Wave(levels: app.levels, active: app.phase == .recording, processing: app.phase == .recognizing)
                        .frame(height: 76).padding(.horizontal, 16).accessibilityHidden(true)
                    Rectangle().fill(Color.rule).frame(height: 1)
                    HStack(spacing: 10) {
                        Button { app.toggle() } label: {
                            Label(app.phase == .recording ? "Finish recording" : "Record", systemImage: app.phase == .recording ? "stop.fill" : "mic.fill")
                        }.buttonStyle(ActionStyle(primary: true)).disabled(app.phase == .permission || app.phase == .recognizing || app.library == nil)
                        Text(app.shortcutOK ? ((app.holdToTalk ? "Hold " : "") + app.shortcut.rawValue) : "Shortcut unavailable")
                            .font(.system(size: 11, design: .monospaced)).foregroundStyle(Color.muted)
                        Spacer()
                        Picker("Language", selection: $app.language) {
                            ForEach(LanguageChoice.all) { Text($0.name).tag($0.id) }
                        }.labelsHidden().fixedSize().disabled(app.busy).accessibilityLabel("Dictation language")
                    }.padding(12)
                }.background(Color.pale, in: RoundedRectangle(cornerRadius: 13))
                    .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(Color.rule))
                HStack(spacing: 10) {
                    SmallLabel(text: "Writing style")
                    Picker("Writing style", selection: $app.writingStyle) {
                        ForEach(WritingStyle.allCases) { Text($0.rawValue).tag($0) }
                    }.labelsHidden().pickerStyle(.segmented).frame(width: 265).disabled(app.busy)
                        .help("Light removes English filler sounds. Polish also normalizes punctuation spacing without rewriting. Restore the original in the editor.")
                }
                if app.writingStyle != .original && app.language != "en" {
                    Text("Cleanup uses English. Other language settings keep the recognized wording.").font(.caption).foregroundStyle(Color.muted)
                }
                Divider()
                HStack { SmallLabel(text: "Transcript"); Spacer()
                    if let text = app.message { Text(text).font(.caption).foregroundStyle(Color.muted).multilineTextAlignment(.trailing) }
                }
                if let draft = app.draft, !(app.busy && draft.pending) {
                    detail(draft)
                } else {
                    VStack(alignment: .leading, spacing: 9) {
                        Text(app.phase == .recognizing ? (app.useCloud ? "Transcribing…" : "Transcribing on your Mac…") : "Your transcript appears here.")
                            .font(.system(size: 22, design: .serif))
                        Text(app.phase == .recognizing ? "A recovery copy stays in your local library during processing." : "Record a thought or import an audio file to begin.")
                            .font(.system(size: 13)).foregroundStyle(Color.muted)
                        if app.phase == .idle {
                            Button { app.trySample() } label: { Label("Transcribe a sample", systemImage: "waveform") }
                                .buttonStyle(ActionStyle()).help("Transcribe an 11-second recording locally. Microphone access is optional.")
                        }
                    }.padding(.vertical, 8)
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 8)
        }
    }

    private var phaseTitle: String {
        switch app.phase { case .idle: return "Ready to record"; case .recording: return "Recording"; case .permission: return "Waiting for microphone access"; case .recognizing: return "Transcribing" }
    }

    @ViewBuilder private func detail(_ draft: Draft) -> some View {
        if draft.pending {
            VStack(alignment: .leading, spacing: 12) {
                Text("Unfinished draft").font(.system(size: 22, design: .serif))
                Text(draft.problem ?? "Recording was interrupted. Retry to recover available audio.")
                    .foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)
                HStack {
                    if let library = app.library, FileManager.default.fileExists(atPath: library.audio(draft.id).path) {
                        Button("Retry transcription") { app.retry(draft) }.buttonStyle(ActionStyle()).disabled(app.busy)
                    }
                    Button("Delete draft") { removing = draft }.buttonStyle(.link).disabled(app.busy)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 13) {
                Text(draft.text.isEmpty ? "Empty transcript" : draft.text)
                    .font(.system(size: 19, design: .serif)).lineSpacing(4).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack {
                    Text("\(clockText(draft.duration))  ·  \(draft.words) words").font(.system(size: 11, design: .monospaced)).foregroundStyle(Color.muted)
                    Spacer()
                    Button { app.export(draft) } label: { Image(systemName: "square.and.arrow.up") }.buttonStyle(ActionStyle()).help("Export as a text file").accessibilityLabel("Export transcript")
                    Button { editing = draft } label: { Label("Edit", systemImage: "pencil") }.buttonStyle(ActionStyle())
                    Button { app.copy(draft.text) } label: { Label("Copy text", systemImage: "doc.on.doc") }.buttonStyle(ActionStyle()).disabled(draft.text.isEmpty)
                }
                DisclosureGroup("Transcript Review", isExpanded: $showingTranscriptReview) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Uses the local agent and relevant Dictionary terms, never History. Suggestions don’t replace your draft unless you choose them.")
                            .font(.callout).foregroundStyle(Color.muted)
                        Button { app.reviewTranscript(draft) } label: {
                            Label(app.reviewingTranscript ? "Reviewing…" : "Review with AI", systemImage: "sparkles")
                        }.buttonStyle(ActionStyle()).disabled(draft.text.isEmpty || app.busy || app.reviewingTranscript)
                        if let proposal = app.transcriptProposal, proposal.draftID == draft.id, proposal.baseline == draft.text {
                            Text(proposal.source).font(.caption).foregroundStyle(Color.muted)
                            Text(proposal.candidate).textSelection(.enabled)
                            HStack {
                                Button("Use suggestion") { app.useTranscriptProposal(proposal) }.buttonStyle(ActionStyle()).disabled(app.busy)
                                Button("Keep current") { app.dismissTranscriptProposal() }.buttonStyle(.link)
                            }
                        }
                        if let alternate = draft.transcriptRetry {
                            Divider()
                            Text("Alternate transcript · second local pass").font(.caption).foregroundStyle(Color.muted)
                            Text(alternate).textSelection(.enabled)
                            Button("Copy alternate") { app.copy(alternate) }.buttonStyle(ActionStyle())
                        }
                        Toggle("Retry short, unclear Studio takes once", isOn: $app.retryRoughTakes).disabled(app.busy)
                    }.padding(.top, 7)
                }
            }
        }
    }

    private var filtered: [Draft] {
        app.drafts.filter { query.isEmpty || $0.text.localizedCaseInsensitiveContains(query) || $0.source.localizedCaseInsensitiveContains(query) }
    }

    private var history: some View {
        VStack(alignment: .leading, spacing: 13) {
            TextField("Search transcripts or filenames", text: $query).textFieldStyle(.roundedBorder)
            if filtered.isEmpty {
                Text(query.isEmpty ? "Your saved drafts will appear here." : "No matching drafts.").foregroundStyle(Color.muted).padding(.top, 10)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(filtered) { draft in
                            HStack(spacing: 12) {
                                Button {
                                    app.selected = draft.id; app.message = nil; app.page = .studio
                                } label: {
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(draft.pending ? "Unfinished draft" : (draft.text.isEmpty ? "Empty transcript" : draft.text))
                                            .font(.system(size: 17, design: .serif)).lineLimit(2).multilineTextAlignment(.leading)
                                        Text(draft.date.formatted(date: .abbreviated, time: .shortened) + "  ·  " + draft.source)
                                            .font(.caption).foregroundStyle(Color.muted).lineLimit(1)
                                    }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                                }.buttonStyle(.plain)
                                Button { removing = draft } label: { Image(systemName: "trash") }.buttonStyle(.borderless).accessibilityLabel("Delete draft")
                            }.padding(.vertical, 13).disabled(app.busy)
                            Divider()
                        }
                    }
                }
            }
        }
    }

    private var preferences: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SmallLabel(text: "Transcription")
                BackendConnectionStatus(billing:app.billing)
                Toggle("Use hosted speech recognition",isOn:$app.useCloud).disabled(app.billing.config.endpoint == nil || app.busy)
                Text(app.billing.config.endpoint == nil ? "Offline mode is active. Hosted dictation requires a configured service." : "When enabled, microphone audio streams during recording. Personal vocabulary, tone and optionally the destination app name are sent to the merchant’s speech service.").foregroundStyle(Color.muted)
                if app.useCloud {
                    Toggle("Include destination app name",isOn:$app.shareAppContext).disabled(app.busy)
                    Picker("Tone",selection:$app.tone) { ForEach(["Neutral","Professional","Conversational"],id:\.self) { Text($0) } }
                }
                Divider()
                SmallLabel(text: "Mac access")
                HStack {
                    Label("Microphone", systemImage: "mic")
                    Spacer()
                    Text(microphoneAccess == .authorized ? "Allowed" : microphoneAccess == .notDetermined ? "Ask on first recording" : "Access needed")
                        .foregroundStyle(Color.muted)
                    Button("Settings…") {
                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
                    }
                }
                HStack {
                    Label("Insert into other apps", systemImage: "text.cursor")
                    Spacer()
                    Text(insertionAccess ? "Allowed" : "Accessibility access needed").foregroundStyle(Color.muted)
                }
                Divider()
                SmallLabel(text: "Dictation")
                Toggle("Show floating recording bar", isOn: $app.showRecordingBar).toggleStyle(.switch)
                Picker("Global shortcut", selection: $app.shortcut) { ForEach(Shortcut.allCases) { Text($0.rawValue).tag($0) } }.frame(maxWidth: 340).disabled(app.busy)
                Toggle("Higher accuracy model (Whisper Turbo)", isOn: $app.preferQualitySpeech)
                    .disabled(!app.qualitySpeechAvailable || app.busy)
                Text(app.qualitySpeechAvailable ?
                     "Whisper Turbo runs on this Mac. It can take longer; if it can’t finish, UtterDraft retries with Base." :
                     "Whisper Turbo is optional and isn’t installed on this Mac.")
                    .font(.callout).foregroundStyle(Color.muted)
                Toggle("Background noise reduction (offline)", isOn: $app.reduceNoise)
                Text("Reduces steady noise such as fans before local transcription. Clear audio is left alone when possible.")
                    .font(.callout).foregroundStyle(Color.muted)
                Picker("Shortcut behavior", selection: $app.holdToTalk) {
                    Text("Press to toggle").tag(false)
                    Text("Hold to talk").tag(true)
                }.pickerStyle(.segmented).frame(maxWidth: 340).disabled(app.busy)
                Text(app.shortcutOK ? (app.holdToTalk ? "Hold your shortcut while speaking. Release it to finish." : "Press once to record and again to finish, even in another app.") : "This shortcut is in use. Choose the other shortcut or use Record in the studio.").font(.callout).foregroundStyle(Color.muted)
                Divider()
                Toggle("Insert into the original text field", isOn: $app.autoInsert).toggleStyle(.switch)
                Text("For shortcut recordings, UtterDraft checks that the same field and cursor are still selected. If insertion is unavailable, your transcript opens here for review.").font(.callout).foregroundStyle(Color.muted)
                Button("Accessibility settings…") {
                    let prompt = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
                    _ = AXIsProcessTrustedWithOptions(prompt)
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                }.buttonStyle(ActionStyle())
                Divider()
                SmallLabel(text: "Local storage")
                Text("Transcripts stay in History until you delete them. UtterDraft removes the recording after saving its transcript. Unfinished recordings stay on this Mac so you can retry them.").font(.callout).foregroundStyle(Color.muted)
                if let root = app.library?.root {
                    Button("Show library in Finder") { NSWorkspace.shared.open(root) }.buttonStyle(ActionStyle())
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 3)
        }
    }
}

struct Wave: View {
    let levels: [Double]
    let active: Bool
    let processing: Bool
    var body: some View {
        Canvas { context, size in
            let baseline = size.height / 2, width = size.width
            let count = levels.count, stride = width / CGFloat(count)
            for i in 0..<count {
                let x = stride * (CGFloat(i) + 0.5)
                let position = Double(i) / Double(count)
                let envelope = pow(sin(position * .pi), 0.8)
                let form = abs(sin(position * 25) * cos(position * 9) * 0.6) + 0.24 * abs(sin(position * 61))
                let amplitude = active ? levels[i] : (processing ? 0.12 : form * envelope)
                let h = CGFloat(3 + 46 * amplitude)
                let bar = CGRect(x: x - 1.5, y: baseline - h/2, width: 3, height: h)
                context.fill(Path(roundedRect: bar, cornerRadius: 1.5), with: .color(active ? Color.ember : Color.muted.opacity(0.64)))
            }
        }
    }
}

struct Editor: View {
    @ObservedObject var app: Studio
    let draft: Draft
    @State var value: String
    @State private var showOriginal = false
    @Environment(\.dismiss) var dismiss
    init(app: Studio, draft: Draft) {
        self.app = app; self.draft = draft; _value = State(initialValue: draft.text)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text("Edit transcript").font(.system(size: 27, design: .serif))
            TextEditor(text: $value).font(.system(size: 16)).scrollContentBackground(.hidden)
                .padding(9).background(Color.raised, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.rule)).accessibilityLabel("Transcript")
            DisclosureGroup("Original recognition", isExpanded: $showOriginal) {
                ScrollView { Text(draft.original ?? "").textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }.frame(maxHeight: 90)
                Button("Restore original") { value = draft.original ?? "" }.buttonStyle(.link)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save changes") { if app.edit(draft, text: value) { dismiss() } }.keyboardShortcut(.defaultAction)
            }
        }.padding(22).frame(width: 540, height: 370).background(Color.paper)
    }
}

struct RecordingIndicator: View {
    @ObservedObject var app: Studio
    var body: some View {
        HStack(spacing: 10) {
            if app.phase == .idle {
                Button {
                    app.page = .studio
                    app.toggle()
                } label: {
                    Label("Start", systemImage: "mic.fill")
                        .fontWeight(.semibold).padding(.vertical, 5)
                }.buttonStyle(.plain).accessibilityLabel("Start recording from the floating bar")
                Spacer()
                Text(app.shortcut.rawValue).font(.caption).opacity(0.8)
            } else {
                Image(systemName: app.phase == .recording ? "mic.fill" : "waveform").foregroundStyle(Color.pale)
                Text(app.phase == .recording ? "Recording" : "Transcribing").fontWeight(.semibold)
                Spacer()
                Text(clockText(app.elapsed)).monospacedDigit()
            }
        }
        .font(.system(size: 13)).foregroundStyle(Color.white)
        .padding(.horizontal, 17).frame(width: 210, height: 40)
        .background(Color.bannerBase, in: Capsule())
    }
}
