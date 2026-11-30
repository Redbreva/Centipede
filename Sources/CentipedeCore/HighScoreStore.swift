import Foundation

public struct HighScoreEntry: Codable, Equatable, Sendable {
    public let initials: String
    public let score: Int
    public let wave: Int

    public init(initials: String, score: Int, wave: Int) {
        let cleaned = initials
            .uppercased()
            .filter { $0.isLetter || $0.isNumber || $0 == " " }
            .prefix(3)
        self.initials = String(cleaned).padding(toLength: 3, withPad: " ", startingAt: 0)
        self.score = max(0, score)
        self.wave = max(1, wave)
    }
}

public final class HighScoreStore {
    public static let maxEntries = 8

    public static let defaultEntries: [HighScoreEntry] = [
        HighScoreEntry(initials: "EDL", score: 22_400, wave: 8),
        HighScoreEntry(initials: "DON", score: 18_250, wave: 7),
        HighScoreEntry(initials: "ATA", score: 15_600, wave: 6),
        HighScoreEntry(initials: "BUG", score: 12_900, wave: 5),
        HighScoreEntry(initials: "ZAP", score: 9_800, wave: 4),
        HighScoreEntry(initials: "SPD", score: 7_400, wave: 3),
        HighScoreEntry(initials: "SCR", score: 5_100, wave: 2),
        HighScoreEntry(initials: "ARC", score: 3_200, wave: 1)
    ]

    public let fileURL: URL
    public private(set) var entries: [HighScoreEntry]

    public var topScore: Int {
        entries.first?.score ?? 0
    }

    public init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            self.fileURL = appSupport
                .appendingPathComponent("Centipede", isDirectory: true)
                .appendingPathComponent("highscores.json")
        }
        self.entries = Self.defaultEntries
        load()
    }

    public func qualifies(score: Int) -> Bool {
        guard score > 0 else { return false }
        if entries.count < Self.maxEntries {
            return true
        }
        return score > (entries.last?.score ?? 0)
    }

    @discardableResult
    public func record(initials: String, score: Int, wave: Int) -> [HighScoreEntry] {
        let entry = HighScoreEntry(initials: initials, score: score, wave: wave)
        entries.append(entry)
        entries.sort { lhs, rhs in
            if lhs.score != rhs.score {
                return lhs.score > rhs.score
            }
            return lhs.wave > rhs.wave
        }
        if entries.count > Self.maxEntries {
            entries = Array(entries.prefix(Self.maxEntries))
        }
        save()
        return entries
    }

    public func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            entries = Self.defaultEntries
            return
        }
        do {
            let data = try Data(contentsOf: fileURL)
            let decoded = try JSONDecoder().decode([HighScoreEntry].self, from: data)
            if !decoded.isEmpty {
                entries = Array(
                    decoded
                        .sorted { $0.score != $1.score ? $0.score > $1.score : $0.wave > $1.wave }
                        .prefix(Self.maxEntries)
                )
            }
        } catch {
            entries = Self.defaultEntries
        }
    }

    public func save() {
        do {
            let dir = fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(entries)
            try data.write(to: fileURL, options: [.atomic])
        } catch {
            // Best-effort local persistence
        }
    }
}
