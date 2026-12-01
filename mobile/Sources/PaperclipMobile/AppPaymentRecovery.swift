import Foundation

private struct RecoveryField: CodingKey {
    let stringValue: String
    init?(stringValue: String) { self.stringValue = stringValue }
    let intValue: Int? = nil
    init?(intValue: Int) { return nil }
}

private func rejectUnknownFields(_ decoder: Decoder, allowed: Set<String>) throws {
    let fields = try decoder.container(keyedBy: RecoveryField.self)
    guard fields.allKeys.allSatisfy({ allowed.contains($0.stringValue) }) else { throw BackupError.invalidArchive }
}

/// Only the information needed to look up an uncertain payment on its original service.
public struct AppPaymentReference: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case walletWarning = "wallet_warning", nodePayment = "node_payment"
        case bridgeSend = "bridge_send", bridgeReceive = "bridge_receive"
    }
    public let kind: Kind
    public let paymentHash: String?
    public let txid: String?
    public let attemptID: String?
    public let nodeEndpoint: String?
    public let nodeImplementation: LightningImplementation?
    public let bridgeStatusToken: String?

    public init(kind: Kind, paymentHash: String? = nil, txid: String? = nil, attemptID: String? = nil,
                nodeEndpoint: String? = nil, nodeImplementation: LightningImplementation? = nil,
                bridgeStatusToken: String? = nil) {
        self.kind = kind; self.paymentHash = paymentHash; self.txid = txid; self.attemptID = attemptID
        self.nodeEndpoint = nodeEndpoint; self.nodeImplementation = nodeImplementation
        self.bridgeStatusToken = bridgeStatusToken
    }
    public init(from decoder: Decoder) throws {
        try rejectUnknownFields(decoder, allowed: ["kind", "paymentHash", "txid", "attemptID", "nodeEndpoint", "nodeImplementation", "bridgeStatusToken"])
        let keys = try decoder.container(keyedBy: CodingKeys.self)
        kind = try keys.decode(Kind.self, forKey: .kind)
        paymentHash = try keys.decodeIfPresent(String.self, forKey: .paymentHash)
        txid = try keys.decodeIfPresent(String.self, forKey: .txid)
        attemptID = try keys.decodeIfPresent(String.self, forKey: .attemptID)
        nodeEndpoint = try keys.decodeIfPresent(String.self, forKey: .nodeEndpoint)
        nodeImplementation = try keys.decodeIfPresent(LightningImplementation.self, forKey: .nodeImplementation)
        bridgeStatusToken = try keys.decodeIfPresent(String.self, forKey: .bridgeStatusToken)
        try validate()
    }
    public static func isHex(_ text: String, count: Int) -> Bool {
        text.utf8.count == count && text.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }
    public static func isNodeOrigin(_ endpoint: String) -> Bool {
        guard endpoint.hasPrefix("http://") || endpoint.hasPrefix("https://"), endpoint.utf8.count <= 2048, !endpoint.contains("\\"), !endpoint.utf8.contains(where: { $0 <= 32 || $0 == 127 }),
              let url = try? EndpointPolicy.validate(endpoint, tor: true),
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return false }
        return components.percentEncodedPath.isEmpty || components.percentEncodedPath == "/"
    }
    public var needsIndependentReview: Bool {
        kind == .walletWarning && paymentHash == nil && txid == nil && attemptID == nil
    }
    public func bindingOriginalNode(_ connection: LightningConnection) throws -> Self {
        guard nodeEndpoint == nil, kind == .nodePayment || kind == .bridgeSend || kind == .bridgeReceive,
              Self.isNodeOrigin(connection.endpoint) else { throw BackupError.invalidArchive }
        return Self(kind: kind, paymentHash: paymentHash, txid: txid, attemptID: attemptID,
            nodeEndpoint: connection.endpoint, nodeImplementation: connection.implementation, bridgeStatusToken: bridgeStatusToken)
    }
    public func validate() throws {
        guard paymentHash.map({ Self.isHex($0, count: 64) }) ?? true,
              txid.map({ Self.isHex($0, count: 64) }) ?? true,
              attemptID.map({ !$0.isEmpty && $0.utf8.count <= 128 && $0.utf8.allSatisfy { (65...90).contains($0) || (97...122).contains($0) || (48...57).contains($0) || [45,46,95].contains($0) } }) ?? true,
              kind == .walletWarning || paymentHash != nil,
              (nodeEndpoint == nil) == (nodeImplementation == nil),
              bridgeStatusToken.map({ (kind == .bridgeSend || kind == .bridgeReceive) && paymentHash != nil && Self.isHex($0, count: 32) }) ?? true
        else { throw BackupError.invalidArchive }
        if let nodeEndpoint {
            guard nodeEndpoint.utf8.count <= 2048 else { throw BackupError.invalidArchive }
            guard Self.isNodeOrigin(nodeEndpoint) else { throw BackupError.invalidArchive }
        }
    }
}

public struct AppPaymentRecovery: Codable, Equatable, Sendable {
    public let version: Int
    public let owner: String
    public var records: [AppPaymentReference]

    public init(from decoder: Decoder) throws {
        try rejectUnknownFields(decoder, allowed: ["owner", "version", "records"])
        let keys = try decoder.container(keyedBy: CodingKeys.self)
        version = try keys.decode(Int.self, forKey: .version)
        owner = try keys.decode(String.self, forKey: .owner)
        records = try keys.decode([AppPaymentReference].self, forKey: .records)
        try validate()
    }

    public init(owner: String, records: [AppPaymentReference]) {
        version = 1; self.owner = owner; self.records = records
    }

    public static func blocksWalletSend(_ records: [AppPaymentReference], destination: String, onchain: Bool) -> Bool {
        if records.contains(where: { $0.kind == .walletWarning }) { return true }
        guard !onchain else { return false }
        let outgoing = records.filter { $0.kind == .nodePayment || $0.kind == .bridgeSend }
        guard !outgoing.isEmpty else { return false }
        let value = PaymentInput.normalized(destination).lowercased()
        if value.hasPrefix("bitcoin:") {
            // The native BIP321 parser may select either a BOLT11 invoice or BOLT12 offer.
            guard let uri = URLComponents(string: value) else { return true }
            return (uri.queryItems ?? []).contains { ["lightning", "lno", "req-lightning", "req-lno"].contains($0.name) }
        }
        if value.hasPrefix("ln") {
            guard let invoice = try? BridgeInvoice(value) else { return true }
            return outgoing.contains(where: { $0.paymentHash == invoice.hash })
        }
        return value.contains("@")
    }

    public func validate() throws {
        guard version == 1, AppPaymentReference.isHex(owner, count: 64), records.count <= 2048 else { throw BackupError.invalidArchive }
        for record in records { try record.validate() }
    }
}


/// Terminal evidence for the original payment. Sending funds to a bridge and
/// settlement at the recipient are separate observations.
public struct RecoveredPaymentEvidence: Sendable {
    public enum Outcome: Sendable { case succeeded, failed }
    public var wallet: Outcome?
    public var node: Outcome?
    public var received: Outcome?
    public var bridgeFailed = false
    public var verifiedBridgeSettlement = false
    public init() {}
    public func outcome(for kind: AppPaymentReference.Kind) -> Outcome? {
        switch kind {
        case .walletWarning: return wallet
        case .nodePayment: return node
        case .bridgeReceive: return received
        case .bridgeSend:
            if verifiedBridgeSettlement { return .succeeded }
            return bridgeFailed && (node == .failed || wallet == .failed) ? .failed : nil
        }
    }
}
