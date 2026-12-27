import Foundation
import Testing
import TornLetterCore

@testable import TornLetterPlay

@Suite struct ToneTests {
    @Test(arguments: Cue.allCases) func everyCueIsAShortSoundThatEndsInSilence(cue: Cue) throws {
        let samples = Tones.samples(for: cue)
        #expect((0.1...1.5).contains(Double(samples.count) / Double(Tones.rate)))
        let peak = try #require(samples.map { abs(Int($0)) }.max())
        #expect((1_500...26_000).contains(peak), "\(cue) peaks at \(peak)")
        #expect(abs(Int(samples[0])) < 200)
        #expect(abs(Int(try #require(samples.last))) < 200)
        #expect(Tones.wave(for: cue).count == 44 + samples.count * 2)
    }

    @Test func noTwoCuesSoundAlike() {
        #expect(Set(Cue.allCases.map(Tones.samples)).count == Cue.allCases.count)
    }

    @Test func eventsHaveTheirOwnCues() {
        let guess = Guess(color: 0, name: 0)
        #expect(Cue(.asked(asker: 0, answerer: 1, guess, owed: false)) == .asked)
        #expect(Cue(.answered(seat: 1, guess, .possible)) == .possible)
        #expect(Cue(.answered(seat: 1, guess, .notThatColor)) == .sealed)
        #expect(Cue(.answered(seat: 1, guess, .notThatName)) == .sealed)
    }
}
