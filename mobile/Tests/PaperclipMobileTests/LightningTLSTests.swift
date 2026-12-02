import XCTest
import Security
import CryptoKit
@testable import PaperclipMobile

private final class TrustSpace: URLProtectionSpace {
    let suppliedTrust: SecTrust?
    init(_ trust: SecTrust?) {
        suppliedTrust = trust
        super.init(host: "paperclip-test.invalid", port: 443, protocol: "https", realm: nil, authenticationMethod: NSURLAuthenticationMethodServerTrust)
    }
    required init?(coder: NSCoder) { fatalError("not used") }
    override var serverTrust: SecTrust? { suppliedTrust }
}
private final class ChallengeSender: NSObject, URLAuthenticationChallengeSender {
    func use(_ credential: URLCredential, for challenge: URLAuthenticationChallenge) {}
    func continueWithoutCredential(for challenge: URLAuthenticationChallenge) {}
    func cancel(_ challenge: URLAuthenticationChallenge) {}
}
final class LightningTLSTests: XCTestCase {
    func testVerificationGuidanceDistinguishesTLSHandshakeTrustAndDates() {
        let connection = LightningConnection()
        for (code, expected) in [(URLError.Code.secureConnectionFailed, "TLS negotiation"),
                                 (.serverCertificateUntrusted, "could not verify"), (.serverCertificateHasUnknownRoot, "could not verify"),
                                 (.serverCertificateHasBadDate, "validity period"), (.serverCertificateNotYetValid, "validity period"),
                                 (.clientCertificateRequired, "client certificate"), (.clientCertificateRejected, "client certificate")] {
            let message = connection.verificationFailure(URLError(code))
            XCTAssertTrue(message.contains(expected))
            XCTAssertFalse(message.contains("macaroon"))
        }
        XCTAssertEqual(connection.verificationFailure(LightningTLSFailure.pinMismatch), LightningTLSFailure.pinMismatch.localizedDescription)
    }
    func testAcceptsOpenSSLFingerprintOctetsAndRejectsMalformedPins() throws {
        var connection = LightningConnection()
        connection.implementation = .lnd
        connection.endpoint = "https://node.example.invalid"
        connection.credential = "abcd"
        let octets = Array(repeating: "Ab", count: 32)
        connection.certificateSHA256 = octets.joined(separator: ":") + ", " + octets.joined()
        XCTAssertNoThrow(try connection.validate())
        let hex = octets.joined()
        let invalidPins: [String] = [octets.dropLast().joined(separator: ":"), ":" + hex, hex + ":",
                                     "A:" + String(hex.dropFirst()), octets.joined(separator: "-"),
                                     Array(repeating: "０a", count: 32).joined(separator: ":")]
        for invalid in invalidPins {
            connection.certificateSHA256 = invalid
            XCTAssertThrowsError(try connection.validate())
        }
    }
    private func check(pin: String, trust: SecTrust?, expected: URLSession.AuthChallengeDisposition, failure: LightningTLSFailure?) {
        let delegate = NodeSessionDelegate(pin: pin, diagnostics: nil)
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        let task = session.dataTask(with: URL(string: "https://paperclip-test.invalid")!)
        let challenge = URLAuthenticationChallenge(protectionSpace: TrustSpace(trust), proposedCredential: nil,
            previousFailureCount: 0, failureResponse: nil, error: nil, sender: ChallengeSender())
        var called = false
        delegate.urlSession(session, task: task, didReceive: challenge) { disposition, credential in
            called = true
            XCTAssertEqual(disposition, expected)
            XCTAssertEqual(credential != nil, expected == .useCredential)
        }
        XCTAssertTrue(called)
        XCTAssertEqual(delegate.failure, failure)
    }
    func testPinnedCertificateRejectsMismatchWithoutTrustBypass() throws {
        let data = try Data(contentsOf: Bundle.module.url(forResource: "tls-test", withExtension: "cer", subdirectory: "Fixtures")!)
        let certificate = try XCTUnwrap(SecCertificateCreateWithData(nil, data as CFData))
        var trust: SecTrust?
        XCTAssertEqual(SecTrustCreateWithCertificates(certificate, SecPolicyCreateSSL(true, "paperclip-test.invalid" as CFString), &trust), errSecSuccess)
        let pin = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        check(pin: pin.uppercased(), trust: trust, expected: .useCredential, failure: nil)
        check(pin: String(repeating: "0", count: 64) + ", " + pin.uppercased(), trust: trust, expected: .useCredential, failure: nil)
        check(pin: String(repeating: "0", count: 64) + "," + String(repeating: "1", count: 64), trust: trust, expected: .cancelAuthenticationChallenge, failure: .pinMismatch)
        check(pin: String(repeating: "0", count: 64), trust: trust, expected: .cancelAuthenticationChallenge, failure: .pinMismatch)
        check(pin: pin, trust: nil, expected: .cancelAuthenticationChallenge, failure: .missingTrust)
        check(pin: "", trust: trust, expected: .performDefaultHandling, failure: nil)
    }
}
