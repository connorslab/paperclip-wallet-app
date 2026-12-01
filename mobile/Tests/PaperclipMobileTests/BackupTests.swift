import XCTest
@testable import PaperclipMobile

final class BackupTests: XCTestCase {
    func testPortableSchemaAndCryptoFixture() throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "backup-archive-v1", withExtension: "json", subdirectory: "Fixtures"))
        let fixture = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let original = try XCTUnwrap(fixture["archive"] as? [String: Any])
        let expected = try JSONDecoder().decode(RecoveryArchive.self, from: JSONSerialization.data(withJSONObject: original))
        let key = try XCTUnwrap(fixture["publicTestKey"] as? String)
        let encrypted = try XCTUnwrap(Data(base64Encoded: try XCTUnwrap(fixture["encrypted"] as? String)))
        XCTAssertEqual(try EncryptedBackup.open(encrypted, recoveryKey: key), expected)
        for invalid in try XCTUnwrap(fixture["invalid"] as? [[String: Any]]) {
            var modified = original
            if let replacements = invalid["replace"] as? [String: Any] { modified.merge(replacements) { _, new in new } }
            if let missing = invalid["remove"] as? String { modified.removeValue(forKey: missing) }
            let bytes = try JSONSerialization.data(withJSONObject: modified)
            XCTAssertThrowsError(try JSONDecoder().decode(RecoveryArchive.self, from: bytes), invalid["name"] as? String ?? "fixture")
        }
        // Version 1 writers can omit optional seed words; do not reject old files.
        var old = original; old.removeValue(forKey: "seedPhrase")
        XCTAssertEqual(try JSONDecoder().decode(RecoveryArchive.self, from: JSONSerialization.data(withJSONObject: old)), expected)
    }
    func testPortableRecordsRejectUnknownFieldsMalformedReferencesAndCredentialURLs() throws {
        let owner = String(repeating: "a", count: 64)
        let valid: [String: Any] = ["kind": "bridge_send", "paymentHash": owner,
            "bridgeStatusToken": String(repeating: "b", count: 32), "nodeImplementation": "cln", "nodeEndpoint": "https://node.example:456/"]
        func decode(_ record: [String: Any], metadata: [String: Any] = [:]) throws -> AppPaymentRecovery {
            var envelope: [String: Any] = ["version": 1, "owner": owner, "records": [record]]
            envelope.merge(metadata) { _, new in new }
            return try JSONDecoder().decode(AppPaymentRecovery.self, from: JSONSerialization.data(withJSONObject: envelope))
        }
        XCTAssertEqual(try decode(valid).records.first?.kind, .bridgeSend)
        XCTAssertThrowsError(try decode(valid, metadata: ["extra": true]))
        for fields: [String: Any] in [["preimage": owner], ["nodeEndpoint": "https://user:pass@host"],
                ["nodeEndpoint": "https://node.example/path"], ["nodeEndpoint": "https://node.example/?token=value"],
                ["bridgeStatusToken": String(repeating: "B", count: 32)], ["kind": "node_payment"],
                ["attemptID": "long reference"], ["paymentHash": "123"]] {
            XCTAssertThrowsError(try decode(valid.merging(fields) { _, new in new }))
        }
        XCTAssertEqual(try decode(["kind": "wallet_warning"]).records.count, 1)
        XCTAssertThrowsError(try decode(["kind": "node_payment"]))
    }
    func testOnlyTerminalEvidenceForTheOriginalLegResolvesRecoveredPayments() {
        var evidence = RecoveredPaymentEvidence()
        evidence.node = .succeeded
        XCTAssertEqual(evidence.outcome(for: .nodePayment), .succeeded)
        XCTAssertNil(evidence.outcome(for: .bridgeSend))
        XCTAssertNil(evidence.outcome(for: .bridgeReceive))
        evidence.bridgeFailed = true
        XCTAssertNil(evidence.outcome(for: .bridgeSend))
        evidence.node = .failed
        XCTAssertEqual(evidence.outcome(for: .bridgeSend), .failed)
        XCTAssertNil(evidence.outcome(for: .bridgeReceive))
        evidence.verifiedBridgeSettlement = true
        XCTAssertEqual(evidence.outcome(for: .bridgeSend), .succeeded)
        XCTAssertNil(evidence.outcome(for: .bridgeReceive))
        evidence.received = .succeeded
        XCTAssertEqual(evidence.outcome(for: .bridgeReceive), .succeeded)
    }

    func testRestoredOutgoingGuardsIndirectLightningRequests() {
        let reference = AppPaymentReference(kind: .bridgeSend, paymentHash: String(repeating: "a", count: 64))
        for input in ["lightning:lnurl1test", "LnURLp://node.example", "name@example.org", "LNO1test",
                      "bitcoin:address?req-lno=test", "bitcoin:?lightning=lnbc", "bitcoin:address?%6Cightning=test"] {
            XCTAssertTrue(AppPaymentRecovery.blocksWalletSend([reference], destination: input, onchain: false))
        }
        XCTAssertFalse(AppPaymentRecovery.blocksWalletSend([reference], destination: "tark1address", onchain: false))
        XCTAssertFalse(AppPaymentRecovery.blocksWalletSend([reference], destination: "bitcoin:address?amount=1&label=coffee", onchain: false))
        XCTAssertFalse(AppPaymentRecovery.blocksWalletSend([reference], destination: "bitcoin:address?lightning=test", onchain: true))
        XCTAssertFalse(AppPaymentRecovery.blocksWalletSend([AppPaymentReference(kind: .bridgeReceive)], destination: "lno1test", onchain: false))
        XCTAssertTrue(AppPaymentRecovery.blocksWalletSend([AppPaymentReference(kind: .walletWarning)], destination: "address", onchain: true))
    }
    func testExportCannotExceedImportLimit() throws {
        // Preserve the device allocation guard as well as the wire limit.
        let large = RecoveryArchive(network: "xbt-regtest", walletID: "fixture", createdAt: Date(),
            seed: Data(repeating: 7, count: 64), recoveryState: Data(repeating: 0, count: EncryptedBackup.maximumBytes * 3 / 4))
        XCTAssertThrowsError(try EncryptedBackup.seal(large, recoveryKey: EncryptedBackup.generateRecoveryKey())) {
            guard case BackupError.tooLarge = $0 else { return XCTFail("Wrong size failure") }
        }
    }
    func archive() -> RecoveryArchive {
        .init(network: "xbt-regtest", walletID: "test-only", createdAt: Date(timeIntervalSince1970: 123),
              seed: Data(repeating: 7, count: 64), recoveryState: Data("pending rounds and VTXO ancestry fixture".utf8))
    }
    func testFullRecoveryRoundTripAndRandomNonces() throws {
        XCTAssertEqual(archive().version, 2, "Old readers must reject archives containing durable send protection")
        let key = EncryptedBackup.generateRecoveryKey()
        let first = try EncryptedBackup.seal(archive(), recoveryKey: key)
        let second = try EncryptedBackup.seal(archive(), recoveryKey: key)
        XCTAssertNotEqual(first, second)
        XCTAssertEqual(try EncryptedBackup.open(first, recoveryKey: key), archive())
        XCTAssertNil(first.range(of: Data("pending rounds".utf8)))
    }
    func testWrongKeyTamperingAndTruncationFailClosed() throws {
        let key = EncryptedBackup.generateRecoveryKey()
        let sealed = try EncryptedBackup.seal(archive(), recoveryKey: key)
        XCTAssertThrowsError(try EncryptedBackup.open(sealed, recoveryKey: EncryptedBackup.generateRecoveryKey()))
        var tampered = sealed; tampered[tampered.count - 1] ^= 1
        XCTAssertThrowsError(try EncryptedBackup.open(tampered, recoveryKey: key))
        XCTAssertThrowsError(try EncryptedBackup.open(sealed.prefix(20), recoveryKey: key))
        tampered = sealed; tampered[0] ^= 1
        XCTAssertThrowsError(try EncryptedBackup.open(tampered, recoveryKey: key))
    }
    func testSeedOnlyBackupIsRejected() {
        let incomplete = RecoveryArchive(network: "xbt-mainnet", walletID: "test", createdAt: Date(),
            seed: Data(repeating: 0, count: 64), recoveryState: Data())
        XCTAssertThrowsError(try EncryptedBackup.seal(incomplete, recoveryKey: EncryptedBackup.generateRecoveryKey()))
        XCTAssertThrowsError(try EncryptedBackup.open(Data(), recoveryKey: "password"))
    }
}
