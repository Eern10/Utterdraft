import SwiftUI
import AppKit
import UniformTypeIdentifiers

private let workspaceTeal = Color.adaptive((0.10, 0.37, 0.37), (0.51, 0.78, 0.72))
private let workspaceLilac = Color.adaptive((0.91, 0.88, 0.97), (0.27, 0.23, 0.36))

private enum UseCase: String, CaseIterable, Identifiable {
    case ai = "Chat with AI", note = "Take a note", message = "Write a message", email = "Draft an email"
    case post = "Write a post", document = "Write a document", code = "Draft a coding prompt"
    var id: String { rawValue }
    var page: Page { self == .note ? .notetaker : .studio }
    var icon: String {
        switch self {
        case .ai: return "sparkles"
        case .note: return "note.text"
        case .message: return "bubble.left"
        case .email: return "envelope"
        case .post: return "text.bubble"
        case .document: return "doc.text"
        case .code: return "chevron.left.forwardslash.chevron.right"
        }
    }
    var example: String {
        switch self {
        case .ai: return "Explain this error in plain English and suggest what I should check first."
        case .note: return "Compare the two audio tests and write down what changed."
        case .message: return "Quick update: the logs are ready. I’ll send the summary by five."
        case .email: return "Hi Maya, could we move our review to Thursday afternoon?"
        case .post: return "The best product ideas often come from a small problem you solve every day."
        case .document: return "This guide explains how to reproduce the issue and confirm the fix."
        case .code: return "Add a regression test for switching windows while dictation is active."
        }
    }
}

struct WorkspaceTour: View {
    var shortcut: String
    var finish: (Page?) -> Void
    @State private var selected: UseCase = .ai

    var body: some View {
        HStack(spacing: 24) {
            VStack(alignment: .leading, spacing: 14) {
                Text("What would you like to write?")
                    .font(.system(size: 30, weight: .medium, design: .serif))
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(UseCase.allCases) { choice in
                    Button { selected = choice } label: {
                        Label(choice.rawValue, systemImage: choice.icon)
                            .font(.system(size: 13, weight: .medium))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10).frame(height: 30)
                            .background(selected == choice ? workspaceLilac : .clear,
                                        in: RoundedRectangle(cornerRadius: 7))
                    }.buttonStyle(.plain)
                    .accessibilityAddTraits(selected == choice ? .isSelected : [])
                }
                HStack {
                    Button("Skip") { finish(nil) }.buttonStyle(ActionStyle())
                    Button("Open workspace") { finish(selected.page) }
                        .buttonStyle(ActionStyle(primary: true))
                }
            }.frame(width: 228, alignment: .leading)
            VStack(alignment: .leading, spacing: 16) {
                SmallLabel(text: "Example · \(selected.rawValue)")
                Image(systemName: selected.icon).font(.system(size: 25)).foregroundStyle(workspaceTeal)
                Text(selected.example).font(.system(size: 20, weight: .medium, design: .serif))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Spacer(minLength: 20)
                Label(selected == .note ? "Create a local note or bring in a transcript." :
                      "In Studio, record a draft to review and copy.", systemImage: "waveform")
                    .font(.callout).foregroundStyle(Color.muted)
            }.padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color.raised, in: RoundedRectangle(cornerRadius: 18))
            .padding(5)
            .background(LinearGradient(colors: [workspaceLilac, .pale, .rail],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 22))
        }.padding(24).frame(width: 700, height: 494)
            .background(Color.paper).foregroundStyle(Color.ink)
    }
}

private struct LocalNote: Identifiable, Codable, Equatable {
    var id = UUID()
    var date = Date()
    var title: String
    var body: String
}

struct LocalNotetaker: View {
    @ObservedObject var app: Studio
    var scratch = false
    @State private var notes: [LocalNote] = []
    @State private var selection: UUID?
    @State private var query = ""
    @State private var draftTitle = ""
    @State private var draftBody = ""
    @State private var showingEditor = false
    @State private var editing: UUID?
    @State private var importing = false
    @State private var deleting: LocalNote?
    @State private var problem: String?
    @State private var loaded = false
    @State private var scratchOpen = false
    @State private var scratchWide = false
    @State private var scratchTabs: [LocalNote] = []
    @State private var activeScratch: UUID?
    @FocusState private var scratchFocused: Bool
    @FocusState private var scratchSearchFocused: Bool

