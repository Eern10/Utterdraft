import Foundation

struct AppIssue: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

struct Draft: Identifiable, Codable, Equatable {
    let id: UUID
    let date: Date
    let source: String
    var language: String
    var duration: Double = 0
    var original: String?
    var text = ""
    var problem: String?
    var wasAutoEdited: Bool?
    var transcriptRetry: String?
    var words: Int { text.split(whereSeparator: { $0.isWhitespace }).count }
    var pending: Bool { original == nil }
}

struct Library {
    let root: URL
    let fm = FileManager.default

    init(_ root: URL) throws {
        self.root = root
        try fm.createDirectory(at: root, withIntermediateDirectories: true,
                               attributes: [.posixPermissions: 0o700])
    }

    func directory(_ id: UUID) -> URL { root.appendingPathComponent(id.uuidString, isDirectory: true) }
    func audio(_ id: UUID) -> URL { directory(id).appendingPathComponent("audio.wav") }
    func metadata(_ id: UUID) -> URL { directory(id).appendingPathComponent("draft.json") }

    func create(source: String, language: String) throws -> Draft {
        let draft = Draft(id: UUID(), date: Date(), source: source, language: language)
        try fm.createDirectory(at: directory(draft.id), withIntermediateDirectories: false,
                               attributes: [.posixPermissions: 0o700])
        do { try save(draft) }
        catch { try? remove(draft.id); throw error }
        return draft
    }

    func save(_ draft: Draft) throws {
        try JSONEncoder().encode(draft).write(to: metadata(draft.id), options: .atomic)
    }

    func all() throws -> [Draft] {
        let urls = try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
        return urls.compactMap { url -> Draft? in
            guard let id = UUID(uuidString: url.lastPathComponent),
                  fm.fileExists(atPath: metadata(id).path) else { return nil }
            do {
                let draft = try JSONDecoder().decode(Draft.self, from: Data(contentsOf: metadata(id)))
                guard draft.id == id else { throw AppIssue("Draft identity mismatch.") }
                if !draft.pending && fm.fileExists(atPath: audio(id).path) {
                    try? fm.removeItem(at: audio(id))
                }
                return draft
            } catch {
                let date = (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
                return Draft(id: id, date: date, source: "Damaged draft", language: "en",
                             problem: "This draft’s metadata could not be read. Any remaining recording can be retried.")
            }
        }.sorted { $0.date > $1.date }
    }

    func remove(_ id: UUID) throws { try fm.removeItem(at: directory(id)) }
}

struct LanguageChoice: Identifiable {
    let id: String
    let name: String
    static func needsScriptReview(_ text: String, locale: String) -> Bool {
        guard locale == "hi" else { return false }
        let scalars = text.unicodeScalars
        return scalars.contains { (0x0600...0x06ff).contains($0.value) } &&
               !scalars.contains { (0x0900...0x097f).contains($0.value) }
    }
    static let all = [
        ("en","English"),("auto","Auto-detect"),("ar","Arabic"),("zh","Chinese"),
        ("fr","French"),("de","German"),("hi","Hindi"),("it","Italian"),("ja","Japanese"),
        ("ko","Korean"),("pt","Portuguese"),("es","Spanish"),("ta","Tamil"),("uk","Ukrainian")
    ].map { LanguageChoice(id: $0.0, name: $0.1) }
}

enum PersonalSpelling {
    static func apply(_ rules: [String: String], to text: String) -> String {
        applyingWithMatches(rules, to: text).text
    }

    static func applyingWithMatches(_ rules: [String: String], to text: String)
        -> (text: String, matches: [String: String]) {
        var matches = [String: String]()
        guard !rules.isEmpty else { return (text, matches) }
        let keys = rules.keys.sorted { $0.count > $1.count }
        let alternatives = keys.map(NSRegularExpression.escapedPattern(for:)).joined(separator: "|")
        let pattern = #"(?<![\p{L}\p{M}\p{N}_])(?:"# + alternatives + #")(?![\p{L}\p{M}\p{N}_])"#
        guard let expression = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return (text, matches) }
        let input = text as NSString
        let output = NSMutableString(string: text)
        for match in expression.matches(in: text, range: NSRange(location: 0, length: input.length)).reversed() {
            let recognized = input.substring(with: match.range)
            if let key = keys.first(where: { $0.caseInsensitiveCompare(recognized) == .orderedSame }), let value = rules[key] {
                matches[key] = value
                output.replaceCharacters(in: match.range, with: value)
            }
        }
        return (output as String, matches)
    }
}
