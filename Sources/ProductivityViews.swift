import SwiftUI
import UniformTypeIdentifiers

struct EditWorkspace: View {
    @ObservedObject var app: Studio
    @State private var hosted = false
    @State private var operation = EditOperation.rewrite
    @State private var language = "English"
    @State private var work: Task<Void,Never>?
    @State private var token = UUID()
    @State private var status = ""
    private func invalidate() {
        token = UUID(); work?.cancel(); work = nil; app.editProposal = ""; status = ""
    }
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:12) {
                Text("Paste text here, or select text in another app and press Control–Option–E.").foregroundStyle(Color.muted)
                if !app.editShortcutOK { Text("The selection shortcut is unavailable. Paste text below.").foregroundStyle(Color.ember) }
                TextEditor(text:$app.editSource).frame(minHeight:90).border(Color.rule)
                Picker("Action",selection:$operation) { ForEach(EditOperation.allCases,id:\.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                if operation == .translate {
                    Picker("Translate into",selection:$language) { ForEach(LanguageChoice.all.filter { $0.id != "auto" }) { Text($0.name).tag($0.name) } }
                }
                if app.billing.config.endpoint != nil {
                    Toggle("Send this text to the hosted writing service",isOn:$hosted)
                }
                HStack {
                    Button("Generate preview") {
                        let input = app.editSource, request = UUID()
                        token = request; status = "Working on this Mac…"; app.editProposal = ""
                        work = Task {
                            do {
                                let result: String
                                if hosted {
                                    let route = try app.billing.cloudRoute(context:[:],vocabulary:[:])
                                    result = try await route.edit(input,operation:operation.rawValue,language:language)
                                } else { result = try await DeviceWriter.edit(input, operation:operation, language:language) }
                                guard token == request, input == app.editSource, !Task.isCancelled else { return }
                                app.editProposal = result; status = ""
                            } catch { if token == request { status = error.localizedDescription } }
                            if token == request { work = nil }
                        }
                    }.buttonStyle(ActionStyle(primary:true)).disabled(app.editSource.isEmpty || work != nil)
                    if work != nil { Button("Cancel") { invalidate() } }
                }
                if !status.isEmpty { Text(status).foregroundStyle(Color.muted) }
                if !app.editProposal.isEmpty {
                    Text(app.editProposal).textSelection(.enabled).padding().frame(maxWidth:.infinity,alignment:.leading).background(Color.pale)
                    Button("Copy preview") { app.copy(app.editProposal) }
                    if app.hasEditTarget { Text("To replace the original selection, return to that field and press Control–Option–E again.") }
                }
            }
        }.onChange(of:hosted) { invalidate() }.onChange(of:app.editSource) { invalidate() }.onChange(of:operation) { invalidate() }.onChange(of:language) { invalidate() }
        .onDisappear { invalidate() }
    }
}

struct CommandWorkspace: View {
    @ObservedObject var app: Studio
    @StateObject private var calendar = CalendarSource()
    @AppStorage("skilltype.workspaceCalendarID") private var calendarID = ""
    @State private var file: URL?
    @State private var plan: CommandPlan?
    @State private var status = ""
    @State private var source = "UtterDraft history"
    @State private var task: Task<Void,Never>?
    @State private var token = UUID()
    private func reset() { token = UUID(); task?.cancel(); task = nil; plan = nil; status = "" }
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:14) {
                Text("Find passages in one source and save a new draft with references.").foregroundStyle(Color.muted)
                TextField("For example, find notes about Friday",text:$app.commandInput,axis:.vertical).textFieldStyle(.roundedBorder)
                HStack {
                    Button(app.phase == .recording ? "Finish recording" : "Speak instruction") { app.toggle(commandInput:true) }
                        .disabled(task != nil || app.phase == .recognizing || app.phase == .permission)
                    if app.phase == .recording {
                        Text("Recording · " + clockText(app.elapsed))
                        Button("Cancel recording",action:app.cancelLiveRecording)
                    } else if app.phase == .recognizing { Text("Transcribing on this Mac…") }
                }
                Picker("Search source",selection:$source) { Text("UtterDraft history").tag("UtterDraft history"); Text("Text file").tag("Text file"); Text("Calendar").tag("Calendar") }
                if source == "Calendar" {
                    Text("Search event titles for the next seven days in one calendar. macOS requests full calendar access. UtterDraft only reads.").foregroundStyle(Color.muted)
                    Button("Load calendars…") {
                        Task { do { try await calendar.connect() } catch { status = error.localizedDescription } }
                    }
                    Picker("Calendar",selection:$calendarID) {
                        Text("Choose calendar").tag("")
                        ForEach(calendar.calendars,id:\.calendarIdentifier) { Text($0.title).tag($0.calendarIdentifier) }
                    }
                }
                if source == "Text file" {
                    Button(file?.lastPathComponent ?? "Choose text file…") {
                        let panel = NSOpenPanel(); panel.allowedContentTypes = [.plainText, .utf8PlainText]; panel.allowsMultipleSelection = false
                        if panel.runModal() == .OK { reset(); file = panel.url }
                    }
                }
                Button("Search and prepare draft") {
                    reset()
                    let request = token, command = app.commandInput, label = source == "Text file" ? file?.lastPathComponent ?? source : source
                    status = "Preparing search…"
                    task = Task {
                        do {
                            let phrase: String
                            if command.lowercased().hasPrefix("find:") { phrase = String(command.dropFirst(5)) }
                            else { phrase = try await DeviceWriter.generate("Extract a single literal search term or phrase from this search instruction. Output just that phrase without quotes. For 'find notes about Friday', output Friday.", input:command) }
                            try Task.checkCancellation()
                            guard token == request else { return }
                            let lines: [SourceLine]
                            if source == "Text file", let file { lines = try CommandPlan.readTextFile(file) }
                            else if source == "Calendar" { lines = try calendar.lines(calendarID:calendarID) }
                            else if source == "UtterDraft history" { lines = app.drafts.filter { !$0.pending }.map { SourceLine(reference:$0.source + " · " + $0.id.uuidString, text:$0.text) } }
                            else { throw AppIssue("Choose a text file.") }
                            plan = try CommandPlan(instruction:command,source:label,query:phrase,lines:lines)
                            status = "Review the draft before saving."
                        } catch { if token == request { status = error.localizedDescription } }
                        if token == request { task = nil }
                    }
                }.buttonStyle(ActionStyle(primary:true)).disabled(app.busy || app.commandInput.isEmpty || task != nil || (source == "Text file" && file == nil) || (source == "Calendar" && calendarID.isEmpty))
                Text("Use “find: Friday” for a literal search without an AI model.").foregroundStyle(Color.muted)
                if !status.isEmpty { Text(status) }
                if let plan {
                    Text("Search phrase · " + plan.query).font(.headline)
                    Text(plan.body).textSelection(.enabled)
                    Button("Approve and save to History") {
                        do { try app.saveCommand(plan); self.plan = nil; status = "Draft saved to History." }
                        catch { status = error.localizedDescription }
                    }.buttonStyle(ActionStyle(primary:true))
                }
                if task != nil || plan != nil { Button("Cancel",action:reset) }
            }
        }.onChange(of:app.commandInput) { reset() }.onChange(of:source) { reset() }.onChange(of:calendarID) { reset() }.onDisappear { reset() }
    }
}
