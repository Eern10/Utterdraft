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


enum LocalGraphReview {
    struct Input: Encodable {
        let transcript: String
        let source: String
        let approved: [String: String]
    }
    // Reconstruct only a spelling pass that reproduces the displayed draft.
    // Otherwise use the current edit alone, never text the user removed.
    static func input(for draft: Draft, rules: [String: String]) -> Input {
        if draft.wasAutoEdited == true, let original = draft.original, !rules.isEmpty {
            let styles: [WritingStyle] = draft.language == "en" ? WritingStyle.allCases : [.original]
            for style in styles {
                let source = WritingTools.output(original, language: draft.language, style: style,
                                                 spellings: [:], snippets: [:])
                let applied = PersonalSpelling.applyingWithMatches(rules, to: source)
                if applied.text == draft.text {
                    return Input(transcript: draft.text, source: source, approved: applied.matches)
                }
            }
        }
        let applied = PersonalSpelling.applyingWithMatches(rules, to: draft.text)
        return Input(transcript: applied.text, source: draft.text, approved: applied.matches)
    }

    struct Output: Decodable, Sendable {
        let status: String
        let candidate: String
        let terms: Int
    }

    static func propose(_ input: Input) async -> Output? {
        let script = Bundle.main.resourceURL?.appendingPathComponent("ReviewAgent/review.py")
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("UtterDraft/ReviewAgent")
        guard let script, let support else { return nil }
        let interpreter = support.appendingPathComponent(".venv/bin/python3")
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: run(input, interpreter: interpreter, script: script))
            }
        }
    }

    private static func run(_ input: Input, interpreter: URL, script: URL) -> Output? {
        let fm = FileManager.default
        guard fm.isExecutableFile(atPath: interpreter.path),
              fm.isReadableFile(atPath: script.path),
              let payload = try? JSONEncoder().encode(input), payload.count < 160_000 else { return nil as Output? }
        let work = fm.temporaryDirectory.appendingPathComponent("utterdraft-graph-" + UUID().uuidString, isDirectory: true)
        do {
            try fm.createDirectory(at: work, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            defer { try? fm.removeItem(at: work) }
            let inFile = work.appendingPathComponent("request.json")
            let outFile = work.appendingPathComponent("response.json")
            try payload.write(to: inFile)
            guard fm.createFile(atPath: outFile.path, contents: nil, attributes: [.posixPermissions: 0o600])
            else { return nil }
            let reader = try FileHandle(forReadingFrom: inFile)
            let writer = try FileHandle(forWritingTo: outFile)
            defer { try? reader.close(); try? writer.close() }
            let process = Process()
            process.executableURL = interpreter
            process.arguments = ["-I", script.path]
            process.standardInput = reader
            process.standardOutput = writer
            process.standardError = FileHandle.nullDevice
            // No API keys, proxies, or tracing flags are passed from UtterDraft.
            process.environment = ["PATH": "/usr/bin:/bin", "LANG": "en_US.UTF-8", "PYTHONNOUSERSITE": "1"]
            let finished = DispatchSemaphore(value: 0)
            process.terminationHandler = { _ in finished.signal() }
            try process.run()
            if finished.wait(timeout: .now() + 58) == .timedOut {
                if process.isRunning { process.terminate() }
                return nil
            }
            guard process.terminationStatus == 0 else { return nil }
            let data = try Data(contentsOf: outFile)
            guard data.count < 64_000 else { return nil }
            return try JSONDecoder().decode(Output.self, from: data)
        } catch { return nil }
    }
}
