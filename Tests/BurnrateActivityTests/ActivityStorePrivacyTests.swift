import Testing
import Foundation
@testable import BurnrateActivity

// Persisting the store was a merge blocker that got closed, then never wired up
// in the app. When it finally is, it must not carry transcript paths onto disk:
// keying cursors by absolute path was harmless in memory and would have written
// the full path of every transcript — and so every project name — into a state
// file, in a codebase whose stated rule is that no path, filename or content is
// ever persisted.

private func tempURL() -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent("bezel-privacy-\(UUID().uuidString)")
        .appendingPathComponent("state.json")
}

private func transcript(_ name: String) -> URL {
    URL(fileURLWithPath: "/Users/someone/.claude/projects/secret-client-work/\(name).jsonl")
}

@Test("A saved state file contains no transcript path")
func savedStateHasNoPaths() throws {
    let url = tempURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

    var store = ActivityStore(cursorsURL: url)
    store.setCursor(FileCursor(inode: 1, size: 10, offset: 10), for: transcript("chat"))
    store.ingest(rows: [TranscriptRow(timestamp: Date(), tokens: 500)])
    try store.save()

    let text = try String(contentsOf: url, encoding: .utf8)
    #expect(!text.contains("secret-client-work"))
    #expect(!text.contains("chat.jsonl"))
    #expect(!text.contains("/Users/"))
    #expect(!text.contains(".claude"))
}

@Test("Cursors still resolve after a save and reload")
func cursorsSurviveRoundTrip() throws {
    let url = tempURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let file = transcript("session")

    var written = ActivityStore(cursorsURL: url)
    written.setCursor(FileCursor(inode: 7, size: 4_096, offset: 4_096), for: file)
    try written.save()

    var read = ActivityStore(cursorsURL: url)
    read.load()

    // The salt has to persist with the digests, or every key would miss and the
    // cold rescan this exists to avoid would happen on every launch anyway.
    #expect(read.cursor(for: file)?.offset == 4_096)
    #expect(read.cursor(for: file)?.inode == 7)
}

@Test("Two files do not collide")
func distinctFilesGetDistinctKeys() throws {
    let url = tempURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

    var store = ActivityStore(cursorsURL: url)
    store.setCursor(FileCursor(inode: 1, size: 100, offset: 100), for: transcript("a"))
    store.setCursor(FileCursor(inode: 2, size: 200, offset: 200), for: transcript("b"))

    #expect(store.cursor(for: transcript("a"))?.offset == 100)
    #expect(store.cursor(for: transcript("b"))?.offset == 200)
}

@Test("Two installs key the same path differently")
func saltDiffersPerInstall() throws {
    let a = tempURL(), b = tempURL()
    defer {
        try? FileManager.default.removeItem(at: a.deletingLastPathComponent())
        try? FileManager.default.removeItem(at: b.deletingLastPathComponent())
    }
    let file = transcript("shared")

    var first = ActivityStore(cursorsURL: a)
    first.setCursor(FileCursor(inode: 1, size: 1, offset: 1), for: file)
    try first.save()

    var second = ActivityStore(cursorsURL: b)
    second.setCursor(FileCursor(inode: 1, size: 1, offset: 1), for: file)
    try second.save()

    // Unsalted digests of a small, guessable set of paths would be a dictionary
    // anyone could precompute. Two state files for the same project must not
    // look alike.
    let textA = try String(contentsOf: a, encoding: .utf8)
    let textB = try String(contentsOf: b, encoding: .utf8)
    #expect(textA != textB)
}

@Test("An older-format file is discarded rather than misread")
func legacyFileIsDiscarded() throws {
    let url = tempURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                            withIntermediateDirectories: true)

    // Version 1: cursors keyed by plaintext path, no salt.
    let legacy = """
    { "cursors": { "/Users/someone/.claude/projects/x.jsonl":
        { "inode": 1, "size": 10, "offset": 10 } }, "totals": [] }
    """
    try legacy.write(to: url, atomically: true, encoding: .utf8)

    var store = ActivityStore(cursorsURL: url)
    store.load()

    // Costs one full rescan, which is the right price for not trusting keys
    // that cannot be matched and should not be on disk.
    #expect(store.cursor(for: URL(fileURLWithPath: "/Users/someone/.claude/projects/x.jsonl"))
            == nil)
}

@Test("The state file is readable only by its owner")
func stateFileIsOwnerOnly() throws {
    let url = tempURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

    var store = ActivityStore(cursorsURL: url)
    store.ingest(rows: [TranscriptRow(timestamp: Date(), tokens: 1)])
    try store.save()

    let mode = try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions]
    // No paths in here, but it does describe when this account works and how
    // much it spends doing so.
    #expect((mode as? NSNumber)?.int16Value == 0o600)
}
