import CoreNFC
import Testing

@testable import Nightlock

/// The label written to the sticker when pairing (D40).
@Suite("NFC label")
struct NFCLabelTests {
    @Test func isOnePlainTextRecordNotALink() throws {
        let message = try #require(NFCScanner.labelMessage())
        #expect(message.records.count == 1)
        let record = try #require(message.records.first)
        #expect(record.typeNameFormat == .nfcWellKnown)
        #expect(String(bytes: record.type, encoding: .utf8) == "T")  // text, not "U" (a URI)
        #expect(record.wellKnownTypeTextPayload().0 == "Nightlock")
    }
}
