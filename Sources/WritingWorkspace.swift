import SwiftUI
import UniformTypeIdentifiers

struct WritingBanner: View {
    let title: String
    let detail: String
    let icon: String
    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 9) {
                Text(title).font(.system(size: 26, weight: .medium, design: .serif))
                    .fixedSize(horizontal: false, vertical: true)
                Text(detail).font(.callout).opacity(0.9)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Image(systemName: icon).font(.system(size: 35, weight: .light))
                .accessibilityHidden(true)
        }.foregroundStyle(.white).padding(21)
            .background(LinearGradient(colors: [Color.bannerBase, Color(red: 0.23, green: 0.39, blue: 0.37)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 14))
    }
}

struct WritingCollection: View {
    @ObservedObject var app: Studio
    let dictionary: Bool
    @State private var search = ""
    @State private var left = ""
    @State private var right = ""
    @State private var locale = "*"
    @State private var example = ""
    @State private var editorial = false
    @State private var importing = false
    @State private var status = ""
    @State private var confirmRemove = false
    @State private var removing: (String,String)?
    private var available: Bool { app.billing.allows(dictionary ? .classic : .standard) }
    private var instruction: String { dictionary ? "Save a precise correction for a name or technical term." :
        "Store a shortcut for text you use often. Say “insert” followed by its name as a standalone dictation." }
    private func matches(_ a: String,_ b: String) -> Bool {
        search.isEmpty || a.localizedCaseInsensitiveContains(search) || b.localizedCaseInsensitiveContains(search)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 13) {
                WritingBanner(title: dictionary ? "Spell it your way" : "Type it once. Say it next time.",
                              detail: instruction, icon: dictionary ? "text.book.closed" : "scissors")
                HStack {
                    TextField(dictionary ? "Search dictionary" : "Search snippets", text: $search)
                        .textFieldStyle(.roundedBorder)
                    Button("Import TSV") { importing = true }.buttonStyle(ActionStyle()).disabled(!available)
                    Button("Add new") { left = ""; right = ""; locale = "*"; editorial = true }
                        .buttonStyle(ActionStyle(primary: true)).disabled(!available)
                }
                if !available {
                    HStack {
                        Text(dictionary ? "Saving dictionary rules requires Classic." : "Saving voice snippets requires Standard.")
                        Spacer()
                        Button("View Plans") { app.page = .plans }.buttonStyle(ActionStyle())
                    }.font(.callout).foregroundStyle(Color.muted)
                }
                if !status.isEmpty { Text(status).font(.caption).foregroundStyle(Color.muted) }
                if dictionary {
                    ForEach(app.memoryEntries.filter { matches($0.phrase,$0.value) }) { entry in
                        row(entry.phrase,entry.value,tag:entry.locale == "*" ? "All languages" : entry.locale) {
                            left = entry.phrase; right = entry.value; locale = entry.locale; editorial = true
                        } remove: { removing = (entry.phrase,entry.locale); confirmRemove = true }
                    }
                    SmallLabel(text:"Try your rules")
                    TextField("Try a phrase", text:$example).textFieldStyle(.roundedBorder)
                    if !example.isEmpty {
                        Text(WritingTools.output(example, language:app.language, style:.original, spellings:app.spellings,snippets:[:]))
                            .textSelection(.enabled).padding(10).background(Color.pale,in:RoundedRectangle(cornerRadius:8))
                    }
                } else {
                    ForEach(app.snippets.keys.sorted().filter { matches($0,app.snippets[$0] ?? "") },id:\.self) { key in
                        let text = app.snippets[key] ?? ""
                        row(key,text,tag:nil) { left = key; right = text; editorial = true }
                        remove: { removing = (key,"*"); confirmRemove = true }
                    }
                }
                if dictionary ? app.memoryEntries.isEmpty : app.snippets.isEmpty {
                    Text("No entries yet.").font(.callout).foregroundStyle(Color.muted)
                }
            }.padding(.bottom,12)
        }
        .sheet(isPresented:$editorial) {
            VStack(alignment:.leading,spacing:13) {
                Text(dictionary ? "Dictionary rule" : "Voice snippet").font(.title2.bold())
                TextField(dictionary ? "Recognized phrase" : "Snippet name", text:$left)
                TextField(dictionary ? "Write as" : "Text to insert", text:$right, axis:.vertical).lineLimit(2...7)
                if dictionary {
                    Picker("Apply in",selection:$locale) {
                        Text("All languages").tag("*")
                        ForEach(LanguageChoice.all.filter { $0.id != "auto" }) { Text($0.name).tag($0.id) }
                    }
                }
                HStack {
                    Spacer()
                    Button("Cancel") { editorial = false }
                    Button("Save") { save() }.buttonStyle(ActionStyle(primary:true))
                        .disabled(left.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty ||
                                  right.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                }
            }.padding(24).frame(width:440).textFieldStyle(.roundedBorder)
        }
        .fileImporter(isPresented:$importing,allowedContentTypes:[.tabSeparatedText,.plainText]) { result in
            do {
                let url = try result.get()
                let granted = url.startAccessingSecurityScopedResource()
                defer { if granted { url.stopAccessingSecurityScopedResource() } }
                guard (try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? Int.max) <= 150_000
                else { throw AppIssue("Choose a UTF-8 TSV file under 150 KB.") }
                let pairs = try TermImport.parse(String(contentsOf:url,encoding:.utf8))
                var used = Set(dictionary ? app.memoryEntries.filter { $0.locale == "*" }.map { $0.phrase.lowercased() } : Array(app.snippets.keys))
                let fresh = pairs.filter { used.insert(dictionary ? $0.0.lowercased() : WritingTools.snippetName($0.0)).inserted }
                var count = 0
                for (a,b) in fresh {
                    if dictionary {
                        app.addSpelling(a,b)
                        if app.memoryEntries.contains(where: { $0.locale == "*" && $0.phrase.caseInsensitiveCompare(a) == .orderedSame }) { count += 1 }
                    } else if app.saveSnippet(name:a,body:b) { count += 1 }
                }
                status = "Imported \(count) of \(pairs.count) rows. Existing entries were kept."
            } catch { status = error.localizedDescription }
        }
        .confirmationDialog("Remove this entry?",isPresented:$confirmRemove,titleVisibility:.visible) {
            Button("Remove",role:.destructive) {
                if let (key,language) = removing {
                    if dictionary { app.removeSpelling(key,locale:language) } else { app.removeSnippet(key) }
                }
            }
        }
    }

    private func row(_ a:String,_ b:String,tag:String?,edit:@escaping ()->Void,remove:@escaping ()->Void) -> some View {
        HStack {
            VStack(alignment:.leading,spacing:4) {
                Text(a).fontWeight(.semibold)
                Text(b).font(.callout).lineLimit(2).foregroundStyle(Color.muted)
            }
            Spacer()
            if let tag { Text(tag).font(.caption2).foregroundStyle(Color.muted) }
            Button("Edit",action:edit).buttonStyle(.link).disabled(!available)
            Button(action:remove) { Image(systemName:"minus.circle") }
                .buttonStyle(.borderless).accessibilityLabel("Remove " + a)
        }.padding(11).background(Color.rail,in:RoundedRectangle(cornerRadius:9))
    }
    private func save() {
        if dictionary {
            app.addSpelling(left,right,locale:locale)
            if app.memoryEntries.contains(where: { $0.locale == locale &&
                $0.phrase.caseInsensitiveCompare(left.trimmingCharacters(in:.whitespacesAndNewlines)) == .orderedSame &&
                $0.value == right.trimmingCharacters(in:.whitespacesAndNewlines) }) { editorial = false }
        } else if app.saveSnippet(name:left,body:right) { editorial = false }
    }
}

