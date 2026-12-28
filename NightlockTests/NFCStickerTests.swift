import CoreNFC
import Testing

@testable import Nightlock

/// What gets written onto a sticker (D41): one link record, read back as the same link.
@Suite("NFC sticker message")
struct NFCStickerTests {
    @Test(arguments: [StickerLink.bedtime, .focus(minutes: 120)])
    func isOneLinkRecord(_ link: StickerLink) throws {
        let message = try #require(NFCScanner.message(for: link))
        #expect(message.records.count == 1)
        let record = try #require(message.records.first)
        #expect(record.typeNameFormat == .nfcWellKnown)
        #expect(String(bytes: record.type, encoding: .utf8) == "U")  // a URI record
        let url = try #require(record.wellKnownTypeURIPayload())
        #expect(StickerLink(url: url) == link)
        // Fits NTAG213, the smallest common sticker (144 bytes, about 137 usable).
        #expect(message.length < 120)
    }
}
