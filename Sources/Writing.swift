import Foundation

enum WritingStyle: String, CaseIterable, Identifiable {
    case original = "Original", clean = "Light cleanup", polish = "Polish"
    var id: Self { self }
}

struct WritingTools {
    static func snippetName(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: ".,!?:;"))
            .lowercased().split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    static func output(_ raw: String, language: String, style: WritingStyle,
                       spellings: [String: String], snippets: [String: String]) -> String {
        // Expansion is an explicit, whole-utterance command. Never reformat a saved snippet.
        let command = snippetName(raw)
        if command.hasPrefix("insert "), let expansion = snippets[String(command.dropFirst(7))] {
            return expansion
        }
        var text = raw
        if style != .original && language == "en" {
            // Keep meaningful words such as “like”, repetitions, names, and numbers intact.
            let filler = #"(?<![\p{L}\p{N}_'’-])(?:[Uu]m+|[Uu]h+)(?![\p{L}\p{N}_'’-])"#
            let startsWithFiller = raw.range(of: "^" + filler, options: .regularExpression) != nil
            var cleaned = raw.replacingOccurrences(of: ",[ \t]*" + filler + ",[ \t]*", with: " ", options: .regularExpression)
                .replacingOccurrences(of: filler + #",?[ \t]*"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: #",?[ \t]+([.!?])"#, with: "$1", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if startsWithFiller, let first = cleaned.first { cleaned = first.uppercased() + cleaned.dropFirst() }
            if cleaned.contains(where: { $0.isLetter || $0.isNumber }) { text = cleaned }
        }
        if style == .polish && language == "en" {
            // Keep line structure and wording; only normalize spacing around punctuation.
            text = text.replacingOccurrences(of: #"(?<=\p{L})[ \t]+([,.!?])(?=\s|$)"#,
                                             with: "$1", options: .regularExpression)
        }
        return PersonalSpelling.apply(spellings, to: text)
    }
}

// Track the physical key separately from recording state. Key repeats and a release
// following a tap-to-toggle must not change a recording twice.
struct ShortcutGesture {
    enum Action { case none, start, finish }
    private(set) var down = false
    private(set) var holdingRecording = false
    mutating func press(hold: Bool, idle: Bool, recording: Bool) -> Action {
        guard !down else { return .none }
        down = true
        if idle { holdingRecording = hold; return .start }
        return recording && !hold ? .finish : .none
    }
    mutating func release() -> Action {
        down = false
        defer { holdingRecording = false }
        return holdingRecording ? .finish : .none
    }
}

enum WritingProfile: String, CaseIterable {
    case personal = "Personal messages", work = "Work messages", email = "Email", other = "Other"
    static func classify(_ bundleID: String?) -> Self {
        switch bundleID?.lowercased() {
        case "com.apple.mobileSMS".lowercased(), "com.hnc.discord": return .personal
        case "com.tinyspeck.slackmacgap", "com.microsoft.teams2", "com.microsoft.teams": return .work
        case "com.apple.mail", "com.microsoft.outlook": return .email
        default: return .other
        }
    }
}

struct TermImport {
    static func parse(_ input: String) throws -> [(String, String)] {
        let lines = input.split(whereSeparator: \.isNewline).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard (1...100).contains(lines.count) else { throw AppIssue("Import 1–100 tab-separated rows.") }
        var seen = Set<String>()
        return try lines.map { line in
            let fields = line.split(separator: "\t", maxSplits: 1, omittingEmptySubsequences: false)
            guard fields.count == 2 else { throw AppIssue("Each row must be a phrase, a tab, and replacement text.") }
            let key = String(fields[0]).trimmingCharacters(in: .whitespaces)
            let value = String(fields[1]).trimmingCharacters(in: .whitespaces)
            guard !key.isEmpty, key.count <= 100, !value.isEmpty, value.count <= 1200, seen.insert(key.lowercased()).inserted
            else { throw AppIssue("Import contains a duplicate, blank, or oversized entry.") }
            return (key,value)
        }
    }
}
