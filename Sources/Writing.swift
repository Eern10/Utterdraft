import Foundation

enum WritingStyle: String, CaseIterable, Identifiable {
    case original = "Original", clean = "Light cleanup"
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
        if style == .clean && language == "en" {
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
