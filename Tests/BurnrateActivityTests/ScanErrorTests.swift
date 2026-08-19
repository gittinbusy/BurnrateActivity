import Testing
import Foundation
@testable import BurnrateActivity

@Test("Scanning a missing file throws a path-free domain error")
func missingFileIsDomainError() {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("definitely-absent-\(UUID().uuidString).jsonl")
    do {
        _ = try TranscriptScanner.scan(file: url, from: nil)
        Issue.record("expected a throw")
    } catch let error as ScanError {
        #expect(error == .missing)
        // The whole point: no describable form may carry the path.
        #expect(!"\(error)".contains("definitely-absent"))
        #expect(!String(reflecting: error).contains("definitely-absent"))
        #expect(!error.localizedDescription.contains("definitely-absent"))
    } catch {
        Issue.record("expected ScanError, got \(type(of: error))")
    }
}

@Test("Scan errors are Equatable and Sendable")
func scanErrorConformances() {
    #expect(ScanError.missing == ScanError.missing)
    #expect(ScanError.missing != ScanError.unreadable)
    let _: any Error & Sendable = ScanError.unreadable
}

@Test("No ScanError case can carry a path")
func casesCarryNothing() {
    // Each case is a bare enum case; interpolating any of them yields a fixed
    // label with no dynamic content.
    for error in [ScanError.missing, .unreadable, .attributesUnavailable] {
        #expect(!"\(error)".contains("/"))
    }
}
