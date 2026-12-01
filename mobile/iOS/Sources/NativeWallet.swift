import Foundation
import Security
import LocalAuthentication
import PaperclipMobile

struct WalletFailure: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

enum WalletKeychain {
    static func save(_ data: Data, account: String) throws {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "xyz.paperclippool.wallet.preview", kSecAttrAccount as String: account]
        let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound { try insert(data, account: account) }
        else if status != errSecSuccess { throw WalletFailure(message: "Could not save data in Keychain.") }
    }
    static func delete(_ account: String) throws {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "xyz.paperclippool.wallet.preview", kSecAttrAccount as String: account]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw WalletFailure(message: "Could not remove wallet data from Keychain. Unlock the device and retry.")
        }
    }
    static func read(_ account: String) throws -> Data? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "xyz.paperclippool.wallet.preview", kSecAttrAccount as String: account,
            kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else {
            throw WalletFailure(message: "Unlock the device to access wallet storage (\(status)).")
        }
        return data
    }
    static func insert(_ data: Data, account: String) throws {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "xyz.paperclippool.wallet.preview", kSecAttrAccount as String: account,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecAttrSynchronizable as String: false, kSecValueData as String: data]
        guard SecItemAdd(query as CFDictionary, nil) == errSecSuccess else {
            throw WalletFailure(message: "Could not save wallet key. Existing keys were not replaced.")
        }
    }
}

