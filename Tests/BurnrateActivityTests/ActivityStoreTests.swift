import Testing
import Foundation
@testable import BurnrateActivity

private func tempCursors() -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent("cursors-\(UUID().uuidString).json")
}

private func day(_ iso: String) -> Date {
    ISO8601Parser().parse(iso)!
}

@Test("Rows roll up into days")
func rollsUpByDay() {
    var store = ActivityStore(cursorsURL: tempCursors())
    store.ingest(rows: [
        TranscriptRow(timestamp: day("2026-08-10T01:00:00.000Z"), tokens: 100),
        TranscriptRow(timestamp: day("2026-08-10T23:00:00.000Z"), tokens: 50),
        TranscriptRow(timestamp: day("2026-08-11T05:00:00.000Z"), tokens: 7),
    ])
    let days = store.days(endingOn: day("2026-08-16T00:00:00.000Z"), weeks: 2)
    let tenth = days.first { Calendar.gregorianUTC.isDate($0.day, inSameDayAs: day("2026-08-10T12:00:00.000Z")) }
    #expect(tenth?.tokens == 150)
    #expect(tenth?.messages == 2)
}

@Test("A grid of N weeks has exactly 7N cells")
func gridIsRectangular() {
    var store = ActivityStore(cursorsURL: tempCursors())
    store.ingest(rows: [])
    #expect(store.days(endingOn: day("2026-08-16T00:00:00.000Z"), weeks: 12).count == 84)
}

@Test("Days with no activity are present and zero")
func quietDaysAreZero() {
    var store = ActivityStore(cursorsURL: tempCursors())
    store.ingest(rows: [TranscriptRow(timestamp: day("2026-08-10T01:00:00.000Z"), tokens: 5)])
    let days = store.days(endingOn: day("2026-08-16T00:00:00.000Z"), weeks: 2)
    #expect(days.contains { $0.tokens == 0 })
    #expect(days.allSatisfy { $0.tokens >= 0 })
}

@Test("Cursors survive a save and reload")
func cursorsRoundTrip() throws {
    let url = tempCursors()
    var store = ActivityStore(cursorsURL: url)
    let key = URL(fileURLWithPath: "/tmp/a.jsonl")
    store.setCursor(FileCursor(inode: 42, size: 100, offset: 100), for: key)
    try store.save()

    var reloaded = ActivityStore(cursorsURL: url)
    reloaded.load()
    #expect(reloaded.cursor(for: key) == FileCursor(inode: 42, size: 100, offset: 100))
}

@Test("A missing cursor file loads as empty rather than throwing")
func missingCursorFileIsFine() throws {
    var store = ActivityStore(cursorsURL: tempCursors())
    store.load()
    #expect(store.cursor(for: URL(fileURLWithPath: "/tmp/none.jsonl")) == nil)
}

@Test("Daily totals survive a save and reload, not just cursors")
func totalsRoundTrip() throws {
    let url = tempCursors()
    var store = ActivityStore(cursorsURL: url)
    store.ingest(rows: [
        TranscriptRow(timestamp: day("2026-08-10T01:00:00.000Z"), tokens: 100),
        TranscriptRow(timestamp: day("2026-08-11T01:00:00.000Z"), tokens: 250),
    ])
    store.setCursor(FileCursor(inode: 7, size: 10, offset: 10),
                    for: URL(fileURLWithPath: "/tmp/a.jsonl"))
    try store.save()

    var reloaded = ActivityStore(cursorsURL: url)
    reloaded.load()

    let days = reloaded.days(endingOn: day("2026-08-16T00:00:00.000Z"), weeks: 2)
    #expect(days.reduce(0) { $0 + $1.tokens } == 350)
    #expect(reloaded.cursor(for: URL(fileURLWithPath: "/tmp/a.jsonl"))
            == FileCursor(inode: 7, size: 10, offset: 10))
}

@Test("A reloaded store that has consumed every byte still reports history")
func reloadWithoutNewRowsKeepsHistory() throws {
    // This is the second-launch case: cursors say there is nothing new to read,
    // so if totals were not persisted the grid would be blank.
    let url = tempCursors()
    var store = ActivityStore(cursorsURL: url)
    store.ingest(rows: [TranscriptRow(timestamp: day("2026-08-10T01:00:00.000Z"),
                                      tokens: 999)])
    try store.save()

    var second = ActivityStore(cursorsURL: url)
    second.load()
    second.ingest(rows: [])   // nothing new, exactly as a warm scan would give

    let days = second.days(endingOn: day("2026-08-16T00:00:00.000Z"), weeks: 2)
    #expect(days.contains { $0.tokens == 999 })
}

@Test("A corrupt store file loads as empty rather than throwing")
func corruptFileIsEmpty() throws {
    let url = tempCursors()
    try Data("not json at all".utf8).write(to: url)
    var store = ActivityStore(cursorsURL: url)
    store.load()
    #expect(store.cursor(for: URL(fileURLWithPath: "/tmp/a.jsonl")) == nil)
    #expect(store.days(endingOn: day("2026-08-16T00:00:00.000Z"), weeks: 1)
            .allSatisfy { $0.tokens == 0 })
}
