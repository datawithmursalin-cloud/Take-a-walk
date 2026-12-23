import Foundation

/// Four soft rising notes and a pause, four seconds in all, generated locally as mono PCM WAV.
/// No downloaded assets or system alert-sound settings are needed.
public enum ReminderTone {
    public static func wavData() -> Data {
        let rate = 22_050
        let frames = rate * 4
        let byteCount = UInt32(frames * 2)
        var data = Data()
        func word(_ value: UInt16) {
            var value = value.littleEndian
            withUnsafeBytes(of: &value) { data.append(contentsOf: $0) }
        }
        func dword(_ value: UInt32) {
            var value = value.littleEndian
            withUnsafeBytes(of: &value) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: "RIFF".utf8)
        dword(36 + byteCount)
        data.append(contentsOf: "WAVEfmt ".utf8)
        dword(16)
        word(1) // PCM
        word(1) // Mono
        dword(UInt32(rate))
        dword(UInt32(rate * 2))
        word(2)
        word(16)
        data.append(contentsOf: "data".utf8)
        dword(byteCount)
        for frame in 0..<frames {
            let time = Double(frame) / Double(rate)
            var sample = 0.0
            for (index, pitch) in [392.0, 523.25, 659.25, 783.99].enumerated() {
                let t = time - 0.4 * Double(index)
                if t >= 0 {
                    // The overtone fades sooner than the note, like a plucked wooden key.
                    let note = exp(-2.2 * t) * sin(2 * .pi * pitch * t) + 0.12 * exp(-7 * t) * sin(4 * .pi * pitch * t)
                    sample += 0.24 * min(1, t / 0.02) * note
                }
            }
            sample *= min(1, (4 - time) / 0.5)
            let pcm = Int16(max(-1, min(1, sample)) * Double(Int16.max))
            word(UInt16(bitPattern: pcm))
        }
        return data
    }
}