    private var notesFile: URL? {
        app.library?.root.deletingLastPathComponent().appendingPathComponent(scratch ? "scratchpad-v1.json" : "meeting-notes-v1.json")
    }
    private var filtered: [LocalNote] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return notes.filter { term.isEmpty || $0.title.localizedCaseInsensitiveContains(term) ||
            $0.body.localizedCaseInsensitiveContains(term) }
    }
    private var selected: LocalNote? { filtered.first { $0.id == selection } }
    private var newestDictation: Draft? {
        app.drafts.first { $0.source == "Microphone" && !$0.pending && !$0.text.isEmpty }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if scratch {
                WritingBanner(title: "Catch a thought before it goes",
                              detail: "Draft a message, save an idea, or jot down a list. These notes stay on this Mac.",
                              icon: "square.and.pencil")
            }
            HStack(spacing: 8) {
                Button { edit(nil) } label: { Label(scratch ? "Start new note" : "New note", systemImage: "plus") }
                    .buttonStyle(ActionStyle(primary: true)).keyboardShortcut("n", modifiers: [.command,.shift])
                Button { importing = true } label: { Label("Import", systemImage: "square.and.arrow.down") }.buttonStyle(ActionStyle())
                Menu("Dictation") {
                    Button("Open Studio") { app.page = .studio }
                    Button("Use latest dictation") { if let newestDictation { edit(nil, prefill: newestDictation.text) } }
                        .disabled(newestDictation == nil)
                }
                Spacer(minLength: 0)
            }
            if let problem { Text(problem).font(.callout).foregroundStyle(Color.warningInk) }
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    TextField("Search local notes", text: $query).textFieldStyle(.roundedBorder)
                        .focused($scratchSearchFocused)
                    VStack(alignment: .leading, spacing: 5) {
                        SmallLabel(text: "Today")
                        let count = notes.filter { Calendar.current.isDateInToday($0.date) }.count
                        Text(count == 0 ? "No notes today" : "\(count) notes saved")
                            .font(.system(size: 17, weight: .semibold))
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(14)
                        .background(Color.rail, in: RoundedRectangle(cornerRadius: 12))
                    SmallLabel(text: scratch ? "Recents" : "Past notes")
                    if filtered.isEmpty {
                        Text(notes.isEmpty ? "Your notes will appear here." : "No notes match your search.")
                            .font(.callout).foregroundStyle(Color.muted)
                    }
                    ScrollView {
                        LazyVStack(spacing: 6) {
                            ForEach(filtered) { note in
                                Button { if scratch { edit(note) } else { selection = note.id } } label: {
                                    HStack(spacing: 9) {
                                        Image(systemName: "doc.text").foregroundStyle(workspaceTeal)
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(note.title).lineLimit(1).fontWeight(.medium)
                                            Text(note.date, style: .date).font(.caption).foregroundStyle(Color.muted)
                                        }
                                        Spacer(minLength: 0)
                                    }.padding(10).frame(maxWidth: .infinity, alignment: .leading)
                                        .background(selection == note.id ? workspaceLilac : Color.rail,
                                                    in: RoundedRectangle(cornerRadius: 8))
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                }.frame(maxWidth: .infinity, alignment: .topLeading)
                Divider()
                VStack(alignment: .leading, spacing: 12) {
                    SmallLabel(text: "Overview")
                    if let note = selected {
                        Text(note.title).font(.system(size: 20, weight: .semibold)).lineLimit(2)
                        Text(note.date, style: .date).font(.caption).foregroundStyle(Color.muted)
                        ScrollView {
                            Text(note.body).textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .topLeading)
                        }
                        HStack {
                            Button("Edit") { edit(note) }.buttonStyle(ActionStyle())
                            if !scratch {
                                Button("Summarize in AI Edit") {
                                    app.editSource = note.body
                                    app.page = .aiEdit
                                }.buttonStyle(.link)
                            }
                            Button("Copy") { NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(note.body, forType: .string)
                            }.buttonStyle(ActionStyle())
                            Button(role: .destructive) { deleting = note } label: {
                                Image(systemName: "trash")
                            }.buttonStyle(.borderless).accessibilityLabel("Delete note")
                        }
                    } else {
                        Text("Select a note to read it here.").font(.callout).foregroundStyle(Color.muted)
                        Spacer()
                    }
                }.frame(minWidth: 180, idealWidth: 230, maxWidth: 300, alignment: .topLeading)
            }
            Label("Notes stay on this Mac. No automatic meeting recording.", systemImage: "lock")
                .font(.caption).foregroundStyle(Color.muted)
        }
        .disabled(scratch && scratchOpen)
        .allowsHitTesting(!scratchOpen || !scratch)
        .accessibilityHidden(scratch && scratchOpen)
        .overlay {
            if scratch && scratchOpen {
                GeometryReader { geometry in
                    scratchEditor
                        .frame(width: min(max(0, geometry.size.width - 16), scratchWide ? 820 : 560),
                               height: min(max(0, geometry.size.height - 16), scratchWide ? 640 : 440))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .onAppear {
            load()
            if scratch && loaded && scratchTabs.isEmpty { edit(nil) }
        }
        .onDisappear { if scratch { _ = saveScratch() } }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.plainText, .utf8PlainText]) { result in
            do {
                let url = try result.get()
                let granted = url.startAccessingSecurityScopedResource()
                defer { if granted { url.stopAccessingSecurityScopedResource() } }
                if (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? Int.max) > 200_000 {
                    throw AppIssue("Choose a UTF-8 text file under 200 KB.")
                }
                edit(nil, prefill: try String(contentsOf: url, encoding: .utf8),
                     title: url.deletingPathExtension().lastPathComponent)
            } catch { problem = "The note couldn’t be imported. Choose a UTF-8 text file under 200 KB." }
        }
        .sheet(isPresented: $showingEditor) {
            VStack(alignment: .leading, spacing: 14) {
                Text(editing == nil ? "New local note" : "Edit local note").font(.title2.bold())
                TextField("Title", text: $draftTitle).textFieldStyle(.roundedBorder)
                TextEditor(text: $draftBody).padding(6)
                    .accessibilityLabel("Note text")
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.rule))
                if let problem { Text(problem).font(.caption).foregroundStyle(Color.warningInk) }
                HStack {
                    Spacer()
                    Button("Cancel") { showingEditor = false }
                    Button("Save note") { commit() }.buttonStyle(ActionStyle(primary: true))
                        .disabled(draftTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                                  draftBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }.padding(20).frame(width: 510, height: 390).background(Color.paper)
        }
        .confirmationDialog("Delete this local note?", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("Delete note", role: .destructive) {
                if let id = deleting?.id { persist(notes.filter { $0.id != id }); if selection == id { selection = nil } }
                deleting = nil
            }
        }
    }

    private func edit(_ note: LocalNote?, prefill: String = "", title: String = "") {
        if scratch {
            if let note { selection = note.id }
            let draft = note ?? LocalNote(title: title, body: prefill)
            if !scratchTabs.contains(where: { $0.id == draft.id }) { scratchTabs.append(draft) }
            activeScratch = draft.id
            scratchSearchFocused = false
            scratchOpen = true
            return
        }
        editing = note?.id; draftTitle = note?.title ?? title; draftBody = note?.body ?? prefill
        showingEditor = true
    }
    private var scratchEditor: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "square.and.pencil").foregroundStyle(workspaceTeal)
                    .accessibilityHidden(true)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(scratchTabs) { tab in
                            HStack(spacing: 4) {
                                Button(tab.title.isEmpty ? "Untitled" : tab.title) { activeScratch = tab.id }
                                    .lineLimit(1).frame(maxWidth: 145).buttonStyle(.plain)
                                    .accessibilityAddTraits(activeScratch == tab.id ? .isSelected : [])
                                Button { closeScratchTab(tab.id) } label: { Image(systemName: "xmark").font(.caption2) }
                                    .buttonStyle(.borderless).accessibilityLabel("Close note tab")
                            }
                            .padding(7)
                            .background(activeScratch == tab.id ? Color.pale : Color.clear, in: RoundedRectangle(cornerRadius: 7))
                        }
                    }
                }
                Button { edit(nil) } label: { Image(systemName: "plus") }
                    .buttonStyle(.borderless).help("New note tab").accessibilityLabel("New note tab")
                Button { scratchWide.toggle() } label: { Image(systemName: scratchWide ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right") }
                    .buttonStyle(.borderless).accessibilityLabel(scratchWide ? "Shrink editor" : "Expand editor")
                Button {
                    if saveScratch() { scratchOpen = false }
                } label: { Image(systemName: "xmark") }
                    .buttonStyle(.borderless).accessibilityLabel("Close Scratchpad editor")
                    .keyboardShortcut(.escape, modifiers: [])
            }.padding(12)
            Divider()
            if let id = activeScratch {
                VStack(alignment: .leading, spacing: 8) {
                    TextField("Untitled", text: scratchBinding(id, \.title))
                        .textFieldStyle(.plain).font(.title3.weight(.semibold))
                        .accessibilityLabel("Scratchpad note title")
                    TextEditor(text: scratchBinding(id, \.body))
                        .scrollContentBackground(.hidden)
                        .background(Color.paper, in: RoundedRectangle(cornerRadius: 10))
                        .focused($scratchFocused)
                        .accessibilityLabel("Scratchpad note text")
                    if let problem { Text(problem).font(.caption).foregroundStyle(Color.warningInk) }
                    HStack {
                        Text("Local notes").font(.caption).foregroundStyle(Color.muted)
                        Spacer()
                        Button("Save note") { _ = saveScratch() }.buttonStyle(ActionStyle())
                            .keyboardShortcut("s", modifiers: [.command])
                        Button {
                            if let text = scratchTabs.first(where: { $0.id == id })?.body, !text.isEmpty {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(text, forType: .string)
                            }
                        } label: { Label("Copy", systemImage: "doc.on.doc") }
                            .buttonStyle(ActionStyle(primary: true))
                    }
                }.padding(14)
            }
        }
        .background(Color.rail, in: RoundedRectangle(cornerRadius: 17))
        .clipShape(RoundedRectangle(cornerRadius: 17))
        .overlay(RoundedRectangle(cornerRadius: 17).stroke(Color.rule))
        .shadow(color: .black.opacity(0.22), radius: 20, y: 12)
        .defaultFocus($scratchFocused, true)
        .task {
            await Task.yield()
            if !Task.isCancelled { scratchFocused = true }
        }
    }

    private func scratchBinding(_ id: UUID, _ field: WritableKeyPath<LocalNote, String>) -> Binding<String> {
        Binding(get: { scratchTabs.first { $0.id == id }?[keyPath: field] ?? "" }, set: { value in
            if field == \.body && value.utf8.count > 200_000 {
                problem = "Notes are limited to 200 KB."
                return
            }
            if let index = scratchTabs.firstIndex(where: { $0.id == id }) {
                scratchTabs[index][keyPath: field] = value
                if problem == "Notes are limited to 200 KB." { problem = nil }
            }
        })
    }

    @discardableResult private func saveScratch() -> Bool {
        var updated = notes
        for draft in scratchTabs {
            let title = String(draft.title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(160))
            let body = draft.body
            if title.isEmpty && body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               !updated.contains(where: { $0.id == draft.id }) { continue }
            guard body.utf8.count <= 200_000 else { problem = "A note is over 200 KB. Shorten it before closing."; return false }
            var saved = draft
            saved.title = title.isEmpty ? "Untitled" : title
            if let index = updated.firstIndex(where: { $0.id == draft.id }) { updated[index] = saved }
            else { updated.insert(saved, at: 0) }
        }
        return updated == notes || persist(updated)
    }

    private func closeScratchTab(_ id: UUID) {
        guard saveScratch() else { return }
        scratchTabs.removeAll { $0.id == id }
        if activeScratch == id { activeScratch = scratchTabs.last?.id }
        if scratchTabs.isEmpty { scratchOpen = false }
    }
    private func load() {
        guard let notesFile else { problem = "Local note storage is unavailable."; return }
        if FileManager.default.fileExists(atPath: notesFile.path) {
            do { notes = try JSONDecoder().decode([LocalNote].self, from: Data(contentsOf: notesFile)) }
            catch { problem = "Existing notes could not be read. They have not been changed."; return }
        }
        loaded = true
        if selection == nil { selection = notes.first?.id }
    }
    @discardableResult private func persist(_ updated: [LocalNote]) -> Bool {
        guard loaded, let notesFile else { problem = "Safe local note storage is unavailable."; return false }
        do {
            try JSONEncoder().encode(updated).write(to: notesFile, options: .atomic)
            notes = updated; problem = nil; return true
        } catch { problem = "Couldn’t save notes on this Mac."; return false }
    }
    private func commit() {
        let title = String(draftTitle.trimmingCharacters(in: .whitespacesAndNewlines).prefix(160))
        guard draftBody.utf8.count <= 200_000, !title.isEmpty,
              !draftBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            problem = "Enter a title and note text under 200 KB."; return
        }
        var updated = notes
        let id: UUID
        if let editing, let i = updated.firstIndex(where: { $0.id == editing }) {
            id = editing; updated[i].title = title; updated[i].body = draftBody
        } else {
            let note = LocalNote(title: title, body: draftBody)
            id = note.id; updated.insert(note, at: 0)
        }
        if persist(updated) { selection = id; query = ""; showingEditor = false }
    }
}

