import Foundation

enum TranscriptReviewAgent {
    // Match words in order, preserving script, apostrophes, and separators inside numbers.
    private static let tokenPattern = try! NSRegularExpression(
        pattern: #"[\p{L}\p{M}\p{N}]+(?:['’][\p{L}\p{M}\p{N}]+)*|[.,:/+\-%％°−]"#)

    static func signature(_ text: String) -> [String] {
        let s = text.precomposedStringWithCanonicalMapping
            .replacingOccurrences(of: "’", with: "'").lowercased()
        let ns = s as NSString
        let pieces = tokenPattern.matches(in: s, range: NSRange(location: 0, length: ns.length))
        let digits = CharacterSet.decimalDigits
        func numberAt(_ i: Int) -> Bool {
            guard i >= 0, i < ns.length, let char = UnicodeScalar(ns.character(at: i)) else { return false }
            return digits.contains(char)
        }
        return pieces.compactMap {
            let token = ns.substring(with: $0.range)
            guard token.count == 1, ".,:/+-−".contains(token) else { return token }
            let i = $0.range.location
            let numericSeparator = numberAt(i - 1) && numberAt(i + 1)
            let sign = (token == "-" || token == "+" || token == "−") && numberAt(i + 1)
            return numericSeparator || sign ? token : nil
        }
    }

    static func accepts(_ candidate: String, basedOn approved: String) -> Bool {
        guard !candidate.isEmpty, candidate.utf8.count <= 14_000 else { return false }
        let tokens = signature(approved)
        return !tokens.isEmpty && signature(candidate) == tokens
    }

    static func shouldRetry(_ raw: String, language: String, duration: TimeInterval, scriptMismatch: Bool) -> Bool {
        guard duration >= 4, duration <= 30 else { return false }
        return scriptMismatch || (language == "en" && signature(raw).count <= 1)
    }
}

struct TranscriptReviewProposal: Equatable {
    let draftID: UUID
    let baseline: String
    let candidate: String
    let source: String
}
