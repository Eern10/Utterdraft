import Foundation
import AVFoundation
struct CloudResult: Decodable { let raw: String; let formatted: String; let warning: String? }
struct CloudRoute {
    let endpoint: URL
    let credential: String
    let context: [String:String]
    let vocabulary: [String:String]
    func edit(_ text: String, operation: String, language: String) async throws -> String {
        var request = URLRequest(url:endpoint.appendingPathComponent("v1/edits"))
        request.httpMethod = "POST"; request.timeoutInterval = 60
        request.setValue("Bearer "+credential,forHTTPHeaderField:"Authorization")
        request.setValue("application/json",forHTTPHeaderField:"Content-Type")
        request.httpBody = try JSONEncoder().encode(["source":text,"operation":operation,"language":language])
        let session = URLSession(configuration:.ephemeral,delegate:NoRedirects(),delegateQueue:nil)
        defer { session.finishTasksAndInvalidate() }
        let (data,response) = try await session.data(for:request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw AppIssue("The hosted edit failed. Your original text is still available.") }
        struct Reply: Decodable { let proposedText: String }
        return try JSONDecoder().decode(Reply.self,from:data).proposedText
    }
    func transcribe(_ audio: URL, language: String) async throws -> CloudResult {
        let file = try AVAudioFile(forReading:audio)
        guard file.length <= 16000*480 else { throw AppIssue("Cloud dictation supports recordings up to eight minutes. Retry offline for longer audio.") }
        guard let buffer = AVAudioPCMBuffer(pcmFormat:file.processingFormat,frameCapacity:320) else { throw AppIssue("Could not inspect audio.") }
        var voiced = 0
        while file.framePosition < file.length && voiced < 3 {
            try file.read(into:buffer,frameCount:320)
            guard buffer.frameLength > 0, let samples = buffer.floatChannelData?[0] else { break }
            let energy = (0..<Int(buffer.frameLength)).reduce(Float.zero) { $0 + samples[$1]*samples[$1] } / Float(buffer.frameLength)
            if energy > 0.000004 { voiced += 1 }
        }
        guard voiced >= 3 else { throw AppIssue("No audible voice activity detected locally.") }
        var req = URLRequest(url:endpoint.appendingPathComponent("dictate"))
        req.httpMethod="POST"; req.timeoutInterval=180
        req.setValue("Bearer "+credential,forHTTPHeaderField:"Authorization")
        req.setValue("audio/wav",forHTTPHeaderField:"Content-Type")
        let meta: [String:Any] = ["language":language,"context":context,"vocabulary":vocabulary]
        let info = try JSONSerialization.data(withJSONObject:meta)
        guard info.count < 7000 else { throw AppIssue("Cloud vocabulary exceeds the request limit. Reduce your phrasebook or retry offline.") }
        req.setValue(info.base64EncodedString(),forHTTPHeaderField:"X-SkillType-Context")
        let session=URLSession(configuration:.ephemeral,delegate:NoRedirects(),delegateQueue:nil)
        defer { session.finishTasksAndInvalidate() }
        let (data,response) = try await session.upload(for:req,fromFile:audio)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw AppIssue("Cloud transcription failed. Your recording is saved. Check your subscription or retry offline.") }
        return try JSONDecoder().decode(CloudResult.self,from:data)
    }
}
