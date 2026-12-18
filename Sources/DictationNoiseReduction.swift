import Foundation
import AVFoundation

/// Conservative stationary-noise reduction for short on-device dictation.
enum DictationNoiseReduction {
    static let sampleRate = 16_000.0
    static let maxFrames = 120 * 16_000
    private static let size = 512
    private static let hop = 256
    private static let window = (0..<size).map { sin(Double.pi * (Double($0) + 0.5) / Double(size)) }

    @discardableResult
    static func prepare(_ source: URL, at output: URL) throws -> Bool {
        let audio = try AVAudioFile(forReading: source)
        guard audio.processingFormat.sampleRate == sampleRate, audio.processingFormat.channelCount == 1,
              audio.length >= 4_096, audio.length <= AVAudioFramePosition(maxFrames),
              let buffer = AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: AVAudioFrameCount(audio.length))
        else { return false }
        try audio.read(into: buffer)
        guard let channel = buffer.floatChannelData?[0],
              let cleaned = reduce(Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength))))
        else { return false }
        for i in cleaned.indices { channel[i] = cleaned[i] }
        let settings: [String: Any] = [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: sampleRate,
                                      AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16,
                                      AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false]
        let file = try AVAudioFile(forWriting: output, settings: settings)
        try file.write(from: buffer)
        return true
    }

    static func reduce(_ samples: [Float]) -> [Float]? {
        guard samples.count >= 4_096, samples.count <= maxFrames, samples.allSatisfy(\.isFinite) else { return nil }
        var frames: [(start: Int, power: Double)] = []
        let calibration = min(samples.count, Int(sampleRate) * 5)
        for start in stride(from: 0, through: calibration - size, by: hop) {
            var power = 0.0
            for i in start..<(start + size) { let x = Double(samples[i]); power += x * x }
            frames.append((start, power / Double(size)))
        }
        frames.sort { $0.power < $1.power }
        let quiet = frames[frames.count / 5].power
        let loud = frames[frames.count * 4 / 5].power
        // With clean pauses, no stable noise needs filtering. If speech/noise cannot be
        // separated confidently, leave the original unchanged rather than gating words.
        guard quiet > 0.000003, loud > quiet * 2.5 else { return nil }
        let ref = Array(frames.prefix(max(4, frames.count / 6)))
        var noise = Array(repeating: 0.0, count: size / 2 + 1)
        for frame in ref {
            let (r, im) = spectrum(samples, start: frame.start)
            for bin in noise.indices { noise[bin] += (r[bin] * r[bin] + im[bin] * im[bin]) / Double(ref.count) }
        }
        var sum = Array(repeating: 0.0, count: samples.count)
        var norm = sum
        var previous = Array(repeating: 1.0, count: noise.count)
        for start in stride(from: -hop, to: samples.count, by: hop) {
            var (r, im) = spectrum(samples, start: start)
            for bin in noise.indices {
                let p = r[bin] * r[bin] + im[bin] * im[bin]
                let ratio = noise[bin] / max(p, 1e-12)
                let target = max(0.50, 1 - 0.55 * ratio)
                let gain = 0.25 * previous[bin] + 0.75 * target
                previous[bin] = gain
                r[bin] *= gain; im[bin] *= gain
                if bin > 0, bin < size / 2 { r[size-bin] *= gain; im[size-bin] *= gain }
            }
            transform(&r, &im, inverse: true)
            for i in 0..<size {
                let j = start + i
                if j >= 0, j < samples.count { sum[j] += r[i] * window[i]; norm[j] += window[i] * window[i] }
            }
        }
        return samples.indices.map { Float(max(-1, min(1, sum[$0] / max(norm[$0], 0.0001)))) }
    }

    private static func spectrum(_ samples: [Float], start: Int) -> ([Double], [Double]) {
        var r = Array(repeating: 0.0, count: size)
        var im = r
        for i in 0..<size {
            let j = start + i
            if j >= 0, j < samples.count { r[i] = Double(samples[j]) * window[i] }
        }
        transform(&r, &im, inverse: false)
        return (r, im)
    }

    private static func transform(_ r: inout [Double], _ im: inout [Double], inverse: Bool) {
        var reversed = 0
        for j in 1..<size {
            var bit = size >> 1
            while reversed & bit != 0 { reversed ^= bit; bit >>= 1 }
            reversed ^= bit
            if j < reversed { r.swapAt(j, reversed); im.swapAt(j, reversed) }
        }
        var length = 2
        while length <= size {
            let half = length / 2, angle = (inverse ? 2.0 : -2.0) * Double.pi / Double(length)
            let stepR = cos(angle), stepI = sin(angle)
            for start in stride(from: 0, to: size, by: length) {
                var wr = 1.0, wi = 0.0
                for offset in 0..<half {
                    let j = start + offset, k = j + half
                    let tr = r[k] * wr - im[k] * wi, ti = r[k] * wi + im[k] * wr
                    r[k] = r[j] - tr; im[k] = im[j] - ti
                    r[j] += tr; im[j] += ti
                    let nextR = wr * stepR - wi * stepI
                    wi = wr * stepI + wi * stepR; wr = nextR
                }
            }
            length <<= 1
        }
        if inverse { for i in 0..<size { r[i] /= Double(size); im[i] /= Double(size) } }
    }
}
