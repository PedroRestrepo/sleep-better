import CoreNFC

/// Reads the hardware UID of an NFC sticker (NTAG213/215/216, MIFARE, ISO15693…).
/// No need to write anything to the tag: the UID is unique per sticker.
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

    private func finish(_ result: Result<String, Error>) {
        continuation?.resume(with: result)
        continuation = nil
        session = nil
    }

    // MARK: NFCTagReaderSessionDelegate

    func tagReaderSessionDidBecomeActive(_ session: NFCTagReaderSession) {}

    func tagReaderSession(_ session: NFCTagReaderSession, didInvalidateWithError error: Error) {
        guard continuation != nil else { return }
        let code = (error as? NFCReaderError)?.code
        if code == .readerSessionInvalidationErrorUserCanceled || code == .readerSessionInvalidationErrorSessionTimeout
        {
            finish(.failure(ScanError.cancelled))
        } else {
            finish(.failure(error))
        }
    }

    func tagReaderSession(_ session: NFCTagReaderSession, didDetect tags: [NFCTag]) {
        guard let tag = tags.first else { return }
        session.connect(to: tag) { [weak self] error in
            guard let self else { return }
            if let error {
                session.invalidate(errorMessage: "Couldn't read the tag. Try again.")
                self.finish(.failure(error))
                return
            }
            let uid: Data?
            switch tag {
            case .miFare(let t): uid = t.identifier
            case .iso7816(let t): uid = t.identifier
            case .iso15693(let t): uid = t.identifier
            case .feliCa(let t): uid = t.currentIDm
            @unknown default: uid = nil
            }
            guard let uid else {
                session.invalidate(errorMessage: "Unsupported tag.")
                self.finish(.failure(ScanError.unsupportedTag))
                return
            }
            session.alertMessage = "Got it ✓"
            session.invalidate()
            self.finish(.success(uid.map { String(format: "%02X", $0) }.joined()))
        }
    }
}