struct StyleProfiles: View {
    @ObservedObject var app: Studio
    @State private var selection: WritingProfile = .personal
    @State private var wizard = false
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:17) {
                Picker("Writing context",selection:$selection) {
                    ForEach(WritingProfile.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented)
                WritingBanner(title:"Make it sound like you",detail:"Choose Original, Light cleanup, or Polish for common Mac apps.",icon:"textformat")
                Button("Start personalization") { wizard = true }.buttonStyle(ActionStyle(primary:true))
                profilePicker
                Text("The profile is picked when the shortcut starts. Browsers and unrecognized apps use Other. No window text is read for styles.")
                    .font(.callout).foregroundStyle(Color.muted)
                if !app.billing.allows(.classic) { Text("Light cleanup and Polish require Classic.").font(.caption).foregroundStyle(Color.muted) }
            }
        }.sheet(isPresented:$wizard) {
            VStack(alignment:.leading,spacing:18) {
                Text("Personalize SkillType").font(.system(size:30,weight:.medium,design:.serif))
                Text("Choose a writing context and its default style.")
                Picker("Context",selection:$selection) {
                    ForEach(WritingProfile.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                }
                profilePicker
                Button("Done") { wizard = false }.buttonStyle(ActionStyle(primary:true))
            }.padding(24).frame(width:490)
        }
    }
    private var profilePicker: some View {
        Picker(selection.rawValue,selection:Binding(get:{ app.style(for:selection)?.rawValue ?? "" },set:{
            app.setStyle(WritingStyle(rawValue:$0),for:selection)
        })) {
            Text("Use Studio default").tag("")
            ForEach(WritingStyle.allCases) { Text($0.rawValue).tag($0.rawValue) }
        }
    }
}

