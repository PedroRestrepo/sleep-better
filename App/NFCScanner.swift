@preconcurrency import CoreNFC

/// Reads the hardware UID of an NFC sticker (NTAG213/215/216, MIFARE, ISO15693…); the UID is
/// unique per sticker, so that's what identifies it. It can also write a `StickerLink` onto the
/// sticker (D41), replacing whatever it held: iOS reads stickers by itself when no app is
/// scanning, and offers "Open in Nightlock" for our link.
/// Main-actor isolated: the app calls it from the UI; Core NFC calls the delegate methods on its
/// own queue, so those are `nonisolated` and hop back to the main actor to finish.
@MainActor
final class NFCScanner: NSObject, NFCTagReaderSessionDelegate {
    enum ScanError: LocalizedError {
        case unavailable, unsupportedTag, cancelled
        var errorDescription: String? {
            switch self {
            case .unavailable: return "This device can't read NFC tags."
            case .unsupportedTag: return "That tag type isn't supported."
            case .cancelled: return nil
            }
        }
    }

    /// A scan's result: the sticker's UID, and whether the requested link was written.
    struct Scan: Sendable {
        let uid: String
        let wrote: Bool
    }

    private var session: NFCTagReaderSession?
    private var continuation: CheckedContinuation<Scan, Error>?
    /// Set per scan, read on Core NFC's queue (only while a scan runs, so no race).
    nonisolated(unsafe) private var linkToWrite: StickerLink?

    /// Shows the system scan sheet and returns the tag UID as a hex string.
    func scan(message: String) async throws -> String {
        try await scan(message: message, writing: nil).uid
    }

    /// Reads the UID and, with `link`, writes it onto the sticker. A read-only or too-small
    /// sticker still reads fine; `wrote` is then false.
    func scan(message: String, writing link: StickerLink?) async throws -> Scan {
        guard NFCTagReaderSession.readingAvailable else { throw ScanError.unavailable }
        linkToWrite = link
        return try await withCheckedThrowingContinuation { cont in
            continuation = cont
            session = NFCTagReaderSession(pollingOption: [.iso14443, .iso15693], delegate: self, queue: nil)
            session?.alertMessage = message
            session?.begin()
        }
    }

    /// Delivers the first result and closes the scan sheet. Later calls are ignored (closing the
    /// session triggers the invalidation callback, which reports again).
    /// - Parameter close: the message to close the sheet with; nil when it's already closed.
    private func finish(_ result: Result<Scan, Error>, close: String? = nil) {
        guard let continuation else { return }
        self.continuation = nil
        continuation.resume(with: result)
        if let close {
            if case .success = result {
                session?.alertMessage = close
                session?.invalidate()
            } else {
                session?.invalidate(errorMessage: close)
            }
        }
        session = nil
    }

    // MARK: NFCTagReaderSessionDelegate

    nonisolated func tagReaderSessionDidBecomeActive(_ session: NFCTagReaderSession) {}

    nonisolated func tagReaderSession(_ session: NFCTagReaderSession, didInvalidateWithError error: Error) {
        let code = (error as? NFCReaderError)?.code
        let cancelled =
            code == .readerSessionInvalidationErrorUserCanceled || code == .readerSessionInvalidationErrorSessionTimeout
        let result: Result<Scan, Error> = .failure(cancelled ? ScanError.cancelled : error)
        Task { @MainActor in self.finish(result) }
    }

    nonisolated func tagReaderSession(_ session: NFCTagReaderSession, didDetect tags: [NFCTag]) {
        guard let tag = tags.first else { return }
        let read = Self.uid(of: tag)  // the UID is known on detection; connecting confirms the tag
        let link = linkToWrite
        let box = NFCBox(tag)
        session.connect(to: tag) { error in
            let tag = box.value
            let report: @Sendable (Result<Scan, Error>, String) -> Void = { result, message in
                Task { @MainActor in self.finish(result, close: message) }
            }
            if let error {
                report(.failure(error), "Couldn't read the tag. Try again.")
                return
            }
            guard case .success(let uid) = read.0 else { return report(.failure(ScanError.unsupportedTag), read.1) }
            guard let link, let ndef = Self.ndefTag(tag), let message = Self.message(for: link) else {
                return report(.success(Scan(uid: uid, wrote: false)), read.1)
            }
            Self.write(message, to: ndef) { wrote in
                report(.success(Scan(uid: uid, wrote: wrote)), wrote ? Self.doneMessage(for: link) : read.1)
            }
        }
    }

    /// What the scan sheet says as it closes after writing `link` (the only confirmation shown).
    nonisolated static func doneMessage(for link: StickerLink) -> String {
        switch link {
        case .bedtime: "Paired ✓"
        case .focus: "Focus sticker ready ✓"
        }
    }

    /// The NDEF message for a sticker link: one URI record.
    nonisolated static func message(for link: StickerLink) -> NFCNDEFMessage? {
        guard let record = NFCNDEFPayload.wellKnownTypeURIPayload(url: link.url) else { return nil }
        return NFCNDEFMessage(records: [record])
    }

    /// Writes `message` if the sticker is writable and big enough; reports whether it did.
    private nonisolated static func write(
        _ message: NFCNDEFMessage, to tag: any NFCNDEFTag, then done: @escaping @Sendable (Bool) -> Void
    ) {
        let box = NFCBox((tag, message))
        tag.queryNDEFStatus { status, capacity, error in
            let (tag, message) = box.value
            guard error == nil, status == .readWrite, capacity >= message.length else { return done(false) }
            tag.writeNDEF(message) { error in done(error == nil) }
        }
    }

    private nonisolated static func ndefTag(_ tag: NFCTag) -> (any NFCNDEFTag)? {
        switch tag {
        case .miFare(let t): t
        case .iso7816(let t): t
        case .iso15693(let t): t
        case .feliCa(let t): t
        @unknown default: nil
        }
    }

    /// The tag's UID as hex, and the message to close the sheet with.
    private nonisolated static func uid(of tag: NFCTag) -> (Result<String, Error>, String) {
        let uid: Data?
        switch tag {
        case .miFare(let t): uid = t.identifier
        case .iso7816(let t): uid = t.identifier
        case .iso15693(let t): uid = t.identifier
        case .feliCa(let t): uid = t.currentIDm
        @unknown default: uid = nil
        }
        guard let uid else { return (.failure(ScanError.unsupportedTag), "Unsupported tag.") }
        return (.success(uid.map { String(format: "%02X", $0) }.joined()), "Got it ✓")
    }
}

/// Carries Core NFC objects into its completion handlers. Core NFC isn't annotated for
/// Swift concurrency, but it calls every handler of one session on the same queue, one at a
/// time, so handing these objects from one handler to the next is safe.
private struct NFCBox<Value>: @unchecked Sendable {
    let value: Value
    init(_ value: Value) { self.value = value }
}
