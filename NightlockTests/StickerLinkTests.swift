import Foundation
import Testing

@testable import Nightlock

/// The links written on stickers (D41).
@Suite("Sticker links")
struct StickerLinkTests {
    @Test(arguments: [StickerLink.bedtime, .focus(minutes: 30), .focus(minutes: 120), .focus(minutes: 240)])
    func roundTrips(_ link: StickerLink) {
        #expect(StickerLink(url: link.url) == link)
    }

    @Test func linksAreShortAndOnOurSite() {
        #expect(StickerLink.bedtime.url.absoluteString == "https://pedrorestrepo.github.io/nightlock/tag?do=bed")
        #expect(
            StickerLink.focus(minutes: 120).url.absoluteString
                == "https://pedrorestrepo.github.io/nightlock/tag?do=focus&min=120")
        // NTAG213, the smallest common sticker, holds about 130 bytes of NDEF.
        #expect(StickerLink.focus(minutes: 240).url.absoluteString.utf8.count < 100)
    }

    @Test func acceptsTheTrailingSlashAndNoQuery() throws {
        let slash = try #require(URL(string: "https://pedrorestrepo.github.io/nightlock/tag/?do=bed"))
        #expect(StickerLink(url: slash) == .bedtime)
        let bare = try #require(URL(string: "https://PedroRestrepo.github.io/nightlock/tag"))
        #expect(StickerLink(url: bare) == .bedtime)
    }

    @Test(arguments: [
        "https://example.com/nightlock/tag?do=bed",  // someone else's site
        "http://pedrorestrepo.github.io/nightlock/tag?do=bed",  // not https
        "https://pedrorestrepo.github.io/other?do=bed",  // another page
        "https://pedrorestrepo.github.io/nightlock/tag?do=unlock",  // links never unlock
        "https://pedrorestrepo.github.io/nightlock/tag?do=focus",  // no length
        "https://pedrorestrepo.github.io/nightlock/tag?do=focus&min=5",  // too short
        "https://pedrorestrepo.github.io/nightlock/tag?do=focus&min=10000",  // too long
    ])
    func rejects(_ string: String) throws {
        let url = try #require(URL(string: string))
        #expect(StickerLink(url: url) == nil)
    }
}
