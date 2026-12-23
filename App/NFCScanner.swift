@preconcurrency import CoreNFC

/// Reads the hardware UID of an NFC sticker (NTAG213/215/216, MIFARE, ISO15693…).
/// No need to write anything to the tag: the UID is unique per sticker.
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

    /// Shows the system scan sheet and returns the tag UID as a hex string.
    func scan(message: String) async throws -> String {
        guard NFCTagReaderSession.readingAvailable else { throw ScanError.unavailable }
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
        session.connect(to: tag) { error in
            let (result, message): (Result<String, Error>, String) =
                if let error { (.failure(error), "Couldn't read the tag. Try again.") } else { read }
            Task { @MainActor in self.finish(result, close: message) }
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