private struct LocalTransform: Identifiable, Codable {
    var id = UUID()
    var name: String
    var prefix: String
    var suffix: String
}
struct TransformsScreen: View {
    @ObservedObject var app: Studio
    @AppStorage("skilltype.transforms.v1") private var encoded = Data()
    @State private var input = ""
    @State private var preview = ""
    @State private var name = ""
    @State private var prefix = ""
    @State private var suffix = ""
    @State private var adding = false
    @State private var promptTask: Task<Void, Never>?
    @State private var promptError: String?
    @State private var promptRunning = false
    @State private var promptRequest: UUID?
    private var customs: [LocalTransform] { (try? JSONDecoder().decode([LocalTransform].self,from:encoded)) ?? [] }

    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:14) {
                WritingBanner(title:"Transform a draft",detail:"Preview a rewrite or work locally with predictable formatting rules.",icon:"wand.and.stars")
                HStack {
                    Button("Use last transcript") { input = app.draft?.text ?? ""; preview = "" }
                        .buttonStyle(ActionStyle()).disabled(app.draft?.text.isEmpty ?? true)
                    Button("Create new") { name = ""; prefix = ""; suffix = ""; adding = true }
                        .buttonStyle(ActionStyle(primary:true))
                    Button("Open AI Edit") { app.editSource = input; app.page = .aiEdit }
                        .buttonStyle(ActionStyle())
                }
                TextEditor(text:$input).frame(height:95).border(Color.rule).accessibilityLabel("Transform input")
                    .onChange(of:input) { clearPrompt(); preview = "" }
                HStack {
                    Button("Polish") {
                        clearPrompt()
                        preview = WritingTools.output(input,language:app.language == "auto" ? "en" : app.language,
                                                      style:.polish,spellings:app.spellings,snippets:[:])
                    }.buttonStyle(ActionStyle()).disabled(input.isEmpty)
                    Button("Prompt Engineer") { engineerPrompt() }
                        .buttonStyle(ActionStyle()).disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || promptRunning)
                    if promptRunning {
                        ProgressView().controlSize(.small).accessibilityLabel("Drafting prompt")
                        Button("Cancel") { clearPrompt() }.buttonStyle(.link)
                    }
                    Button("Format as bullets") {
                        clearPrompt()
                        preview = input.split(whereSeparator:\.isNewline).map { "• " + $0.trimmingCharacters(in:.whitespaces) }.joined(separator:"\n")
                    }.buttonStyle(ActionStyle()).disabled(input.isEmpty)
                }
                SmallLabel(text:"My transforms")
                ForEach(customs) { transform in
                    HStack {
                        Button(transform.name) { clearPrompt(); preview = transform.prefix + input + transform.suffix }.disabled(input.isEmpty)
                        Spacer()
                        Button("Remove") { store(customs.filter { $0.id != transform.id }); preview = "" }.buttonStyle(.link)
                    }.padding(8).background(Color.rail,in:RoundedRectangle(cornerRadius:8))
                }
                if let promptError { Text(promptError).font(.callout).foregroundStyle(Color.warningInk) }
                if !preview.isEmpty {
                    SmallLabel(text:"Preview")
                    Text(preview).textSelection(.enabled).padding(10).frame(maxWidth:.infinity,alignment:.leading)
                        .background(Color.pale,in:RoundedRectangle(cornerRadius:8))
                    Button("Copy preview") { app.copy(preview) }.buttonStyle(ActionStyle())
                }
                Text("Transforms don’t overwrite your transcript. Prompt Engineer uses Apple Intelligence on this Mac when available and previews a prompt without executing it.")
                    .font(.caption).foregroundStyle(Color.muted)
            }.padding(.bottom,10)
        }.onDisappear { clearPrompt() }.sheet(isPresented:$adding) {
            VStack(alignment:.leading,spacing:13) {
                Text("Create local transform").font(.title2.bold())
                Text("Add text before or after a draft.").font(.callout)
                TextField("Name",text:$name)
                TextField("Prefix",text:$prefix,axis:.vertical).lineLimit(1...4)
                TextField("Suffix",text:$suffix,axis:.vertical).lineLimit(1...4)
                HStack {
                    Button("Cancel") { adding = false }
                    Button("Save") {
                        guard customs.count < 100, prefix.count <= 3000, suffix.count <= 3000 else { return }
                        store(customs + [LocalTransform(name:String(name.prefix(80)),prefix:prefix,suffix:suffix)]); adding = false
                    }.buttonStyle(ActionStyle(primary:true)).disabled(name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty ||
                                                                       (prefix.isEmpty && suffix.isEmpty))
                }
            }.padding(24).frame(width:440).textFieldStyle(.roundedBorder)
        }
    }
    private func engineerPrompt() {
        clearPrompt()
        let source = input
        let request = UUID()
        promptRequest = request
        promptRunning = true
        preview = ""
        promptTask = Task { @MainActor in
            defer {
                if promptRequest == request { promptRunning = false; promptTask = nil; promptRequest = nil }
            }
            do {
                let draft = try await DeviceWriter.generate(
                    "Turn the supplied rough request into a reusable prompt in the same language. Preserve its goal, named tools, technical facts and constraints. State the task, requirements and expected output only when supported. Do not answer or execute the request, add requirements or invent details.",
                    input: source)
                if !Task.isCancelled && promptRequest == request && input == source { preview = draft }
            } catch {
                if !Task.isCancelled && promptRequest == request { promptError = error.localizedDescription }
            }
        }
    }
    private func clearPrompt() {
        promptTask?.cancel(); promptTask = nil; promptRequest = nil
        promptRunning = false; promptError = nil
    }
    private func store(_ value:[LocalTransform]) { if let data = try? JSONEncoder().encode(value) { encoded = data } }
}
