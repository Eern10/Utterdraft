import Foundation

// AVAudioRecorder finalizes RIFF lengths on stop. Use complete sample pairs
// currently on disk and skip optional chunks before the data payload.
struct RecordingReader {
    let url: URL
    private(set) var position: UInt64?
    init(_ url: URL) { self.url = url }

    mutating func read() throws -> Data {
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        if position == nil {
            let prefix = try file.read(upToCount: 12) ?? Data()
            guard prefix.count == 12 else { return Data() }
            guard prefix.starts(with: Data("RIFF".utf8)), prefix.suffix(4) == Data("WAVE".utf8)
            else { throw AppIssue("The recorder did not produce a PCM WAV file.") }
            while true {
                let header = try file.read(upToCount: 8) ?? Data()
                guard header.count == 8 else { return Data() }
                if header.starts(with: Data("data".utf8)) { position = try file.offset(); break }
                let length = header.suffix(4).enumerated().reduce(UInt64(0)) { $0 | UInt64($1.element) << ($1.offset*8) }
                guard length < 1_048_576 else { throw AppIssue("Invalid recording header.") }
                try file.seek(toOffset: file.offset() + length + length % 2)
            }
        }
        try file.seek(toOffset: position!)
        var bytes = try file.read(upToCount: 256000) ?? Data()
        if bytes.count % 2 != 0 { bytes.removeLast() }
        position! += UInt64(bytes.count)
        return bytes
    }
}

@MainActor
final class LiveSpeech {
    private let session = URLSession(configuration: .ephemeral, delegate: NoRedirects(), delegateQueue: nil)
    private var socket: URLSessionWebSocketTask?
    private var finished = false
    private var job: Task<CloudResult, Error>?
    func start(route: CloudRoute, file: URL, language: String, preview: @escaping (String) -> Void) {
        job = Task {
            defer { session.invalidateAndCancel() }
            try Task.checkCancellation()
            var request = URLRequest(url: route.endpoint.appendingPathComponent("v1/speech/tickets"))
            request.httpMethod = "POST"
            request.setValue("Bearer " + route.credential, forHTTPHeaderField: "Authorization")
            let (data, response) = try await session.data(for: request)
            try Task.checkCancellation()
            struct Ticket: Decodable { let ticket: String }
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw AppIssue("Could not authorize live speech. Your recording is saved for retry.") }
            let ticket = try JSONDecoder().decode(Ticket.self, from: data)
            guard var address = URLComponents(url: route.endpoint.appendingPathComponent("v1/speech"), resolvingAgainstBaseURL: false),
                  address.scheme == "https" || Self.testLoopback(address) else { throw AppIssue("Live speech requires HTTPS.") }
            address.scheme = address.scheme == "https" ? "wss" : "ws"
            guard let url = address.url else { throw AppIssue("Invalid live speech endpoint.") }
            var upgrade = URLRequest(url: url)
            upgrade.setValue("Bearer " + ticket.ticket, forHTTPHeaderField: "Authorization")
            let ws = session.webSocketTask(with: upgrade)
            self.socket = ws
            ws.resume()
            defer { ws.cancel(with: .normalClosure, reason: nil) }
            func command(_ object: [String: Any]) async throws {
                let data = try JSONSerialization.data(withJSONObject: object)
                try await ws.send(.string(String(decoding: data, as: UTF8.self)))
            }
            func receive(_ type: String) async throws -> [String: Any] {
                guard case let .string(value) = try await ws.receive(),
                      let event = try JSONSerialization.jsonObject(with: Data(value.utf8)) as? [String: Any],
                      event["type"] as? String == type else { throw AppIssue("Live speech could not finish. Retry the saved audio.") }
                return event
            }
            try await command(["type":"start","version":1,"language":language,"context":route.context,"vocabulary":route.vocabulary])
            _ = try await receive("ready")
            var reader = RecordingReader(file), sequence: UInt32 = 0
            var pending = Data(), voiced = false
            while true {
                try Task.checkCancellation()
                let chunk = try reader.read()
                if !voiced {
                    pending.append(chunk)
                    voiced = pending.withUnsafeBytes { bytes in
                        bytes.bindMemory(to: Int16.self).lazy.filter { abs(Int(Int16(littleEndian: $0))) > 100 }.prefix(240).count >= 240
                    }
                    if !voiced && pending.count > 16000 { pending = Data(pending.suffix(16000)) }
                }
                let payload = voiced && !pending.isEmpty ? pending : chunk
                if voiced { pending.removeAll(keepingCapacity: false) }
                if voiced && !payload.isEmpty {
                    for start in stride(from: 0, to: payload.count, by: 256000) {
                        sequence += 1
                        var n = sequence.bigEndian
                        var packet = withUnsafeBytes(of: &n) { Data($0) }
                        packet.append(payload.subdata(in: start..<min(start + 256000, payload.count)))
                        try await ws.send(.data(packet))
                        let event = try await receive("ack")
                        guard event["through"] as? Int == Int(sequence) else { throw AppIssue("Speech stream lost synchronization.") }
                        if let partial = event["partial"] as? String { preview(partial) }
                    }
                }
                if finished && chunk.isEmpty { break }
                if !finished { try await Task.sleep(nanoseconds: 200_000_000) }
            }
            guard voiced else { throw AppIssue("No audible speech. Check the microphone and retry.") }
            try await command(["type":"finish","lastSequence":sequence])
            let final = try await receive("final")
            return try JSONDecoder().decode(CloudResult.self, from: JSONSerialization.data(withJSONObject: final))
        }
    }
    private static func testLoopback(_ address: URLComponents) -> Bool {
#if SKILLTYPE_STREAM_TEST
        return address.scheme == "http" && address.host == "127.0.0.1"
#else
        return false
#endif
    }

    func finish() async throws -> CloudResult {
        finished = true
        guard let job else { throw AppIssue("Speech stream did not start.") }
        return try await job.value
    }
    func cancel() { job?.cancel(); socket?.cancel(with: .goingAway, reason: nil) }
}