private enum UsageTag: String, CaseIterable {
    case other = "Other tasks", ai = "AI prompts", email = "Emails", work = "Work messages"
    case personal = "Personal messages", docs = "Documents"
}

struct UsageInsights: View {
    let drafts: [Draft]
    @AppStorage("skilltype.insights.categories.v1") private var savedTags: Data = Data()
    @State private var voiceTab = false
    @State private var selectedID: UUID?
    private let calendar = Calendar.current

    private var recordings: [Draft] {
        drafts.filter { $0.source == "Microphone" && !$0.pending && $0.words > 0 }
    }
    private var tags: [String: String] { (try? JSONDecoder().decode([String:String].self, from: savedTags)) ?? [:] }
    private var words: Int { recordings.reduce(0) { $0 + $1.words } }
    private var seconds: Double { recordings.reduce(0) { $0 + max(0, $1.duration) } }
    private var wpm: Int {
        let timed = recordings.filter { $0.duration >= 1 && $0.duration.isFinite }
        let duration = timed.reduce(0) { $0 + $1.duration }
        guard duration > 0 else { return 0 }
        return Int((Double(timed.reduce(0) { $0 + $1.words }) * 60 / duration).rounded())
    }
    private var changes: Int { recordings.filter { $0.wasAutoEdited == true }.count }
    private var knownChanges: Int { recordings.filter { $0.wasAutoEdited != nil }.count }
    private var days: [Date: Int] { Dictionary(grouping: recordings, by: { calendar.startOfDay(for: $0.date) }).mapValues(\.count) }
    private var streak: Int {
        let today = calendar.startOfDay(for: Date())
        var cursor = days[today] == nil ? (calendar.date(byAdding: .day, value: -1, to: today) ?? today) : today
        var count = 0
        while days[cursor] != nil, let previous = calendar.date(byAdding: .day, value: -1, to: cursor), previous < cursor {
            count += 1; cursor = previous
        }
        return count
    }
    private var best: Int {
        var longest = 0, run = 0
        var previous: Date?
        for day in days.keys.sorted() {
            run = previous.flatMap { calendar.date(byAdding: .day, value: 1, to: $0) } == day ? run + 1 : 1
            longest = max(run, longest); previous = day
        }
        return longest
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Picker("Insights view", selection: $voiceTab) {
                Text("Your usage").tag(false)
                Text("Your voice").tag(true)
            }.pickerStyle(.segmented).labelsHidden().frame(width: 225)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        metric(wpm > 0 ? "\(wpm)" : "—", "Words per minute", "speedometer")
                        metric(knownChanges > 0 ? "\(changes)" : "—", "Dictations auto-edited", "wand.and.stars")
                        metric("\(words)", "Words dictated", "text.alignleft")
                    }
                    if voiceTab {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Your voice on this Mac").font(.headline)
                            Text("\(recordings.count) dictations · \(Int(seconds / 60)) min recorded")
                            Text("Speaking speed is calculated from completed microphone dictations. Imports and samples don’t count.")
                                .font(.callout).foregroundStyle(Color.muted)
                        }.panelCard()
                    } else {
                        HStack(alignment: .top, spacing: 12) {
                            categories.panelCard()
                            activity.panelCard()
                        }
                    }
                    Text("Based on saved microphone dictations only. Older entries may not have auto-edit data.")
                        .font(.caption).foregroundStyle(Color.muted)
                }.padding(.bottom, 10)
            }
        }
    }

    private func metric(_ value: String, _ title: String, _ icon: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Image(systemName: icon).foregroundStyle(workspaceTeal)
            Text(value).font(.system(size: 27, weight: .semibold, design: .monospaced))
            Text(title).font(.caption).foregroundStyle(Color.muted)
        }.panelCard()
    }
    private var categories: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Desktop usage").font(.headline)
            ForEach(UsageTag.allCases, id: \.self) { tag in
                let total = recordings.filter { (tags[$0.id.uuidString] ?? UsageTag.other.rawValue) == tag.rawValue }.count
                HStack {
                    Text(tag.rawValue).lineLimit(1)
                    Spacer(minLength: 2)
                    Text("\(total)").monospacedDigit()
                }.font(.caption)
                GeometryReader { proxy in
                    Capsule().fill(workspaceTeal.opacity(0.75)).frame(width: recordings.isEmpty ? 0 :
                        proxy.size.width * Double(total) / Double(recordings.count))
                }.frame(height: 3).background(Color.rule, in: Capsule()).accessibilityHidden(true)
            }
            if !recordings.isEmpty {
                Picker("Choose dictation", selection: $selectedID) {
                    Text("Tag a dictation…").tag(UUID?.none)
                    ForEach(Array(recordings.prefix(30))) { draft in
                        Text(draft.date.formatted(date: .abbreviated, time: .shortened)).tag(Optional(draft.id))
                    }
                }.labelsHidden()
                if let selectedID {
                    Menu("Set category") {
                        ForEach(UsageTag.allCases, id: \.self) { tag in
                            Button(tag.rawValue) {
                                var updated = tags; updated[selectedID.uuidString] = tag.rawValue
                                if let encoded = try? JSONEncoder().encode(updated) { savedTags = encoded }
                            }
                        }
                    }
                }
            }
            Text("Categories are chosen by you. Other apps aren’t monitored.")
                .font(.caption2).foregroundStyle(Color.muted)
        }
    }
    private var activity: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("\(streak)-day streak").font(.headline)
            Text("Longest: \(best) days").font(.caption).foregroundStyle(Color.muted)
            let today = calendar.startOfDay(for: Date())
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                ForEach(Array((0..<56).reversed()), id: \.self) { offset in
                    let day = calendar.date(byAdding: .day, value: -offset, to: today) ?? today
                    let n = days[day, default: 0]
                    RoundedRectangle(cornerRadius: 3)
                        .fill(n == 0 ? Color.rule.opacity(0.5) : workspaceTeal.opacity(min(1, 0.35 + Double(n) * 0.15)))
                        .frame(height: 13)
                        .help("\(day.formatted(date: .abbreviated, time: .omitted)): \(n) dictations")
                        .accessibilityLabel("\(day.formatted(date: .abbreviated, time: .omitted)), \(n) dictations")
                }
            }
            Text("Last 8 weeks").font(.caption).foregroundStyle(Color.muted)
        }
    }
}

private extension View {
    func panelCard() -> some View {
        padding(13).frame(maxWidth: .infinity, alignment: .topLeading)
            .background(Color.rail, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.rule.opacity(0.55)))
    }
}
