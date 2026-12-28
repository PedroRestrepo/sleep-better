@preconcurrency import CoreNFC

/// Reads the hardware UID of an NFC sticker (NTAG213/215/216, MIFARE, ISO15693…); the UID is
/// unique per sticker, so that's what identifies it. When pairing it also writes a plain-text
/// "Nightlock" label over whatever the sticker held (D40): iOS reads stickers by itself when
/// no app is scanning, and a leftover web link made it offer to open a website.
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

    private var session: NFCTagReaderSession?
    private var continuation: CheckedContinuation<String, Error>?
    /// Set per scan, read on Core NFC's queue (only while a scan runs, so no race).
    nonisolated(unsafe) private var writesLabel = false

    /// Shows the system scan sheet and returns the tag UID as a hex string. With `writeLabel`
    /// it also replaces the sticker's contents with the Nightlock label (skipped, without an
    /// error, if the sticker is read-only).
    func scan(message: String, writeLabel: Bool = false) async throws -> String {
        guard NFCTagReaderSession.readingAvailable else { throw ScanError.unavailable }
        writesLabel = writeLabel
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
    private func finish(_ result: Result<String, Error>, close: String? = nil) {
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
        let result: Result<String, Error> = .failure(cancelled ? ScanError.cancelled : error)
        Task { @MainActor in self.finish(result) }
    }

    nonisolated func tagReaderSession(_ session: NFCTagReaderSession, didDetect tags: [NFCTag]) {
        guard let tag = tags.first else { return }
        let read = Self.uid(of: tag)  // the UID is known on detection; connecting confirms the tag
        let write = writesLabel
        let box = NFCBox(tag)
        session.connect(to: tag) { error in
            let tag = box.value
            let report: @Sendable (Result<String, Error>, String) -> Void = { result, message in
                Task { @MainActor in self.finish(result, close: message) }
            }
            if let error {
                report(.failure(error), "Couldn't read the tag. Try again.")
                return
            }
            guard write, case .success = read.0, let ndef = Self.ndefTag(tag) else {
                report(read.0, read.1)
                return
            }
            Self.writeLabel(to: ndef) { report(read.0, read.1) }
        }
    }

    /// The plain-text record written when pairing. Text, not a URL: iOS only shows its
    /// "open this link" banner for links, so a text label makes stray taps silent.
    nonisolated static func labelMessage() -> NFCNDEFMessage? {
        guard
            let record = NFCNDEFPayload.wellKnownTypeTextPayload(string: "Nightlock", locale: Locale(identifier: "en"))
        else { return nil }
        return NFCNDEFMessage(records: [record])
    }

    /// Writes `labelMessage()` if the sticker is writable and big enough; calls `done` either way.
    private nonisolated static func writeLabel(to tag: any NFCNDEFTag, then done: @escaping @Sendable () -> Void) {
        guard let message = labelMessage() else { return done() }
        let box = NFCBox((tag, message))
        tag.queryNDEFStatus { status, capacity, error in
            let (tag, message) = box.value
            guard error == nil, status == .readWrite, capacity >= message.length else { return done() }
            tag.writeNDEF(message) { _ in done() }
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
