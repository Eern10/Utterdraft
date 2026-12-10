import Foundation

@main
struct LiveClientCheck {
    @MainActor static func main() async throws {
        let args = CommandLine.arguments
        let route = CloudRoute(endpoint: URL(string: args[1])!, credential: String(repeating: "a", count: 64),
                               context: ["style":"Light cleanup"], vocabulary: [:])
        let source = URL(fileURLWithPath: args[2])
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
        defer { try? FileManager.default.removeItem(at: temp) }
        let fixture = try Data(contentsOf: source)
        let split = fixture.count - 8000
        try fixture.prefix(split).write(to: temp)
        var partial = ""
        let live = LiveSpeech()
        live.start(route: route, file: temp, language: "en") { partial = $0 }
        let clock = ContinuousClock(), began = clock.now
        while partial.isEmpty && began.duration(to: clock.now) < .seconds(45) {
            try await Task.sleep(for: .milliseconds(100))
        }
        guard !partial.isEmpty else { live.cancel(); throw AppIssue("No live preview before stop") }
        print("Real Mac client first partial after", began.duration(to: clock.now))
        let file = try FileHandle(forWritingTo: temp)
        try file.seekToEnd(); try file.write(contentsOf: fixture.suffix(8000)); try file.close()
        let stop = clock.now
        let final = try await live.finish()
        guard final.raw.lowercased().contains("friday morning"), final.formatted == final.raw, final.warning != nil
        else { throw AppIssue("Incomplete final or missing refinement failure") }
        print("Complete final after stop", stop.duration(to: clock.now))
        let interrupted = LiveSpeech()
        interrupted.start(route: route, file: temp, language: "en") { _ in }
        interrupted.cancel()
        do { _ = try await interrupted.finish() } catch { print("Cancelled attempt produced no final"); return }
        throw AppIssue("Cancelled stream completed unexpectedly")
    }
}
