import Testing
import Foundation
@testable import BurnrateActivity

private func tempFile(_ contents: String) throws -> URL {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("scan-\(UUID().uuidString).jsonl")
    try contents.write(to: url, atomically: true, encoding: .utf8)
    return url
}

private let line1 = #"{"timestamp":"2026-08-10T12:00:00.000Z","message":{"usage":{"input_tokens":10,"output_tokens":5}}}"# + "\n"
private let line2 = #"{"timestamp":"2026-08-10T13:00:00.000Z","message":{"usage":{"input_tokens":7,"output_tokens":3}}}"# + "\n"
private let line3 = #"{"timestamp":"2026-08-11T09:00:00.000Z","message":{"usage":{"input_tokens":1,"output_tokens":1}}}"# + "\n"

@Test("A fresh scan reads every row")
func scansWholeFile() throws {
    let url = try tempFile(line1 + line2)
    let result = try TranscriptScanner.scan(file: url, from: nil)
    #expect(result.rows.count == 2)
    #expect(result.rows[0].tokens == 15)
    #expect(result.cursor.offset == result.cursor.size)
}

@Test("A rescan with the cursor reads only what was appended")
func readsOnlyTheDelta() throws {
    let url = try tempFile(line1 + line2)
    let first = try TranscriptScanner.scan(file: url, from: nil)

    let handle = try FileHandle(forWritingTo: url)
    try handle.seekToEnd()
    try handle.write(contentsOf: Data(line3.utf8))
    try handle.close()

    let second = try TranscriptScanner.scan(file: url, from: first.cursor)
    #expect(second.rows.count == 1)
    #expect(second.rows[0].tokens == 2)
}

@Test("Nothing appended means nothing read")
func noDeltaNoRows() throws {
    let url = try tempFile(line1)
    let first = try TranscriptScanner.scan(file: url, from: nil)
    #expect(try TranscriptScanner.scan(file: url, from: first.cursor).rows.isEmpty)
}

@Test("Truncation resets the cursor instead of reading garbage")
func truncationResets() throws {
    let url = try tempFile(line1 + line2)
    let first = try TranscriptScanner.scan(file: url, from: nil)
    try line3.write(to: url, atomically: true, encoding: .utf8)   // now shorter
    let second = try TranscriptScanner.scan(file: url, from: first.cursor)
    #expect(second.rows.count == 1)
    #expect(second.cursor.offset == second.cursor.size)
}

@Test("A malformed line is skipped, not fatal")
func skipsMalformedLines() throws {
    let url = try tempFile(line1 + "{ not json\n" + line2)
    #expect(try TranscriptScanner.scan(file: url, from: nil).rows.count == 2)
}

@Test("Rows with no usage block are ignored")
func ignoresRowsWithoutUsage() throws {
    let url = try tempFile(#"{"timestamp":"2026-08-10T12:00:00.000Z","type":"summary"}"# + "\n" + line1)
    #expect(try TranscriptScanner.scan(file: url, from: nil).rows.count == 1)
}

@Test("A partially written trailing line is left for the next scan, not lost")
func partialTrailingLineIsNotConsumed() throws {
    let url = try tempFile(line1)
    let first = try TranscriptScanner.scan(file: url, from: nil)
    #expect(first.rows.count == 1)

    // The writer is midway through the next record.
    let partial = String(line2.dropLast(20))
    let handle = try FileHandle(forWritingTo: url)
    try handle.seekToEnd()
    try handle.write(contentsOf: Data(partial.utf8))
    try handle.close()

    let second = try TranscriptScanner.scan(file: url, from: first.cursor)
    #expect(second.rows.isEmpty)
    #expect(second.cursor.offset == first.cursor.offset)

    // The writer finishes the record.
    let finish = try FileHandle(forWritingTo: url)
    try finish.seekToEnd()
    try finish.write(contentsOf: Data(line2.dropFirst(line2.count - 20).utf8))
    try finish.close()

    let third = try TranscriptScanner.scan(file: url, from: second.cursor)
    #expect(third.rows.count == 1)
    #expect(third.rows[0].tokens == 10)
}

@Test("A replaced file rescans from the start even when it is not shorter")
func replacedFileResets() throws {
    let url = try tempFile(line1 + line2)
    let first = try TranscriptScanner.scan(file: url, from: nil)
    #expect(first.rows.count == 2)

    // Same path, new inode, same length or longer.
    try FileManager.default.removeItem(at: url)
    try (line1 + line2 + line3).write(to: url, atomically: false, encoding: .utf8)

    let second = try TranscriptScanner.scan(file: url, from: first.cursor)
    #expect(second.rows.count == 3)
}
