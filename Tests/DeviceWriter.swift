import Foundation

@main
struct WriterCheck {
    static func main() async throws {
        let source = "The meeting is on Friday at 10 am. Bring the project notes."
        for op in EditOperation.allCases {
            let result = try await DeviceWriter.edit(source,operation:op,language:"Spanish")
            guard !result.isEmpty, result != source || op == .rewrite else { throw AppIssue("No usable preview for " + op.rawValue) }
            print(op.rawValue + " · " + result)
        }
    }
}
