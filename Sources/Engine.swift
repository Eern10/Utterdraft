import Foundation
import AVFoundation

enum LocalSpeechIssue: LocalizedError {
    case noSpeech

    var errorDescription: String? {
        "No speech detected. Nothing was transcribed or pasted. Your recording is available to retry."
    }
}

struct LocalEngine {
    let executable: URL
    let model: URL

    // Only file paths and language identifiers are passed as separate process arguments.
    private func run(_ tool: URL, _ arguments: [String]) throws -> Int32 {
        let process = Process()
        process.executableURL = tool
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus
    }

    func convert(_ source: URL, to audio: URL) throws {
        let staged = audio.deletingLastPathComponent().appendingPathComponent("converting.wav")
        defer { try? FileManager.default.removeItem(at: staged) }
        let status = try run(URL(fileURLWithPath: "/usr/bin/afconvert"),
                             ["-f","WAVE","-d","LEI16@16000","-c","1",source.path,staged.path])
        guard status == 0 else { throw AppIssue("This audio file could not be decoded. Try WAV, AIFF, M4A, or MP3.") }
        try FileManager.default.moveItem(at: staged, to: audio)
    }

    func inspect(_ audio: URL) throws -> TimeInterval {
        guard FileManager.default.fileExists(atPath: audio.path) else {
            throw AppIssue("There is no saved audio for this draft. Start a new recording.")
        }
        let file = try AVAudioFile(forReading: audio)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 4096),
              file.processingFormat.sampleRate > 0 else { throw AppIssue("Unable to read this recording.") }
        var audibleSamples = 0
        while file.framePosition < file.length && audibleSamples < 240 {
            try file.read(into: buffer, frameCount: buffer.frameCapacity)
            guard buffer.frameLength > 0, let samples = buffer.floatChannelData?[0] else { break }
            for i in 0..<Int(buffer.frameLength) where abs(samples[i]) > 0.002 { audibleSamples += 1 }
        }
        guard audibleSamples >= 240 else {
            throw AppIssue("No audible signal. Check the input level and try recording again.")
        }
        return Double(file.length) / file.processingFormat.sampleRate
    }

    func transcribe(_ audio: URL, language: String, reduceNoise: Bool = false, requireSpeech: Bool = false) throws -> (String, TimeInterval) {
        let duration = try inspect(audio)
        guard FileManager.default.isExecutableFile(atPath: executable.path),
              FileManager.default.fileExists(atPath: model.path) else {
            throw AppIssue("The bundled speech engine is missing. Reopen a complete copy of UtterDraft.")
        }
        var vadArguments: [String] = []
        if requireSpeech {
            let vadModel = modelDirectoryVAD
            guard FileManager.default.isReadableFile(atPath: vadModel.path) else {
                throw AppIssue("The speech detector is missing. Reinstall a complete copy of UtterDraft.")
            }
            // Keep short words and surrounding context. Never decode a mic take
            // without VAD when a VAD-enabled attempt finds no speech.
            vadArguments = ["--vad", "-vm", vadModel.path, "-vspd", "128", "-vsd", "500", "-vp", "480"]
        }
        let prefix = audio.deletingLastPathComponent().appendingPathComponent("recognition-" + UUID().uuidString)
        let output = prefix.appendingPathExtension("txt")
        let filtered = prefix.appendingPathExtension("wav")
        defer {
            try? FileManager.default.removeItem(at: output)
            try? FileManager.default.removeItem(at: filtered)
        }
        if reduceNoise, (try? DictationNoiseReduction.prepare(audio, at: filtered)) == true,
           let text = try? recognizeFile(filtered, language: language, using: prefix, output: output, vadArguments: vadArguments) {
            return (text, duration)
        }
        let text = try recognizeFile(audio, language: language, using: prefix, output: output, vadArguments: vadArguments)
        return (text, duration)
    }

    private var modelDirectoryVAD: URL {
        executable.deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Resources/ggml-silero-v6.2.0.bin")
    }

    private func recognizeFile(_ audio: URL, language: String, using prefix: URL, output: URL, vadArguments: [String]) throws -> String {
        try? FileManager.default.removeItem(at: output)
        let args = ["-m",model.path,"-f",audio.path,"-l",language,"-t","4","-otxt","-of",prefix.path,"-np","-nt","-sns"] + vadArguments
        // The CPU path also works when Metal cannot initialize in a restricted desktop session.
        var status = try run(executable, args)
        if status != 0 || !FileManager.default.fileExists(atPath: output.path) {
            try? FileManager.default.removeItem(at: output)
            status = try run(executable, args + ["-ng"])
        }
        guard status == 0, let result = try? String(contentsOf: output, encoding: .utf8) else {
            throw AppIssue("The local recognizer could not finish. Your audio is available to retry.")
        }
        let text = result.split(whereSeparator: { $0.isNewline })
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " ")
        guard !text.isEmpty, text != "[BLANK_AUDIO]" else {
            if !vadArguments.isEmpty { throw LocalSpeechIssue.noSpeech }
            throw AppIssue("No speech was recognized. Check the language and retry your saved audio.")
        }
        return text
    }
}
