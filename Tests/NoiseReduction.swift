import Foundation
import AVFoundation
struct AppIssue: Error, LocalizedError {
    let errorDescription: String?
    init(_ description: String) { errorDescription = description }
}
@main struct NoiseFixture {
    static func main() throws {
        let count = 64_000
        let noise: [Float] = (0..<count).map { Float(0.025 * sin(2 * Double.pi * 250 * Double($0) / 16_000)) }
        let clean: [Float] = (0..<count).map { i in
            guard i > 18_000 && i < 48_000 else { return 0 }
            return Float(0.19 * sin(2 * Double.pi * 1250 * Double(i) / 16_000))
        }
        let mixed = zip(clean, noise).map(+)
        precondition(DictationNoiseReduction.reduce(clean) == nil)
        precondition(DictationNoiseReduction.reduce(noise) == nil)
        guard let out = DictationNoiseReduction.reduce(mixed) else { fatalError("Expected steady noise reduction") }
        precondition(out.count == mixed.count && out.allSatisfy(\.isFinite))
        func energy(_ values: [Float], _ range: Range<Int>) -> Double {
            range.reduce(0.0) { $0 + Double(values[$1] * values[$1]) }
        }
        let quieter = 10 * log10(energy(mixed, 2_000..<14_000) / energy(out, 2_000..<14_000))
        let voicedLevel = 10 * log10(energy(out, 21_000..<44_000) / energy(mixed, 21_000..<44_000))
        precondition(quieter > 3 && voicedLevel > -1)
        print(String(format: "PASS: steady-noise fixture reduced %.1f dB; foreground level change %.2f dB", quieter, voicedLevel))
        guard CommandLine.arguments.count == 2 else { return }
        let app = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("Contents")
        let engine = LocalEngine(executable: app.appendingPathComponent("Helpers/whisper-cli"), model: app.appendingPathComponent("Resources/ggml-base-q5_1.bin"))
        let bundled = app.appendingPathComponent("Resources/Sample.wav")
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("skilltype-audio-fixture-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("clean.wav"), noisy = root.appendingPathComponent("noisy.wav"), filtered = root.appendingPathComponent("filtered.wav")
        try engine.convert(bundled, to: source)
        let original = try Data(contentsOf: source)
        let cleanText = try engine.transcribe(source, language: "en").0
        let cleanFilteredText = try engine.transcribe(source, language: "en", reduceNoise: true).0
        precondition(cleanText == cleanFilteredText)
        let sourceAfter = try Data(contentsOf: source)
        precondition(sourceAfter == original)
        let file = try AVAudioFile(forReading: source)
        let pad = 16_000
        let n = Int(file.length)
        let input = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(n))!
        try file.read(into: input)
        let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(n+2*pad))!
        buffer.frameLength = AVAudioFrameCount(n+2*pad)
        let pcm = buffer.floatChannelData![0]
        for i in 0..<(n+2*pad) {
            let base = i >= pad && i < pad+n ? input.floatChannelData![0][i-pad] : 0
            let t = Double(i) / 16_000
            pcm[i] = base + Float(0.022 * sin(2 * Double.pi * 250 * t) + 0.008 * sin(2 * Double.pi * 60 * t))
        }
        do {
            let writer = try AVAudioFile(forWriting: noisy, settings: file.fileFormat.settings)
            try writer.write(from: buffer)
        }
        let filteredOK = try DictationNoiseReduction.prepare(noisy, at: filtered)
        precondition(filteredOK)
        let processed = try AVAudioFile(forReading: filtered)
        precondition(processed.length == Int64(n + 2*pad))
        let noisyRaw = try engine.transcribe(noisy, language: "en").0
        let noisyProcessed = try engine.transcribe(noisy, language: "en", reduceNoise: true).0
        precondition(noisyProcessed.lowercased().contains("country"))
        func words(_ s: String) -> [String] { s.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init) }
        let reference = words(cleanText), before = words(noisyRaw), after = words(noisyProcessed)
        print("PASS: clean transcript unchanged and noisy fixture transcribed end-to-end. Exact reference words: raw \(before == reference), filtered \(after == reference).")
    }
}
