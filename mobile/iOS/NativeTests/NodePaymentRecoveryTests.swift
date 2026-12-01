import XCTest
import PaperclipMobile

/// The native test host has a separate Keychain access group and no funded wallet.
final class NodePaymentRecoveryTests: XCTestCase {
    func testBridgeFailureRetainsPortableReceiveUntilOriginalNodeHasFinalReceipt() throws {
        // Public BIP321 parser example. Only journal classification is exercised.
        let invoice = try BridgeInvoice("lnbc20m1pvjluezsp5zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zygshp58yjmdan79s6qqdhdzgynm4zwqd5d7xmw5fk98klysy043l2ahrqspp5qqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqypqfp4qrp33g0q5c5txsp9arysrx4k6zdkfs4nce4xj0gdcccefvpysxf3q9qrsgq9vlvyj8cqvq6ggvpwd53jncp9nwc47xlrsnenq2zp70fq83qlgesn4u3uyf4tesfkkwwfg3qs54qe426hp3tz7z6sweqdjg05axsrjqp9yrrwc")
        let wire: [String: Any] = ["hold_invoice": invoice.text, "hash": invoice.hash, "sat": 1,
            "pay_sat": 1, "rate": 1, "spread": 0, "expires_at": 1, "token": String(repeating: "a", count: 32)]
        let quote = try JSONDecoder().decode(BridgeQuote.self, from: JSONSerialization.data(withJSONObject: wire))
        var record = BridgeReceiveRecord(target: invoice, nodeEndpoint: "https://node.example", implementation: .cln, created: Date(), quote: quote)
        for state in ["expired", "failed", "aborted"] {
            record.bridgeState = state
            XCTAssertTrue(record.finished)
            XCTAssertTrue(record.needsRecovery)
        }
        record.nodeState = "paid"; XCTAssertFalse(record.needsRecovery)
        record.nodeState = "ended"; XCTAssertFalse(record.needsRecovery)
    }