// One actor owns the session. Blocking FFI work runs on its own serial queue.
// Background cancellation never resubmits a payment or deletes persistent state.
actor NativeWallet: WalletEngine, WalletBackupEngine {
    static let shared = NativeWallet()
    private let queue = DispatchQueue(label: "paperclip.native.wallet", qos: .userInitiated)
    private var opened = false
    private var catalog: WalletCatalog?
    private var operations = 0
    private var transitioning = false
    private func beginOperation() throws {
        guard !transitioning else { throw WalletFailure(message: "Wallet is switching. Try again in a moment.") }
        operations += 1
    }
    private func loadedCatalog() throws -> WalletCatalog {
        if let catalog { return catalog }
        if let data = try WalletKeychain.read("wallet-catalog-v1") {
            let saved = try JSONDecoder().decode(WalletCatalog.self, from: data)
            guard saved.wallets.isEmpty || saved.selected != nil else { throw WalletFailure(message: "Wallet selection is invalid.") }
            if let pending = try WalletKeychain.read("wallet-removal-v1") {
                let profile = try JSONDecoder().decode(WalletProfile.self, from: pending)
                return try finishRemoval(profile, from: saved)
            }
            catalog = saved; return saved
        }
        var saved = WalletCatalog()
        if let data = try WalletKeychain.read("wallet-key-v2") {
            let key = try JSONDecoder().decode(KeyRecord.self, from: data)
            try saved.add(WalletProfile(id: "legacy", name: "My Paperclip wallet", kind: .hot, network: key.network))
        } else if let seed = try WalletKeychain.read("regtest-seed-v1") {
            try WalletKeychain.insert(JSONEncoder().encode(KeyRecord(seed: seed, phrase: nil, network: "xbt-regtest")), account: "wallet-key-v2")
            try saved.add(WalletProfile(id: "legacy", name: "Regtest wallet", kind: .hot, network: "xbt-regtest"))
        }
        try saveCatalog(saved)
        return saved
    }
    private func saveCatalog(_ value: WalletCatalog) throws {
        try WalletKeychain.save(JSONEncoder().encode(value), account: "wallet-catalog-v1")
        catalog = value
    }
    func holdMaintenanceWallet() throws -> WalletProfile? {
        let profile = try loadedCatalog().selected
        guard profile?.supportsArk == true else { return nil }
        try beginOperation(); return profile
    }
    func releaseMaintenanceWallet() { operations -= 1 }
    func profiles() throws -> [WalletProfile] { try loadedCatalog().wallets }
    func selectedProfile() throws -> WalletProfile? { try loadedCatalog().selected }
    func rename(id: String, name: String) throws {
        guard !transitioning else { throw WalletFailure(message: "Wait for the wallet switch to finish.") }
        var saved = try loadedCatalog()
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= 60, let index = saved.wallets.firstIndex(where: { $0.id == id }) else { throw WalletFailure(message: "Enter a wallet name up to 60 characters.") }
        saved.wallets[index].name = name; try saveCatalog(saved)
    }
    // A durable removal intent lets an interrupted deletion finish on the next unlock.
    // Shared Lightning credentials and external backups are never part of this operation.
    private func finishRemoval(_ profile: WalletProfile, from saved: WalletCatalog) throws -> WalletCatalog {
        guard profile.id == "legacy" || UUID(uuidString: profile.id) != nil else { throw WalletCatalogError.invalidProfile }
        if let existing = saved.wallets.first(where: { $0.id == profile.id }), existing != profile { throw WalletCatalogError.invalidProfile }
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let path = profile.id == "legacy"
            ? root.appendingPathComponent(profile.network == "xbt-regtest" ? "PaperclipRegtest" : "PaperclipMainnet")
            : root.appendingPathComponent("PaperclipWallets").appendingPathComponent(profile.id)
        if FileManager.default.fileExists(atPath: path.path) { try FileManager.default.removeItem(at: path) }
        try WalletKeychain.delete(profile.keyAccount)
        try WalletKeychain.delete(profile.connectionAccount)
        if profile.id == "legacy" { try WalletKeychain.delete("regtest-seed-v1") }
        UserDefaults.standard.removeObject(forKey: "seedRecoveryRequired-" + profile.id)
        if profile.id == "legacy" { UserDefaults.standard.removeObject(forKey: "seedRecoveryRequired") }
        var next = saved
        if next.wallets.contains(where: { $0.id == profile.id }) { try next.remove(id: profile.id) }
        try WalletKeychain.save(JSONEncoder().encode(next), account: "wallet-catalog-v1")
        try WalletKeychain.delete("wallet-removal-v1")
        catalog = next
        return next
    }
    func removeWallet(_ profile: WalletProfile, confirmation: String, backupAcknowledged: Bool) async throws {
        guard backupAcknowledged, confirmation == "REMOVE " + profile.name else {
            throw WalletFailure(message: "Acknowledge your backup and type the exact confirmation to remove this wallet.")
        }
        guard operations == 0, !provisioning, !transitioning, opening == nil else {
            throw WalletFailure(message: "Wait for wallet operations and maintenance to finish before removing a wallet.")
        }
        let saved = try loadedCatalog()
        guard saved.wallets.contains(profile) else { throw WalletFailure(message: "Wallet details changed. Reopen the removal page.") }
        transitioning = true; defer { transitioning = false }
        let authenticated = try await LAContext().evaluatePolicy(.deviceOwnerAuthentication,
            localizedReason: "Remove " + profile.name + " and its local wallet data")
        guard authenticated else { throw WalletFailure(message: "Device authentication is required.") }
        // Close even for another profile: hardware boarding can hold a secondary database.
        if opened { _ = try await call(["op": "close"]) }
        opened = false; connected = false; fingerprint = ""
        try WalletKeychain.save(JSONEncoder().encode(profile), account: "wallet-removal-v1")
        catalog = nil
        _ = try finishRemoval(profile, from: saved)
    }
    func activate(_ id: String) async throws {
        guard operations == 0, !provisioning, !transitioning, opening == nil else { throw WalletFailure(message: "Wait for the current wallet operation to finish, then switch.") }
        var next = try loadedCatalog()
        guard next.wallets.contains(where: { $0.id == id }) else { throw WalletFailure(message: "Wallet not found.") }
        if next.selectedID == id && opened { return }
        transitioning = true; defer { transitioning = false }
        let previous = next
        if opened { _ = try await call(["op": "close"]) }
        opened = false; connected = false; fingerprint = ""
        next.selectedID = id
        catalog = next
        do {
            _ = try await openStorage(create: false)
            try saveCatalog(next)
        } catch {
            // Close does not require the target key, which may be unreadable.
            // Never resume with a cached selection if its commit is uncertain.
            let closed = (try? await call(["op": "close"], seed: Data(repeating: 0, count: 64))) != nil
            opened = false; connected = false; fingerprint = ""
            let selectionPreserved: Bool
            do {
                let data = try WalletKeychain.read("wallet-catalog-v1")
                let saved = try data.map { try JSONDecoder().decode(WalletCatalog.self, from: $0) }
                selectionPreserved = saved?.selectedID == previous.selectedID
            } catch {
                catalog = nil
                throw WalletFailure(message: "Wallet switch could not finish. Saved data was preserved; unlock and restart Paperclip before retrying.")
            }
            guard closed, selectionPreserved else {
                catalog = nil
                throw WalletFailure(message: "Wallet switch could not finish. Saved data was preserved; restart Paperclip before retrying.")
            }
            catalog = previous
            if previous.selected != nil {
                do { _ = try await openStorage(create: false) }
                catch { throw WalletFailure(message: "The previous wallet could not reopen. Its saved data was preserved; restart Paperclip.") }
            }
            throw error
        }
    }
    private var provisioning = false
    private var opening: Task<String, Error>?
    private var connected = false
    private var foreground = true
    private var fingerprint = ""
    struct KeyRecord: Codable { let seed: Data; let phrase: String?; let network: String }
    private func record() throws -> KeyRecord? {
        guard let profile = try loadedCatalog().selected, let data = try WalletKeychain.read(profile.keyAccount) else { return nil }
        return try JSONDecoder().decode(KeyRecord.self, from: data)
    }
    private var network = "xbt-mainnet"
    func hasWallet() throws -> Bool { try record() != nil }
    func walletNetwork() throws -> String { try record()?.network ?? "xbt-mainnet" }
    func generatePhrase(entropy: Data) async throws -> String {
        guard [16, 32].contains(entropy.count) else { throw SeedEntropy.Failure.invalidSize }
        let result = try await call(["op": "seed_from_entropy", "entropy": entropy.base64EncodedString()], seed: Data(repeating: 0, count: 64))
        guard let phrase = result["phrase"] as? String else { throw WalletFailure(message: "Seed generation failed.") }
        return phrase
    }
    func create(phrase: String, confirmation: String, network: String) async throws -> String {
        try await addHotWallet(name: "My Paperclip wallet", phrase: phrase, confirmation: confirmation, network: network)
    }
    func addHotWallet(name: String, phrase: String, confirmation: String, network: String, connection: WalletConnection? = nil) async throws -> String {
        guard SeedVerification.matches(phrase: phrase, confirmation: confirmation), ["xbt-mainnet", "xbt-regtest"].contains(network) else { throw WalletFailure(message: "Verify every seed word before creating the wallet.") }
        let result = try await call(["op": "seed_derive", "phrase": phrase], seed: Data(repeating: 0, count: 64))
        guard let encoded = result["seed"] as? String, let seed = Data(base64Encoded: encoded), seed.count == 64 else { throw WalletFailure(message: "Invalid seed phrase.") }
        return try await installProfile(WalletProfile(name: name, kind: .hot, network: network), key: KeyRecord(seed: seed, phrase: phrase, network: network), connection: connection)
    }
    func addPublicWallet(name: String, value: String, script: String, origin: String, network: String, hardware: Bool, connection: WalletConnection? = nil) async throws -> String {
        let result = try await call(["op": "validate_public_wallet", "public_key": value.trimmingCharacters(in: .whitespacesAndNewlines), "script": script,
            "origin": origin, "network": network, "hardware": hardware], seed: Data(repeating: 0, count: 64))
        guard let descriptor = result["receive"] as? String else { throw WalletFailure(message: "Invalid public wallet.") }
        // This random value identifies the local database. It is not the hardware wallet's seed.
        var identity = Data(count: 64)
        let success = identity.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 64, $0.baseAddress!) }
        guard success == errSecSuccess else { throw WalletFailure(message: "Could not initialize wallet storage.") }
        return try await installProfile(WalletProfile(name: name, kind: hardware ? .hardware : .watch, network: network, descriptor: descriptor),
            key: KeyRecord(seed: identity, phrase: nil, network: network), connection: connection)
    }
    func installProfile(_ profile: WalletProfile, key: KeyRecord, archive: RecoveryArchive? = nil, connection: WalletConnection? = nil) async throws -> String {
        guard operations == 0, !provisioning, !transitioning, opening == nil else { throw WalletFailure(message: "Wait for the current wallet operation to finish.") }
        let previous = try loadedCatalog()
        guard UUID(uuidString: profile.id) != nil, key.seed.count == 64, key.network == profile.network else { throw WalletCatalogError.invalidProfile }
        guard !profile.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, profile.name.count <= 60 else { throw WalletFailure(message: "Enter a wallet name up to 60 characters.") }
        for existing in previous.wallets {
            if let data = try WalletKeychain.read(existing.keyAccount), let stored = try? JSONDecoder().decode(KeyRecord.self, from: data), stored.seed == key.seed && stored.network == key.network {
                throw WalletFailure(message: "This wallet is already saved as \(existing.name). Switch to it instead.")
            }
            if let descriptor = profile.descriptor, existing.descriptor == descriptor && existing.network == profile.network { throw WalletFailure(message: "This public wallet is already saved as \(existing.name).") }
        }
        let settings = try connection ?? savedConnection() ?? WalletConnection()
        try settings.validate()
        var next = previous; try next.add(profile)
        let destination = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PaperclipWallets", isDirectory: true).appendingPathComponent(profile.id, isDirectory: true)
        let destinationExisted = FileManager.default.fileExists(atPath: destination.path)
        var insertedKey = false, insertedConnection = false
        provisioning = true; transitioning = true
        defer { provisioning = false; transitioning = false }
        if opened { _ = try await call(["op": "close"]) }
        opened = false; connected = false; fingerprint = ""
        do {
            try WalletKeychain.insert(JSONEncoder().encode(key), account: profile.keyAccount)
            insertedKey = true
            try WalletKeychain.insert(JSONEncoder().encode(settings), account: profile.connectionAccount)
            insertedConnection = true
            catalog = next
            if let archive {
                network = archive.network
                var parent = directory.deletingLastPathComponent()
                try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true,
                    attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
                var protection = URLResourceValues(); protection.isExcludedFromBackup = true
                try parent.setResourceValues(protection)
                _ = try await call(backupRequest("restore", archive: archive, path: directory.path), seed: key.seed)
                if let app = archive.appRecovery { try writeRestoredReferences(app) }
            }
            let id = try await openStorage(create: archive == nil)
            try saveCatalog(next)
            return id
        } catch {
            // Read persisted state, not the tentative in-memory catalog. Never
            // remove keys or files if the commit or native close is uncertain.
            let closed = (try? await call(["op": "close"], seed: key.seed)) != nil
            opened = false; connected = false; fingerprint = ""
            let unregistered: Bool
            do {
                let data = try WalletKeychain.read("wallet-catalog-v1")
                let saved = try data.map { try JSONDecoder().decode(WalletCatalog.self, from: $0) }
                unregistered = saved?.wallets.contains(where: { $0.id == profile.id }) != true
            } catch { catalog = nil; throw WalletFailure(message: "Wallet setup could not finish. Data was preserved; unlock and restart Paperclip before retrying.") }
            guard closed, unregistered else {
                catalog = nil
                throw WalletFailure(message: "Wallet setup could not finish. Data was preserved; restart Paperclip before retrying.")
            }
            var cleanupFailed = false
            do {
                if !destinationExisted, FileManager.default.fileExists(atPath: destination.path) { try FileManager.default.removeItem(at: destination) }
                if insertedConnection { try WalletKeychain.delete(profile.connectionAccount) }
                if insertedKey { try WalletKeychain.delete(profile.keyAccount) }
            } catch { cleanupFailed = true }
            catalog = previous
            if previous.selected != nil {
                do { _ = try await openStorage(create: false) }
                catch { throw WalletFailure(message: "Setup failed and the previous wallet could not reopen. Its saved data was preserved.") }
            }
            if cleanupFailed { throw WalletFailure(message: "Wallet setup failed. Some unregistered data was preserved because cleanup could not finish.") }
            throw error
        }
    }
    func savedConnection() throws -> WalletConnection? {
        guard let data = try WalletKeychain.read(loadedCatalog().selected?.connectionAccount ?? "wallet-connection-v2") else { return nil }
        var settings = try JSONDecoder().decode(WalletConnection.self, from: data)
        settings.migratePaperclipDomain()
        return settings
    }
    func saveConnection(_ settings: WalletConnection) throws {
        guard !transitioning else { throw WalletFailure(message: "Wait for the wallet switch to finish.") }
        try settings.validate()
        try WalletKeychain.save(JSONEncoder().encode(settings), account: loadedCatalog().selected?.connectionAccount ?? "wallet-connection-v2")
    }
    private var directory: URL {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        if let profile = catalog?.selected, profile.id != "legacy" {
            return root.appendingPathComponent("PaperclipWallets", isDirectory: true).appendingPathComponent(profile.id, isDirectory: true)
        }
        return root.appendingPathComponent(network == "xbt-regtest" ? "PaperclipRegtest" : "PaperclipMainnet", isDirectory: true)
    }

    private func call(_ input: [String: Any], seed: Data? = nil) async throws -> [String: Any] {
        guard let key = try seed ?? record()?.seed, key.count == 64 else {
            throw WalletFailure(message: "Create or restore a wallet first.")
        }
        let encoded = try JSONSerialization.data(withJSONObject: input)
        let request = String(decoding: encoded, as: UTF8.self)
        do {
            return try await withCheckedThrowingContinuation { continuation in
                queue.async {
                    do {
                        let reply = request.withCString { request in
                            key.withUnsafeBytes { bytes in paperclip_mobile_call(request, bytes.bindMemory(to: UInt8.self).baseAddress) }
                        }
                        guard let reply else { throw WalletFailure(message: "Native wallet did not respond.") }
                        defer { paperclip_mobile_free(reply) }
                        let value = try JSONSerialization.jsonObject(with: Data(String(cString: reply).utf8)) as? [String: Any]
                        if let error = value?["error"] as? String { throw WalletFailure(message: error) }
                        guard let output = value?["ok"] as? [String: Any] else { throw WalletFailure(message: "Invalid native response.") }
                        continuation.resume(returning: output)
                    } catch { continuation.resume(throwing: error) }
                }
            }
        } catch {
            if error.localizedDescription.lowercased().contains("broken pipe") {
                // Rebuild the backend on the next request, without replaying an
                // operation that might already have reached the server.
                connected = false
            }
            throw error
        }
    }

    func open(create: Bool = false) async throws -> String {
        try beginOperation(); defer { operations -= 1 }
        if opened { return fingerprint }
        if let opening { return try await opening.value }
        let task = Task { try await self.openStorage(create: create) }
        opening = task
        defer { opening = nil }
        return try await task.value
    }
    private func openStorage(create: Bool) async throws -> String {
        guard let saved = try record() else { throw WalletFailure(message: "Create or restore a wallet first.") }
        network = saved.network
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
            attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
        var protected = directory
        var values = URLResourceValues(); values.isExcludedFromBackup = true
        try protected.setResourceValues(values)
        let exists = FileManager.default.fileExists(atPath: directory.appendingPathComponent("db.sqlite").path)
        guard create || exists else { throw WalletFailure(message: "Wallet database missing. Restore a full backup.") }
        let profile = try loadedCatalog().selected
        var request: [String: Any] = ["op": exists ? "open" : "create", "directory": directory.path, "network": network, "kind": profile?.kind.rawValue ?? "hot"]
        if let descriptor = profile?.descriptor { request["descriptor"] = descriptor }
        let result = try await call(request)
        opened = true
        try FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
            ofItemAtPath: directory.appendingPathComponent("db.sqlite").path)
        fingerprint = result["fingerprint"] as? String ?? ""
        return fingerprint
    }

    func address(ark: Bool) async throws -> String {
        try beginOperation(); defer { operations -= 1 }
        _ = try await open()
        if ark { try await ensureConnected() }
        let result = try await call(["op": ark ? "address_ark" : "address_onchain"])
        guard let address = result["address"] as? String else { throw WalletFailure(message: "Address unavailable.") }
        return address
    }

    private func chainConfiguration(_ settings: WalletConnection) async throws -> [String: Any] {
        try settings.validate()
        var config = try await call(["op": "config_template"])
        config["server_address"] = settings.arkServer
        config["esplora_address"] = settings.backend == .esplora ? settings.endpoint : NSNull()
        config["electrum_address"] = settings.backend == .electrum ? settings.endpoint : NSNull()
        config["electrum_certificate_sha256"] = settings.certificateSHA256.isEmpty ? NSNull() : settings.certificateSHA256
        config["bitcoind_address"] = settings.backend == .rpc ? settings.endpoint : NSNull()
        config["bitcoind_user"] = settings.username
        config["bitcoind_pass"] = settings.password
        config["socks5_proxy"] = settings.useTor ? try await EmbeddedTor.shared.proxy(for: settings.torProxy) : NSNull()
        config["user_agent"] = "paperclip-ios/0.2.0"
        return config
    }
    private func publicWalletFields(_ id: String, withConnection: Bool) async throws -> [String: Any] {
        let catalog = try loadedCatalog()
        guard catalog.selected?.supportsArk == true,
              let profile = catalog.wallets.first(where: { $0.id == id }), profile.kind == .hardware,
              profile.network == catalog.selected?.network, let descriptor = profile.descriptor,
              let saved = try WalletKeychain.read(profile.keyAccount) else {
            throw WalletFailure(message: "Choose a saved QR wallet on the same network as this mobile Ark wallet.")
        }
        let key = try JSONDecoder().decode(KeyRecord.self, from: saved)
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let path = root.appendingPathComponent("PaperclipWallets", isDirectory: true).appendingPathComponent(profile.id, isDirectory: true)
        var fields: [String: Any] = ["directory": path.path, "descriptor": descriptor, "identity": key.seed.base64EncodedString()]
        if withConnection {
            var settings: WalletConnection
            if let data = try WalletKeychain.read(profile.connectionAccount) { settings = try JSONDecoder().decode(WalletConnection.self, from: data) }
            else { settings = WalletConnection() }
            settings.migratePaperclipDomain()
            fields["config"] = try await chainConfiguration(settings)
        }
        return fields
    }
    func prepareHardwareBoard(sourceID: String, amount: UInt64) async throws -> [String: Any] {
        try beginOperation(); defer { operations -= 1 }
        try await ensureConnected()
        let source = try await publicWalletFields(sourceID, withConnection: true)
        return try await call(["op": "ark_hardware_prepare", "amount_sat": amount, "source": source])
    }
    func walletDestinationAddress(_ id: String) async throws -> String {
        try beginOperation(); defer { operations -= 1 }
        _ = try await open()
        let catalog = try loadedCatalog()
        guard id != catalog.selectedID, let profile = catalog.wallets.first(where: { $0.id == id }),
              profile.network == catalog.selected?.network, let data = try WalletKeychain.read(profile.keyAccount) else {
            throw WalletFailure(message: "Choose another saved wallet on the same network.")
        }
        let key = try JSONDecoder().decode(KeyRecord.self, from: data)
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let path = profile.id == "legacy" ? root.appendingPathComponent(profile.network == "xbt-regtest" ? "PaperclipRegtest" : "PaperclipMainnet") : root.appendingPathComponent("PaperclipWallets").appendingPathComponent(profile.id)
        var request: [String: Any] = ["op": "wallet_destination_address", "directory": path.path, "network": profile.network, "kind": profile.kind.rawValue]
        if let descriptor = profile.descriptor { request["descriptor"] = descriptor }
        let result = try await call(request, seed: key.seed)
        guard let address = result["address"] as? String else { throw WalletFailure(message: "Could not get the destination address.") }
        return address
    }
    func hardwareReceiveAddress(walletID: String) async throws -> String {
        try beginOperation(); defer { operations -= 1 }
        _ = try await open()
        let source = try await publicWalletFields(walletID, withConnection: false)
        let result = try await call(["op": "public_wallet_address", "source": source])
        guard let address = result["address"] as? String else { throw WalletFailure(message: "Could not derive the hardware wallet address.") }
        return address
    }
    func connect(_ settings: WalletConnection) async throws {
        try beginOperation(); defer { operations -= 1 }
        try settings.validate()
        _ = try await open()
        let config = try await chainConfiguration(settings)
        connected = false
        var request: [String: Any] = ["op": "connect", "config": config]
        if try loadedCatalog().selected?.supportsArk == true, let rpc = settings.arkRPC {
            var arkConfig = config
            arkConfig["electrum_address"] = NSNull()
            arkConfig["esplora_address"] = NSNull()
            arkConfig["bitcoind_address"] = rpc.endpoint
            arkConfig["bitcoind_user"] = rpc.username
            arkConfig["bitcoind_pass"] = rpc.password
            arkConfig["socks5_proxy"] = rpc.useTor ? try await EmbeddedTor.shared.proxy(for: rpc.torProxy) : NSNull()
            request["ark_config"] = arkConfig
        }
        _ = try await call(request)
        try saveConnection(settings)
        connected = true
        if try loadedCatalog().selected?.supportsArk == true { _ = try await call(["op": "receive_listen", "enabled": foreground]) }
    }
    func setForeground(_ active: Bool) async {
        guard (try? beginOperation()) != nil else { return }; defer { operations -= 1 }
        foreground = active
        guard opened && connected, (try? loadedCatalog().selected?.supportsArk) == true else { return }
        _ = try? await call(["op": "receive_listen", "enabled": active])
    }
    // Retained for the regtest diagnostic workbench.
    func connect(server: String, rpc: String, username: String, password: String) async throws {
        var settings = WalletConnection(); settings.backend = .rpc; settings.arkServer = server
        settings.endpoint = rpc; settings.username = username; settings.password = password
        try await connect(settings)
    }
    private func ensureConnected() async throws {
        _ = try await open()
        if connected { return }
        guard let settings = try savedConnection() else { throw WalletFailure(message: "Configure a chain connection in Settings.") }
        try await connect(settings)
    }
    func signMessage(address: String, message: String) async throws -> String {
        try beginOperation(); defer { operations -= 1 }
        _ = try await open()
        let result = try await call(["op": "sign_message_onchain", "address": address, "message": message])
        guard let signature = result["signature"] as? String else { throw WalletFailure(message: "No signature returned.") }
        return signature
    }
    func selectOnchainAccount(_ account: String) async throws {
        try beginOperation(); defer { operations -= 1 }
        _ = try await open()
        _ = try await call(["op": "select_onchain_account", "account": account])
    }
    func onchainOverview() async throws -> [String: Any] {
        try beginOperation(); defer { operations -= 1 }
        _ = try await open()
        return try await call(["op": "overview_onchain"])
    }
    func onchainAddresses(start: Int, change: Bool = false) async throws -> (entries: [[String: Any]], hasMore: Bool) {
        try beginOperation(); defer { operations -= 1 }
        _ = try await open()
        let result = try await call(["op": "addresses_onchain", "start": start, "change": change])
        guard let entries = result["addresses"] as? [[String: Any]] else { throw WalletFailure(message: "Invalid address list.") }
        return (entries, result["has_more"] as? Bool ?? false)
    }
    func joinBlaketJars(_ response: Data) async throws -> [String: Any] {
        guard let body = try JSONSerialization.jsonObject(with: response) as? [String: Any],
              let coins = body["utxos"] as? [[String: Any]] else { throw JoinBlaketError.invalidResponse }
        return try await call(["op": "joinblaket_jars", "utxos": coins], seed: Data(repeating: 0, count: 64))
    }
    func coinjoin(_ op: String, walletID: String, fields: [String: Any] = [:]) async throws -> [String: Any] {
        try beginOperation(); defer { operations -= 1 }
        guard try loadedCatalog().selected?.id == walletID, try loadedCatalog().selected?.kind == .hot else {
            throw WalletFailure(message: "Open Coinjoin from the selected mobile wallet’s settings.")
        }
        if ["coinjoin_status", "coinjoin_address", "coinjoin_pool", "coinjoin_ack", "coinjoin_tick", "coinjoin_leave", "coinjoin_vote", "coinjoin_close"].contains(op) { _ = try await open() }
        else { try await ensureConnected() }
        var input = fields; input["op"] = op
        return try await call(input)
    }
    private var syncID: UInt64 = 0
    func operation(_ op: String, fields: [String: Any] = [:]) async throws -> [String: Any] {
        try beginOperation(); defer { operations -= 1 }
        if ["hardware_import", "hardware_cancel", "ark_hardware_import", "ark_hardware_cancel"].contains(op) { _ = try await open() }
        else { try await ensureConnected() }
        try Task.checkCancellation()
        var input = fields; input["op"] = op
        if op == "send" || op == "send_onchain" { try guardWalletSend(destination: fields["destination"] as? String ?? "", onchain: op == "send_onchain") }
        if op == "sync_onchain" {
            syncID += 1
            let id = syncID
            input["sync_id"] = id
            return try await withTaskCancellationHandler {
                let result = try await call(input)
                try Task.checkCancellation()
                return result
            } onCancel: { paperclip_mobile_cancel_sync(id) }
        }
        return try await call(input)
    }

    func balances() async throws -> [String: Any] {
        try beginOperation(); defer { operations -= 1 }
        try await ensureConnected()
        return try await call(["op": "sync_ark"])
    }
    func synchronize() async throws -> WalletSnapshot {
        try beginOperation(); defer { operations -= 1 }
        // Ark maintenance needs VTXO state and the chain tip, not a scan of
        // every derived on-chain address. Interactive refresh owns that scan.
        let result = try await operation("sync_ark")
        guard let tip = result["tip"] as? Int, let vtxos = result["vtxos"] as? [[String: Any]] else {
            throw WalletFailure(message: "Incomplete wallet sync.")
        }
        return WalletSnapshot(tip: tip, observedAt: Date(), estimatedBlockSeconds: 600,
            vtxos: try JSONDecoder().decode([VTXO].self, from: JSONSerialization.data(withJSONObject: vtxos)))
    }
    func refreshEligible() async throws { try beginOperation(); defer { operations -= 1 }; _ = try await call(["op": "refresh"]) }
    func activity() async throws -> [String: Any] {
        try beginOperation(); defer { operations -= 1 }
        try await ensureConnected()
        return try await call(["op": "activity"])
    }
    func quote(destination: String, amount: UInt64, onchain: Bool = false) async throws -> [String: Any] {
        try beginOperation(); defer { operations -= 1 }
        try guardWalletSend(destination: destination, onchain: onchain)
        try await ensureConnected()
        return try await call(["op": onchain ? "quote_onchain" : "quote", "destination": destination, "amount_sat": amount])
    }
    func send(destination: String, amount: UInt64, total: UInt64, onchain: Bool = false) async throws -> [String: Any] {
        try beginOperation(); defer { operations -= 1 }
        try guardWalletSend(destination: destination, onchain: onchain)
        return try await call(["op": onchain ? "send_onchain" : "send", "destination": destination, "amount_sat": amount, "total_sat": total])
    }
    func outgoingPayment(check: Bool = false) async throws -> [String: Any]? {
        try beginOperation(); defer { operations -= 1 }
        if check { try await ensureConnected() } else { _ = try await open() }
        return try await call(["op": check ? "check_outgoing_payment" : "outgoing_payment"])["attempt"] as? [String: Any]
    }
    // The sidecar lives inside the protected wallet directory so profile installation,
    // rollback and removal commit the imported references with their owning profile.
    private var restoredFile: URL { directory.appendingPathComponent("app-payment-recovery.json") }
    private func restoredBundle() throws -> AppPaymentRecovery? {
        do {
            let data = try Data(contentsOf: restoredFile)
            let recovery = try JSONDecoder().decode(AppPaymentRecovery.self, from: data)
            try recovery.validate()
            return recovery
        } catch let error as NSError where error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoSuchFileError { return nil }
    }
    private func writeRestoredReferences(_ recovery: AppPaymentRecovery) throws {
        try recovery.validate()
        var unique = recovery
        var seen = Set<AppPaymentReference>()
        unique.records = recovery.records.filter { seen.insert($0).inserted }
        try JSONEncoder().encode(unique).write(to: restoredFile, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
    func restoredPaymentReferences(profileID: String) throws -> [AppPaymentReference] {
        guard !transitioning, try loadedCatalog().selected?.id == profileID else { throw WalletCatalogError.invalidProfile }
        return try restoredBundle()?.records ?? []
    }
    func guardRestoredPayment(hash: String?, profileID: String) throws {
        let records = try restoredPaymentReferences(profileID: profileID)
        guard !records.contains(where: { record in
            if record.kind == .walletWarning { return true }
            guard record.kind != .bridgeReceive else { return false }
            return hash == nil || record.paymentHash == hash?.lowercased()
        }) else {
            throw WalletFailure(message: "Check the restored payment in Wallet → Payment recovery before sending again.")
        }
    }
    private func guardWalletSend(destination: String, onchain: Bool) throws {
        guard let id = try loadedCatalog().selected?.id else { throw WalletCatalogError.invalidProfile }
        let records = try restoredPaymentReferences(profileID: id)
        guard !AppPaymentRecovery.blocksWalletSend(records, destination: destination, onchain: onchain) else {
            throw WalletFailure(message: "Check the restored payment in Wallet → Payment recovery before sending again.")
        }
    }
    func inspectRestoredBridgeFunding(hash: String, profileID: String) async throws -> RecoveredPaymentEvidence.Outcome? {
        try beginOperation(); defer { operations -= 1 }
        guard try restoredPaymentReferences(profileID: profileID).contains(where: { $0.kind == .bridgeSend && $0.paymentHash == hash }) else {
            throw WalletCatalogError.invalidProfile
        }
        let observation = try await operation("inspect_payment_status", fields: ["payment_hash": hash])
        return observation["state"] as? String == "paid" ? .succeeded : nil
    }
    func checkRestoredWalletWarning(_ reference: AppPaymentReference, profileID: String) async throws -> RecoveredPaymentEvidence.Outcome? {
        try beginOperation(); defer { operations -= 1 }
        guard reference.kind == .walletWarning,
              try restoredPaymentReferences(profileID: profileID).contains(reference) else { throw WalletCatalogError.invalidProfile }
        func matches(_ attempt: [String: Any]) -> Bool {
            if let id = reference.attemptID, attempt["attempt_id"] as? String != id { return false }
            if let hash = reference.paymentHash, attempt["payment_hash"] as? String != hash { return false }
            if let id = reference.txid {
                let candidates = [attempt["txid"] as? String, attempt["confirmed_txid"] as? String].compactMap { $0 }
                    + (attempt["replacement_txids"] as? [String] ?? [])
                if !candidates.contains(id) { return false }
            }
            return reference.attemptID != nil || reference.paymentHash != nil || reference.txid != nil
        }
        if let attempt = try await outgoingPayment(), matches(attempt),
           let observation = try await outgoingPayment(check: true), matches(observation) {
            switch observation["state"] as? String {
            case "completed", "paid": return .succeeded
            case "not_sent": return .failed
            default: break
            }
        }
        if let hash = reference.paymentHash {
            let observation = try await operation("inspect_payment_status", fields: ["payment_hash": hash])
            if observation["state"] as? String == "paid" { return .succeeded }
        }
        if let txid = reference.txid, let rows = try await activity()["onchain"] as? [[String: Any]],
           let tx = rows.first(where: { $0["txid"] as? String == txid }) {
            return tx["confirmed"] as? Bool == true ? .succeeded : nil
        }
        return nil
    }
    func bindRestoredNode(_ reference: AppPaymentReference, profileID: String, connection: LightningConnection) throws {
        guard try restoredPaymentReferences(profileID: profileID).contains(reference),
              var recovery = try restoredBundle(), let index = recovery.records.firstIndex(of: reference),
              let data = try WalletKeychain.read("lightning-connection-v1"),
              try JSONDecoder().decode(LightningConnection.self, from: data) == connection else { throw WalletCatalogError.invalidProfile }
        recovery.records[index] = try reference.bindingOriginalNode(connection)
        try writeRestoredReferences(recovery)
    }
    func acknowledgeRestoredReference(_ reference: AppPaymentReference, profileID: String) throws {
        guard reference.needsIndependentReview else { throw BackupError.invalidArchive }
        try removeRestoredReference(reference, profileID: profileID)
    }
    func finishRestoredCheck(_ reference: AppPaymentReference, profileID: String, evidence: RecoveredPaymentEvidence) throws {
        guard evidence.outcome(for: reference.kind) != nil else { throw BackupError.invalidArchive }
        try removeRestoredReference(reference, profileID: profileID)
    }
    private func removeRestoredReference(_ reference: AppPaymentReference, profileID: String) throws {
        guard !transitioning, try loadedCatalog().selected?.id == profileID,
              var recovery = try restoredBundle(), recovery.records.contains(reference) else { throw WalletCatalogError.invalidProfile }
        recovery.records.removeAll { $0 == reference }
        try writeRestoredReferences(recovery)
    }
    private func backupRequest(_ op: String, archive: RecoveryArchive, path: String) throws -> [String: Any] {
        var request: [String: Any] = ["op": op, "network": archive.network, "directory": path,
            "database": archive.recoveryState.base64EncodedString()]
        if let recovery = archive.appRecovery {
            request["app_recovery"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(recovery))
        }
        return request
    }
    private func exportReferences(profileID: String, owner: String) throws -> AppPaymentRecovery {
        let previous = try restoredBundle()
        guard previous == nil || previous?.owner == owner else { throw BackupError.invalidArchive }
        var records = previous?.records ?? []
        func append(_ reference: AppPaymentReference) throws {
            try reference.validate()
            if !records.contains(reference) { records.append(reference) }
        }
        func nodeReference(_ kind: AppPaymentReference.Kind, hash: String, endpoint: String?, implementation: LightningImplementation?, token: String? = nil) -> AppPaymentReference {
            let hasOrigin = implementation != nil && endpoint.map(AppPaymentReference.isNodeOrigin) == true
            return AppPaymentReference(kind: kind, paymentHash: hash.lowercased(), nodeEndpoint: hasOrigin ? endpoint : nil,
                nodeImplementation: hasOrigin ? implementation : nil, bridgeStatusToken: token?.lowercased())
        }
        if let data = try WalletKeychain.read("lightning-pending-v1"), !data.isEmpty {
            let pending = try JSONDecoder().decode(PendingNodePayment.self, from: data)
            if pending.walletID == profileID {
                try pending.validate()
                try append(nodeReference(.nodePayment, hash: pending.hash, endpoint: pending.endpoint, implementation: pending.implementation))
            }
        }
        if let data = try WalletKeychain.read("lightning-bridge-payments-v1"), !data.isEmpty {
            for record in try JSONDecoder().decode([BridgePaymentRecord].self, from: data)
            where record.walletID == profileID && record.submitted && !record.canStartAnother {
                try append(nodeReference(.bridgeSend, hash: record.id, endpoint: record.nodeEndpoint,
                    implementation: record.nodeImplementation.flatMap(LightningImplementation.init(rawValue:)), token: record.quote.token))
            }
        }
        if let data = try WalletKeychain.read("lightning-bridge-receives-v1"), !data.isEmpty {
            for record in try JSONDecoder().decode([BridgeReceiveRecord].self, from: data)
            where record.walletID == profileID && record.needsRecovery {
                if let quote = record.quote {
                    try append(nodeReference(.bridgeReceive, hash: record.id, endpoint: record.nodeEndpoint, implementation: record.implementation, token: quote.token))
                }
            }
        }
        let recovery = AppPaymentRecovery(owner: owner, records: records)
        try recovery.validate()
        return recovery
    }
    func exportRecoveryArchive() async throws -> RecoveryArchive {
        try beginOperation(); defer { operations -= 1 }
        _ = try await open()
        let result = try await call(["op": "backup"])
        guard result["recovery_version"] as? Int == 2,
              let encoded = result["database"] as? String, let database = Data(base64Encoded: encoded),
              let owner = result["app_recovery_owner"] as? String, let profileID = try loadedCatalog().selected?.id,
              let saved = try record() else { throw BackupError.invalidArchive }
        let recovery = try exportReferences(profileID: profileID, owner: owner)
        return RecoveryArchive(network: network, walletID: fingerprint, createdAt: Date(), seed: saved.seed, recoveryState: database, seedPhrase: saved.phrase, appRecovery: recovery)
    }
    func verifyRecoveryArchive(_ archive: RecoveryArchive) async throws -> Bool {
        try beginOperation(); defer { operations -= 1 }
        try archive.validate()
        try await requireRecoverySupport(archive)
        _ = try await open()
        if let phrase = archive.seedPhrase {
            let result = try await call(["op":"seed_derive", "phrase":phrase], seed: Data(repeating: 0, count: 64))
            guard result["seed"] as? String == archive.seed.base64EncodedString() else { throw BackupError.invalidArchive }
        }
        let result = try await call(backupRequest("verify_backup", archive: archive, path: FileManager.default.temporaryDirectory.path), seed: archive.seed)
        guard result["verified"] as? Bool == true else { throw BackupError.invalidArchive }
        return result["matches_current"] as? Bool == true
    }
    func restoreIntoEmptyWallet(_ archive: RecoveryArchive) async throws {
        guard !provisioning else { throw WalletFailure(message: "Wallet setup is already in progress.") }
        provisioning = true; defer { provisioning = false }
        try archive.validate()
        try await requireRecoverySupport(archive)

        if let phrase = archive.seedPhrase {
            let derived = try await call(["op": "seed_derive", "phrase": phrase], seed: Data(repeating: 0, count: 64))
            guard derived["seed"] as? String == archive.seed.base64EncodedString() else { throw BackupError.invalidArchive }
        }
        // Reject damaged recovery data before profile installation closes the
        // current wallet. The validator leaves its active session untouched.
        let verified = try await call(backupRequest("verify_backup", archive: archive, path: FileManager.default.temporaryDirectory.path), seed: archive.seed)
        guard verified["verified"] as? Bool == true else { throw BackupError.invalidArchive }
        provisioning = false
        _ = try await installProfile(WalletProfile(name: "Restored wallet", kind: .hot, network: archive.network),
            key: KeyRecord(seed: archive.seed, phrase: archive.seedPhrase, network: archive.network), archive: archive)
    }
    private func requireRecoverySupport(_ archive: RecoveryArchive) async throws {
        if archive.version >= 2 {
            let support = try await call(["op": "backup_capabilities"], seed: Data(repeating: 0, count: 64))
            guard support["recovery_version"] as? Int == 2, archive.version < 3 || support["app_recovery_version"] as? Int == 1 else { throw BackupError.unsupportedFormat }
        }
    }
}
