import Foundation
import AVFoundation

@main
enum SpeechActivityTests {
    static func main() throws {
        let app = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("Contents")
        let fixture = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
        let model = CommandLine.arguments.count > 3
            ? URL(fileURLWithPath: CommandLine.arguments[3])
            : app.appendingPathComponent("Resources/ggml-base-q5_1.bin")
        let engine = LocalEngine(executable: app.appendingPathComponent("Helpers/whisper-cli"), model: model)
        let fan = fixture.appendingPathComponent("fan.wav")
        let speech = fixture.appendingPathComponent("speech-fan.wav")
        _ = try engine.inspect(fan) // The old loudness gate would accept this.
        for reduceNoise in [false, true] {
            do {
                _ = try engine.transcribe(fan, language: "en", reduceNoise: reduceNoise, requireSpeech: true)
                throw AppIssue("Unexpected text for fan-only audio")
            } catch LocalSpeechIssue.noSpeech {}
            let result = try engine.transcribe(speech, language: "en", reduceNoise: reduceNoise, requireSpeech: true)
            let normalized = result.0.lowercased().filter { $0.isLetter || $0.isNumber }
            guard normalized.contains("networklogs"), normalized.contains("ticket204") else {
                throw AppIssue("Speech with fan noise lost expected words")
            }
        }
        print("PASS: fan-only audio rejected; noisy speech accepted with cleanup on and off.")
    }
}
