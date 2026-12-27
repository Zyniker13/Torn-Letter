import Foundation
import TornLetterPlay

/// How the letters played alone on this device have gone.
struct PlayerRecord: Codable, Equatable {
    var played = 0
    var solved = 0
    /// Days whose letter this player solved first, written as 20261223.
    var dailySolved: Set<Int> = []
    var dailyPlayed: Set<Int> = []
}

struct Preferences: Codable, Equatable {
    enum Pace: String, Codable, CaseIterable {
        case relaxed, steady, quick

        var seconds: Double {
            switch self {
            case .relaxed: 2.4
            case .steady: 1.4
            case .quick: 0.5
            }
        }

        var label: String { rawValue.capitalized }
    }

    var playerName = "You"
    var pace: Pace = .steady
    var showsColorWords = false
    var hasSound = true

    init() {}

    /// Settings saved by an earlier version lack the newer ones, which then start as usual.
    init(from decoder: any Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        playerName = try saved.decodeIfPresent(String.self, forKey: .playerName) ?? playerName
        pace = try saved.decodeIfPresent(Pace.self, forKey: .pace) ?? pace
        showsColorWords = try saved.decodeIfPresent(Bool.self, forKey: .showsColorWords) ?? showsColorWords
        hasSound = try saved.decodeIfPresent(Bool.self, forKey: .hasSound) ?? hasSound
    }
}

/// Everything the app keeps between launches, in the app's own storage on this device.
struct GameStore {
    private let defaults: UserDefaults?

    /// With `keeps` off nothing is read or written, which the tests use.
    init(keeps: Bool) { defaults = keeps ? .standard : nil }

    func load<Value: Decodable>(_ type: Value.Type, _ key: Key) -> Value? {
        defaults?.data(forKey: key.rawValue).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }

    func save(_ value: (some Encodable)?, _ key: Key) {
        guard let value, let data = try? JSONEncoder().encode(value) else {
            defaults?.removeObject(forKey: key.rawValue)
            return
        }
        defaults?.set(data, forKey: key.rawValue)
    }

    enum Key: String {
        case table = "table.v1"
        case record = "record.v1"
        case preferences = "preferences.v1"
        case lessonDone = "lesson.done.v1"
        /// Moves in far letters that haven't been sent yet.
        case farOutbox = "far.outbox.v1"
        /// How much of each far letter the player has seen.
        case farSeen = "far.seen.v1"
    }
}