    private let pendingKey = "lightning-pending-v1"
    private let connectionKey = "lightning-connection-v1"
    private func connection() -> LightningConnection {
        var c = LightningConnection(); c.implementation = .lnd
        c.endpoint = "https://127.0.0.1:1"; c.credential = "aabb"
        return c
    }
    private func prepare() throws {
        guard try WalletKeychain.read(pendingKey) == nil, try WalletKeychain.read(connectionKey) == nil else {
            throw XCTSkip("Existing native-test records were preserved")
        }
        try WalletKeychain.save(JSONEncoder().encode(connection()), account: connectionKey)
    }
    private func clean() {
        try? WalletKeychain.delete(pendingKey); try? WalletKeychain.delete(connectionKey)
    }
    private func legacy(_ byte: String = "12") throws -> Data {
        try JSONSerialization.data(withJSONObject: ["invoice":"synthetic-invoice", "hash":String(repeating: byte, count: 32)])
    }
    @MainActor func testLegacyReviewDoesNotClearOrSubmitAndMismatchDoesNotQuery() async throws {
        try prepare(); defer { clean() }
        try WalletKeychain.save(legacy(), account: pendingKey)
        let monitor = LightningPaymentMonitor(); monitor.load()
        let original = try XCTUnwrap(monitor.pending)
        // A requestStarted event would mean the policy boundary was crossed.
        let node = try LightningNode(connection: connection(), diagnostics: { event in
            if case .requestStarted = event { XCTFail("An unbound or mismatched record contacted a node") }
        })
        monitor.useNode(node, connection: connection())
        await monitor.checkNow()
        XCTAssertTrue(monitor.pending?.needsNodeReview == true)
        XCTAssertNil(monitor.lastChecked); XCTAssertFalse(monitor.missingOnNode)
        try monitor.assignOriginalNode(original, connection: connection())
        XCTAssertEqual(monitor.pending?.hash, original.hash)
        XCTAssertFalse(monitor.pending?.needsNodeReview ?? true)
        XCTAssertThrowsError(try monitor.clearMissingAttempt(hash: original.hash))
        var different = connection(); different.endpoint = "https://127.0.0.1:2"
        try WalletKeychain.save(JSONEncoder().encode(different), account: connectionKey)
        await monitor.checkNow()
        XCTAssertNotNil(monitor.pending); XCTAssertNil(monitor.lastChecked)
        XCTAssertFalse(monitor.missingOnNode)
        XCTAssertTrue(monitor.status.contains("original node"))
    }
    @MainActor func testStaleReviewCannotOverwriteChangedStoredAttempt() throws {
        try prepare(); defer { clean() }
        try WalletKeychain.save(legacy(), account: pendingKey)
        let monitor = LightningPaymentMonitor(); monitor.load()
        monitor.useNode(try LightningNode(connection: connection()), connection: connection())
        let reviewed = try XCTUnwrap(monitor.pending)
        let changed = try legacy("34")
        try WalletKeychain.save(changed, account: pendingKey)
        XCTAssertThrowsError(try monitor.assignOriginalNode(reviewed, connection: connection()))
        XCTAssertEqual(try WalletKeychain.read(pendingKey), changed)
    }
    @MainActor func testLateTerminalResponseCannotClearReplacedRecord() throws {
        try prepare(); defer { clean() }
        let original = PendingNodePayment(invoice: "synthetic-invoice", hash: String(repeating: "12", count: 32), connection: connection())
        try WalletKeychain.save(JSONEncoder().encode(original), account: pendingKey)
        let monitor = LightningPaymentMonitor(); monitor.load()
        // Even the same hash is insufficient when another recovery field changed.
        let replacement = PendingNodePayment(invoice: "changed-invoice", hash: original.hash, connection: connection())
        let changed = try JSONEncoder().encode(replacement)
        try WalletKeychain.save(changed, account: pendingKey)
        let response = try JSONSerialization.data(withJSONObject: ["payment_hash": original.hash, "status": "SUCCEEDED"])
        XCTAssertThrowsError(try monitor.submissionResult(response, hash: original.hash, implementation: .lnd))
        XCTAssertEqual(try WalletKeychain.read(pendingKey), changed)
        XCTAssertEqual(monitor.pending, original)
        XCTAssertTrue(monitor.completedHash.isEmpty)
    }
    @MainActor func testNewAttemptCannotOverwriteRecordAddedSinceLoad() throws {
        try prepare(); defer { clean() }
        let monitor = LightningPaymentMonitor(); monitor.load()
        let changed = try legacy()
        try WalletKeychain.save(changed, account: pendingKey)
        let attempt = PendingNodePayment(invoice: "new-invoice", hash: String(repeating: "34", count: 32), connection: connection())
        XCTAssertThrowsError(try monitor.record(attempt))
        XCTAssertEqual(try WalletKeychain.read(pendingKey), changed)
    }
    @MainActor func testUnchangedTerminalResponseStillClearsOriginalAttempt() throws {
        try prepare(); defer { clean() }
        let original = PendingNodePayment(invoice: "synthetic-invoice", hash: String(repeating: "12", count: 32), connection: connection())
        try WalletKeychain.save(JSONEncoder().encode(original), account: pendingKey)
        let monitor = LightningPaymentMonitor(); monitor.load()
        let response = try JSONSerialization.data(withJSONObject: ["payment_hash": original.hash, "status": "SUCCEEDED"])
        try monitor.submissionResult(response, hash: original.hash, implementation: .lnd)
        XCTAssertNil(monitor.pending)
        XCTAssertEqual(monitor.completedHash, original.hash)
        XCTAssertEqual(try WalletKeychain.read(pendingKey), Data())
    }
    @MainActor func testChangedDurableRecordPreventsStatusRequest() async throws {
        try prepare(); defer { clean() }
        let original = PendingNodePayment(invoice: "synthetic-invoice", hash: String(repeating: "12", count: 32), connection: connection())
        try WalletKeychain.save(JSONEncoder().encode(original), account: pendingKey)
        let monitor = LightningPaymentMonitor(); monitor.load()
        monitor.useNode(try LightningNode(connection: connection(), diagnostics: { event in
            if case .requestStarted = event { XCTFail("Stale cached recovery must not query a node") }
        }), connection: connection())
        let changed = try legacy("34")
        try WalletKeychain.save(changed, account: pendingKey)
        await monitor.checkNow()
        XCTAssertEqual(try WalletKeychain.read(pendingKey), changed)
        XCTAssertNil(monitor.lastChecked); XCTAssertFalse(monitor.missingOnNode)
        XCTAssertTrue(monitor.status.contains("saved payment changed"))
    }
}
