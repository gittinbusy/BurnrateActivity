import Foundation

/// Parses the ISO 8601 timestamps this project encounters, with or without
/// fractional seconds.
///
/// Holds its formatters rather than rebuilding them per parse. Constructing an
/// ISO8601DateFormatter is expensive relative to a single parse, and the
/// transcript scanner parses one timestamp per row across a corpus measured in
/// hundreds of megabytes.
public struct ISO8601Parser {
    private let withFraction: ISO8601DateFormatter
    private let plain: ISO8601DateFormatter

    public init() {
        withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
    }

    public func parse(_ s: String) -> Date? {
        withFraction.date(from: s) ?? plain.date(from: s)
    }
}
