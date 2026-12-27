import ColorBook
import Foundation
import TornLetterCore

/// The moments that have a sound.
public enum Cue: String, CaseIterable, Sendable {
    case asked, possible, sealed, called, refuted, solved

    public init(_ event: Event) {
        self =
            switch event {
            case .asked: .asked
            case .answered(_, _, .possible): .possible
            case .answered: .sealed
            case .called: .called
            case .refuted: .refuted
            case .solved: .solved
            }
    }
}

/// The game's few sounds, made here rather than recorded: paper, a wax seal, and soft bells.
public enum Tones {
    public static let rate = 22_050

    private struct Note {
        var pitch: Double
        var start = 0.0
        var loudness = 0.2
        /// Seconds until the note has all but gone.
        var length = 0.6
    }

    private static func notes(for cue: Cue) -> [Note] {
        switch cue {
        case .asked: []
        case .possible: [Note(pitch: 523.25, loudness: 0.14), Note(pitch: 659.25, start: 0.09, loudness: 0.14)]
        case .sealed: [Note(pitch: 98, loudness: 0.5, length: 0.18)]
        case .called: [Note(pitch: 440, length: 0.9), Note(pitch: 880, loudness: 0.08, length: 0.9)]
        case .refuted: [Note(pitch: 293.66, length: 0.4), Note(pitch: 220, start: 0.16, length: 0.6)]
        case .solved:
            [392, 493.88, 587.33, 783.99].enumerated().map {
                Note(pitch: $1, start: Double($0) * 0.13, length: 1)
            }
        }
    }

    /// Paper sliding on a table, or the press of a seal: noise that fades. Loudness and length.
    private static func rustle(for cue: Cue) -> (loudness: Double, length: Double)? {
        switch cue {
        case .asked: (0.16, 0.16)
        case .sealed: (0.10, 0.05)
        default: nil
        }
    }

    static func samples(for cue: Cue) -> [Int16] {
        let notes = notes(for: cue)
        let rustle = rustle(for: cue)
        let length = max(notes.map { $0.start + $0.length }.max() ?? 0, rustle?.length ?? 0)
        let count = Int(length * Double(rate))
        var rng = SeededRNG(seed: 1)
        var smooth = 0.0
        return (0..<count).map { index in
            let time = Double(index) / Double(rate)
            var value = 0.0
            for note in notes where time >= note.start && time < note.start + note.length {
                let age = time - note.start
                let wave = sin(2 * .pi * note.pitch * age) + 0.2 * sin(4 * .pi * note.pitch * age)
                value += note.loudness * fade(age, over: note.length) * wave
            }
            if let rustle, time < rustle.length {
                // Averaging takes the hiss off the noise.
                smooth += (Double(rng.below(2_001)) / 1_000 - 1 - smooth) * 0.35
                value += rustle.loudness * fade(time, over: rustle.length) * smooth * 2
            }
            return Int16(max(-1, min(1, value)) * 32_767)
        }
    }

    /// A quick start and a slow end. It reaches zero, so nothing clicks.
    private static func fade(_ age: Double, over length: Double) -> Double {
        min(age / 0.004, 1) * exp(-4 * age / length) * min((length - age) / 0.01, 1)
    }

    /// The sound as a WAV file.
    public static func wave(for cue: Cue) -> Data {
        let samples = samples(for: cue)
        var wave = Data("RIFF".utf8)
        append(UInt32(36 + samples.count * 2), to: &wave)
        wave.append(Data("WAVEfmt ".utf8))
        append(UInt32(16), to: &wave)
        append(UInt16(1), to: &wave)
        append(UInt16(1), to: &wave)
        append(UInt32(rate), to: &wave)
        append(UInt32(rate * 2), to: &wave)
        append(UInt16(2), to: &wave)
        append(UInt16(16), to: &wave)
        wave.append(Data("data".utf8))
        append(UInt32(samples.count * 2), to: &wave)
        for sample in samples { append(sample, to: &wave) }
        return wave
    }

    private static func append(_ value: some FixedWidthInteger, to data: inout Data) {
        withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
    }
}
