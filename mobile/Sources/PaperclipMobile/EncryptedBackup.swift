import Foundation
import CryptoKit

public enum BackupError: Error { case invalidKey, unsupportedFormat, invalidArchive, tooLarge }

/// A consistent native-engine export, not a copy of a live SQLite main file.
/// recoveryState must include database/WAL state, VTXO ancestry, and pending actions.
public struct RecoveryArchive: Codable, Sendable, Equatable {
    public let version: Int
    public let network: String
    public let walletID: String
    public let createdAt: Date
    public let seed: Data
    public let recoveryState: Data
    public let seedPhrase: String?
    public let appRecovery: AppPaymentRecovery?
    private enum CodingKeys: String, CodingKey {
        case version, network, walletID, createdAt, seed, recoveryState, seedPhrase, appRecovery
    }
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        func data(_ name: CodingKeys) throws -> Data {
            let encoded = try values.decode(String.self, forKey: name)
            guard let result = Data(base64Encoded: encoded), result.base64EncodedString() == encoded else {
                throw BackupError.invalidArchive
            }
            return result
        }
        version = try values.decode(Int.self, forKey: .version)
        network = try values.decode(String.self, forKey: .network)
        walletID = try values.decode(String.self, forKey: .walletID)
        createdAt = try values.decode(Date.self, forKey: .createdAt)
        seed = try data(.seed)
        recoveryState = try data(.recoveryState)
        seedPhrase = try values.decodeIfPresent(String.self, forKey: .seedPhrase)
        appRecovery = try values.decodeIfPresent(AppPaymentRecovery.self, forKey: .appRecovery)
        guard version >= 3 || !values.contains(.appRecovery) else { throw BackupError.invalidArchive }
        try validate()
    }
    public init(network: String, walletID: String, createdAt: Date, seed: Data, recoveryState: Data, seedPhrase: String? = nil, appRecovery: AppPaymentRecovery? = nil) {
        self.appRecovery = appRecovery
        self.version = appRecovery == nil ? 2 : 3; self.network = network; self.walletID = walletID
        self.createdAt = createdAt; self.seed = seed; self.recoveryState = recoveryState; self.seedPhrase = seedPhrase
    }
    public func validate() throws {
        try appRecovery?.validate()
        guard [1, 2, 3].contains(version), (version == 3) == (appRecovery != nil), ["xbt-mainnet", "xbt-regtest"].contains(network),
              !walletID.isEmpty, walletID.utf8.count <= 128,
              createdAt.timeIntervalSinceReferenceDate.isFinite,
              seed.count == 64, !recoveryState.isEmpty,
              seedPhrase.map({ $0.utf8.count <= 4096 }) ?? true else {
            throw BackupError.invalidArchive
        }
    }
}

public enum EncryptedBackup {
    private static let header = Data("PAPERCLIP-BACKUP-1\n".utf8)
    public static let maximumBytes = 64 * 1024 * 1024
    private static let maximumPlaintextBytes = maximumBytes - header.count - 12 - 16
    public static func generateRecoveryKey() -> String {
        SymmetricKey(size: .bits256).withUnsafeBytes { Data($0).base64EncodedString() }
    }
    private static func key(_ text: String) throws -> SymmetricKey {
        guard text.count <= 64, let bytes = Data(base64Encoded: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              bytes.count == 32 else { throw BackupError.invalidKey }
        return SymmetricKey(data: bytes)
    }
    public static func seal(_ archive: RecoveryArchive, recoveryKey: String) throws -> Data {
        try archive.validate()
        // Keep the device's existing allocation limit, then also account for
        // JSON/base64 expansion, nonce/tag, and header in the wire size check.
        guard archive.recoveryState.count < maximumBytes / 2 else { throw BackupError.tooLarge }
        let plain = try JSONEncoder().encode(archive)
        guard plain.count <= maximumPlaintextBytes else { throw BackupError.tooLarge }
        let sealed = try AES.GCM.seal(plain, using: key(recoveryKey), authenticating: header)
        guard let combined = sealed.combined else { throw BackupError.invalidArchive }
        return header + combined
    }
    public static func open(_ data: Data, recoveryKey: String) throws -> RecoveryArchive {
        guard data.count <= maximumBytes else { throw BackupError.tooLarge }
        guard data.starts(with: header) else { throw BackupError.unsupportedFormat }
        let box = try AES.GCM.SealedBox(combined: data.dropFirst(header.count))
        let plain = try AES.GCM.open(box, using: key(recoveryKey), authenticating: header)
        let archive = try JSONDecoder().decode(RecoveryArchive.self, from: plain)
        try archive.validate()
        return archive
    }
}

public protocol WalletBackupEngine: Sendable {
    // Serialize with wallet mutations. Export a consistent, complete recovery snapshot.
    func exportRecoveryArchive() async throws -> RecoveryArchive
    // Validate engine schema/network/key ownership, stage in a new protected directory,
    // and atomically commit. Refuse to replace an existing wallet. Reconcile before spending.
    func restoreIntoEmptyWallet(_ archive: RecoveryArchive) async throws
    // Test restoration in a temporary directory; report whether it matches the active wallet.
    func verifyRecoveryArchive(_ archive: RecoveryArchive) async throws -> Bool
}

public extension WalletBackupEngine {
    func verifyRecoveryArchive(_ archive: RecoveryArchive) async throws -> Bool { throw BackupError.unsupportedFormat }
}
