import Foundation
import CryptoKit

public extension Calendar {
    /// Days are bucketed in UTC so the grid does not shift under the user when
    /// they travel or when daylight saving changes.
    static let gregorianUTC: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
}

public struct DayActivity: Codable, Sendable, Equatable {
    public let day: Date
    public var messages: Int
    public var tokens: Int

    public init(day: Date, messages: Int, tokens: Int) {
        self.day = day
        self.messages = messages
        self.tokens = tokens
    }
}

/// Daily rollup plus the per-file cursors that make rescans cheap.
public struct ActivityStore: Sendable {
    private let cursorsURL: URL
    private var cursors: [String: FileCursor] = [:]
    private var totals: [Date: DayActivity] = [:]

    /// Per-install random salt for the cursor keys. See `key(for:)`.
    private var salt: Data = Self.freshSalt()

    public init(cursorsURL: URL) { self.cursorsURL = cursorsURL }

    private static func freshSalt() -> Data {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes)
    }

    /// The on-disk key for a transcript file.
    ///
    /// Cursors used to be keyed by absolute path, which was harmless while the
    /// store lived only in memory and fatal the moment it was persisted: it
    /// would have written the full path of every transcript — and therefore
    /// every project name — to disk, in a codebase whose stated rule is that no
    /// path, filename, or transcript content is ever persisted.
    ///
    /// Hashing keeps the store's only requirement, which is lookup by path, and
    /// drops the one capability it never needed, which is recovering a path
    /// from the file. Salted per install so the same project on two machines
    /// does not produce a matching key, and so the digests are not a dictionary
    /// anyone could precompute against common paths.
    private func key(for file: URL) -> String {
        var hasher = SHA256()
        hasher.update(data: salt)
        hasher.update(data: Data(file.path.utf8))
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    public mutating func ingest(rows: [TranscriptRow]) {
        for row in rows {
            let day = Calendar.gregorianUTC.startOfDay(for: row.timestamp)
            var entry = totals[day] ?? DayActivity(day: day, messages: 0, tokens: 0)
            entry.messages += 1
            entry.tokens += row.tokens
            totals[day] = entry
        }
    }

    /// A rectangular grid ending on the week containing `endingOn`.
    public func days(endingOn: Date, weeks: Int) -> [DayActivity] {
        guard weeks > 0 else { return [] }
        let cal = Calendar.gregorianUTC
        let endDay = cal.startOfDay(for: endingOn)
        let weekday = cal.component(.weekday, from: endDay) - 1      // 0 = Sunday
        guard let lastSunday = cal.date(byAdding: .day, value: -weekday, to: endDay),
              let start = cal.date(byAdding: .day, value: -(weeks - 1) * 7, to: lastSunday)
        else { return [] }

        return (0..<(weeks * 7)).compactMap { i in
            guard let d = cal.date(byAdding: .day, value: i, to: start) else { return nil }
            return totals[d] ?? DayActivity(day: d, messages: 0, tokens: 0)
        }
    }

    public func cursor(for file: URL) -> FileCursor? { cursors[key(for: file)] }

    public mutating func setCursor(_ cursor: FileCursor, for file: URL) {
        cursors[key(for: file)] = cursor
    }

    /// Everything the store persists, written as a single document.
    ///
    /// Cursors and totals must round-trip together. Saving cursors alone tells the
    /// next launch that every byte has been consumed while leaving it with no
    /// history — a permanently blank grid.
    private struct PersistedState: Codable {
        /// Bumped when the shape changes. Version 1 keyed cursors by absolute
        /// path; such a file is discarded rather than read, both because its
        /// keys cannot be matched against salted digests and because it should
        /// not be left sitting on disk.
        var version: Int = Self.currentVersion
        var salt: Data
        var cursors: [String: FileCursor]
        var totals: [DayActivity]

        static let currentVersion = 2
    }

    public func save() throws {
        let state = PersistedState(salt: salt, cursors: cursors,
                                   totals: Array(totals.values))
        let data = try JSONEncoder().encode(state)
        try FileManager.default.createDirectory(
            at: cursorsURL.deletingLastPathComponent(),
            withIntermediateDirectories: true)
        try data.write(to: cursorsURL, options: .atomic)

        // Owner-only. The file holds no paths and no content, but it does
        // describe when this account was working and how much it spent doing
        // so, which is nobody else's business on a shared machine.
        try? FileManager.default.setAttributes([.posixPermissions: 0o600],
                                               ofItemAtPath: cursorsURL.path)
    }

    /// Loads the persisted state, or resets to empty. Both a missing file and a
    /// corrupt one are legitimate, expected conditions here — the widget must
    /// start even if its state file was never written yet or was damaged — so
    /// neither one is a failure this method reports to its caller.
    public mutating func load() {
        guard let data = try? Data(contentsOf: cursorsURL),
              let state = try? JSONDecoder().decode(PersistedState.self, from: data),
              state.version == PersistedState.currentVersion,
              !state.salt.isEmpty
        else {
            // A missing, corrupt, or older-format file all land here. Keeping
            // the freshly generated salt matters: reusing one read from a file
            // we just rejected would key new cursors against a digest space we
            // have no reason to trust.
            cursors = [:]
            totals = [:]
            return
        }
        salt = state.salt
        cursors = state.cursors
        // `uniquingKeysWith:` rather than `uniqueKeysWithValues:`: a damaged-but-
        // still-parseable file could contain a duplicate day, and this method's
        // whole contract is to survive a bad file, not trap on one.
        totals = Dictionary(state.totals.map { ($0.day, $0) }, uniquingKeysWith: { _, latest in latest })
    }
}