// A conservative energy gate for provisional local previews only.
// It never edits, trims or rejects the saved recording or final transcript.
enum PreviewVoiceActivity {
    static func hasSustainedSignal(_ pcm: Data) -> Bool {
        let frameBytes = 640 // 20 ms of mono PCM16 at 16 kHz.
        let frameCount = pcm.count / frameBytes
        guard frameCount >= 3 else { return false }
        return pcm.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            var history = 0
            for frame in max(0, frameCount - 100)..<frameCount {
                let start = frame * frameBytes
                var energy: Int64 = 0
                for i in stride(from: start, to: start + frameBytes, by: 2) {
                    let bits = UInt16(bytes[i]) | (UInt16(bytes[i + 1]) << 8)
                    let sample = Int64(Int16(bitPattern: bits))
                    energy += sample * sample
                }
                // Three active frames in 120 ms reject an isolated transient.
                history = ((history << 1) | (energy >= 320 * 200 * 200 ? 1 : 0)) & 0x3f
                if history.nonzeroBitCount >= 3 { return true }
            }
            return false
        }
    }
}

// One recognizer at a time. A preview owns its temporary WAV and can never
// overwrite the final transcript or the microphone recovery file.
struct LocalPreview {
    static func recognize(_ pcm: Data, engine: LocalEngine, language: String) throws -> String {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
        defer { try? FileManager.default.removeItem(at: url) }
        var wav = Data("RIFF".utf8)
        func number<T: FixedWidthInteger>(_ value: T) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { wav.append(contentsOf: $0) }
        }
        number(UInt32(pcm.count + 36)); wav.append(Data("WAVEfmt ".utf8))
        number(UInt32(16)); number(UInt16(1)); number(UInt16(1)); number(UInt32(16000))
        number(UInt32(32000)); number(UInt16(2)); number(UInt16(16))
        wav.append(Data("data".utf8)); number(UInt32(pcm.count)); wav.append(pcm)
        try wav.write(to: url, options: .atomic)
        return try engine.transcribe(url, language: language, requireSpeech: true).0
    }

    static func follow(_ url: URL, engine: LocalEngine, language: String,
                       publish: @escaping @MainActor (String) -> Void) async {
        var reader = RecordingReader(url)
        var window = Data(), fresh = 0
        while !Task.isCancelled {
            guard let bytes = try? reader.read() else { return }
            window.append(bytes); fresh += bytes.count
            if window.count > 192000 { window = Data(window.suffix(192000)) }
            if fresh >= 64000 {
                fresh = 0
                if PreviewVoiceActivity.hasSustainedSignal(window),
                   let text = try? recognize(window, engine: engine, language: language), !Task.isCancelled {
                    await publish(text)
                }
            }
            do { try await Task.sleep(nanoseconds: 250_000_000) } catch { return }
        }
    }
}
