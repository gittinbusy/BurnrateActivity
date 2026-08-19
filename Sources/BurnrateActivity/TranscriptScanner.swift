import Foundation

/// A scan failure, deliberately carrying no path and no underlying error.
///
/// FileManager and FileHandle throw NSErrors embedding NSFilePath and NSURL.
/// These files are the user's private conversations, so the failure must be
/// describable without naming which one failed — enforced by the type rather
/// than by discipline at each call site.
public enum ScanError: Error, Equatable, Sendable {
    case missing
    case unreadable
    case attributesUnavailable
}

/// Where a previous scan of a file stopped.
public struct FileCursor: Codable, Sendable, Equatable {
    public let inode: UInt64
    public let size: UInt64
    public let offset: UInt64

    public init(inode: UInt64, size: UInt64, offset: UInt64) {
        self.inode = inode; self.size = size; self.offset = offset
    }
}

public struct TranscriptRow: Sendable, Equatable {
    public let timestamp: Date
    public let tokens: Int

    public init(timestamp: Date, tokens: Int) {
        self.timestamp = timestamp
        self.tokens = tokens
    }
}

/// Reads transcript JSONL incrementally.
///
/// The measured corpus is 234 files and 163 MB. Re-reading it on every refresh
/// would keep a core busy permanently, so only bytes past the cursor are read.
public enum TranscriptScanner {

    private struct Line: Decodable {
        struct Message: Decodable {
            struct Usage: Decodable {
                let input_tokens: Int?
                let output_tokens: Int?
                let cache_read_input_tokens: Int?
                let cache_creation_input_tokens: Int?
            }
            let usage: Usage?
        }
        let timestamp: String?
        let message: Message?
    }

    public static func scan(file: URL, from cursor: FileCursor?) throws -> (rows: [TranscriptRow], cursor: FileCursor) {
        let attrs: [FileAttributeKey: Any]
        do {
            attrs = try FileManager.default.attributesOfItem(atPath: file.path)
        } catch {
            throw FileManager.default.fileExists(atPath: file.path)
                ? ScanError.attributesUnavailable
                : ScanError.missing
        }
        let inode = (attrs[.systemFileNumber] as? NSNumber)?.uint64Value ?? 0
        let size = (attrs[.size] as? NSNumber)?.uint64Value ?? 0

        // A new inode means the file was replaced; a smaller size means it was
        // truncated. Either way the old offset points at nothing meaningful.
        var start: UInt64 = 0
        if let cursor, cursor.inode == inode, cursor.offset <= size {
            start = cursor.offset
        }

        guard start < size else {
            return ([], FileCursor(inode: inode, size: size, offset: size))
        }

        let handle: FileHandle
        do {
            handle = try FileHandle(forReadingFrom: file)
        } catch {
            throw ScanError.unreadable
        }
        defer { try? handle.close() }

        do {
            try handle.seek(toOffset: start)
        } catch {
            throw ScanError.unreadable
        }

        let data: Data
        do {
            data = try handle.readToEnd() ?? Data()
        } catch {
            throw ScanError.unreadable
        }

        // Only whole lines are safe to consume. These transcripts are written live, so
        // the tail of a read is often a record the writer has not finished flushing.
        // Advancing past it would lose that row permanently — the cursor never revisits
        // a byte it has passed. Deriving the offset from bytes actually consumed also
        // makes the pre-read size snapshot irrelevant, so a file that grows mid-read
        // cannot be double counted.
        guard let lastNewline = data.lastIndex(of: UInt8(ascii: "\n")) else {
            return ([], FileCursor(inode: inode, size: size, offset: start))
        }
        let completeCount = data.distance(from: data.startIndex, to: lastNewline) + 1
        let complete = data.prefix(completeCount)
        let consumed = start + UInt64(completeCount)

        let decoder = JSONDecoder()
        let timestampParser = ISO8601Parser()
        var rows: [TranscriptRow] = []
        for slice in complete.split(separator: UInt8(ascii: "\n")) {
            guard !slice.isEmpty,
                  let line = try? decoder.decode(Line.self, from: Data(slice)),
                  let usage = line.message?.usage,
                  let stamp = line.timestamp.flatMap(timestampParser.parse)
            else { continue }

            let tokens = (usage.input_tokens ?? 0) + (usage.output_tokens ?? 0)
                + (usage.cache_read_input_tokens ?? 0)
                + (usage.cache_creation_input_tokens ?? 0)
            rows.append(TranscriptRow(timestamp: stamp, tokens: tokens))
        }

        return (rows, FileCursor(inode: inode, size: size, offset: consumed))
    }
}
