import SwiftUI

struct Phrasebook: View {
    @ObservedObject var app: Studio
    @State private var name = ""
    @State private var expansion = ""
    @State private var before = ""
    @State private var after = ""
    @State private var locale = "*"
    @State private var example = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                SmallLabel(text: "Voice snippets")
                Text("Say “insert” followed by a snippet name as its own dictation. UtterDraft inserts the full saved text, including line breaks.")
                    .foregroundStyle(Color.muted)
                TextField("Snippet name, e.g. my signature", text: $name)
                TextField("Text to insert", text: $expansion, axis: .vertical).lineLimit(2...6)
                Button(app.snippets[WritingTools.snippetName(name)] == nil ? "Save snippet" : "Update snippet") {
                    if app.saveSnippet(name: name, body: expansion) { name = ""; expansion = "" }
                }.buttonStyle(ActionStyle()).disabled(WritingTools.snippetName(name).isEmpty || expansion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                ForEach(app.snippets.keys.sorted(), id: \.self) { key in
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Insert " + key).bold()
                            Text(app.snippets[key] ?? "").lineLimit(2).foregroundStyle(Color.muted)
                        }
                        Spacer()
                        Button("Edit") { name = key; expansion = app.snippets[key] ?? "" }.buttonStyle(.link)
                        Button { app.removeSnippet(key) } label: { Image(systemName: "minus.circle") }.accessibilityLabel("Remove snippet " + key)
                    }
                }
                Divider()
                SmallLabel(text: "Personal spellings")
                Text("Teach UtterDraft how to write a name or a technical term.").foregroundStyle(Color.muted)
                Picker("Apply in",selection:$locale) {
                    Text("All languages").tag("*")
                    ForEach(LanguageChoice.all.filter { $0.id != "auto" }) { Text($0.name).tag($0.id) }
                }
                HStack {
                    TextField("Recognized phrase", text: $before)
                    Image(systemName: "arrow.right")
                    TextField("Write as", text: $after)
                    Button("Save") { app.addSpelling(before, after, locale:locale); before = ""; after = "" }
                        .disabled(before.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || after.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                ForEach(app.memoryEntries) { entry in
                    HStack {
                        Text(entry.phrase); Image(systemName:"arrow.right"); Text(entry.value).bold(); Text(entry.locale == "*" ? "All" : entry.locale).foregroundStyle(Color.muted); Spacer()
                        Button { app.removeSpelling(entry.phrase,locale:entry.locale) } label: { Image(systemName: "minus.circle") }.accessibilityLabel("Remove spelling for " + entry.phrase)
                    }
                }
                Divider()
                SmallLabel(text: "Try your rules")
                TextField("Type a phrase as the recognizer would hear it", text: $example)
                if !example.isEmpty {
                    Text(WritingTools.output(example, language: app.language, style: app.writingStyle,
                                             spellings: app.spellings, snippets: app.snippets))
                        .textSelection(.enabled).padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.pale, in: RoundedRectangle(cornerRadius: 8))
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 3)
        }.textFieldStyle(.roundedBorder)
    }
}
