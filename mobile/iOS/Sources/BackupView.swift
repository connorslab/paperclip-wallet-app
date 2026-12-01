import SwiftUI
import UniformTypeIdentifiers
import PaperclipMobile

struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw BackupError.invalidArchive }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

enum BackupPage { case overview, save, check }

struct BackupView: View {
    let engine: (any WalletBackupEngine)?
    var restoreOnly = false
    var page = BackupPage.overview
    @EnvironmentObject var store: WalletStore
    @Environment(\.scenePhase) private var phase
    @State private var recoveryKey = ""
    @State private var confirmation = ""
    @State private var restoreKey = ""
    @State private var document: BackupDocument?
    @State private var exporting = false
    @State private var importing = false
    @State private var restoring = false
    @State private var busy = false
    @State private var pending: RecoveryArchive?
    @State private var status = ""
    @State private var checkingFile = false
    @State private var exportOwner: String?
    @State private var exportGeneration = UUID()
    @State private var savedAt: Date?
    @State private var checkedAt: Date?
    private func loadDates() {
        savedAt = UserDefaults.standard.object(forKey: "backup.saved." + store.walletID) as? Date
        checkedAt = UserDefaults.standard.object(forKey: "backup.checked." + store.walletID) as? Date
    }

    private var title: String {
        if restoreOnly { return "Restore backup" }
        switch page { case .overview: return "Backup & recovery"; case .save: return "Save backup"; case .check: return "Check backup" }
    }
    private var recoverySummary: some View {
        WalletSection("Your recovery plan") {
            LabeledContent("Last file saved", value: savedAt?.formatted(date: .abbreviated, time: .shortened) ?? "Not recorded")
            LabeledContent("Last restore check", value: checkedAt?.formatted(date: .abbreviated, time: .shortened) ?? "Not recorded")
            Text("Recorded on this device. Your storage provider manages cloud upload.").font(.caption).foregroundStyle(PaperclipTheme.muted)
        }
    }
    private var backupScope: some View {
        DisclosureGroup("What this backup includes") {
            Text("Includes wallet keys, Ark data and unresolved payments linked to this wallet. After restoring, open Payment recovery on the Wallet tab and reconnect the original node to check its records. Older node or Bridge records without a wallet assignment stay on this device.")
            Text("Save a fresh backup after using Ark. A backup does not stop VTXO expiry; keep refreshing funds.")
        }.font(.caption).foregroundStyle(PaperclipTheme.muted)
    }
    private var actions: some View {
        WalletSection {
            NavigationLink { BackupView(engine: engine, page: .save) } label: {
                WalletNavigationRow("Save a backup", subtitle: "Encrypt your keys and Ark state", icon: "icloud.and.arrow.up")
            }.accessibilityIdentifier("backup-save")
            Divider()
            NavigationLink { BackupView(engine: engine, page: .check) } label: {
                WalletNavigationRow("Check a saved backup", subtitle: "Verify its file and recovery key", icon: "checkmark.shield")
            }.accessibilityIdentifier("backup-check")
            Divider()
            NavigationLink { BackupView(engine: engine, restoreOnly: true) } label: {
                WalletNavigationRow("Restore a backup", subtitle: "Add as a separate wallet", icon: "icloud.and.arrow.down")
            }.accessibilityIdentifier("backup-restore")
        }.buttonStyle(WalletNavigationButtonStyle())
    }
    @ViewBuilder private var content: some View {
        if restoreOnly {
            WalletSection("Restore as another wallet") {
                SecureField("Backup recovery key", text: $restoreKey).textInputAutocapitalization(.never).autocorrectionDisabled()
                Button("Choose backup file…") { checkingFile = false; importing = true }
                    .disabled(engine == nil || restoreKey.isEmpty || busy)
                Text("Existing wallets are never replaced. Keep the original wallet offline while using its restored copy.").font(.caption)
            }
        } else {
            switch page {
            case .overview:
                WalletColumns { recoverySummary } secondary: { actions }
            case .save:
                WalletSection("Encrypted wallet backup") {
                    Text("Save your wallet keys and Ark state to Files. Keep the recovery key separately; Paperclip cannot recover a lost key.")
                    if engine == nil { Text("Create or restore a wallet before preparing a backup.").foregroundStyle(.orange) }
                    LegacyPaymentAssignment(walletID: store.walletID, walletName: store.selectedProfile?.name ?? "this wallet", changed: clearExport)
                    Button("Prepare encrypted backup") { Task { await prepare() } }.disabled(engine == nil || busy)
                    if !recoveryKey.isEmpty {
                        Text("Store this recovery key separately:").font(.headline)
                        Text(recoveryKey).font(.system(.caption, design: .monospaced)).textSelection(.enabled).privacySensitive()
                        SecureField("Re-enter the saved recovery key", text: $confirmation).textInputAutocapitalization(.never).autocorrectionDisabled()
                        Button("Save encrypted file to Files…") { exporting = true }
                            .disabled(confirmation.trimmingCharacters(in: .whitespacesAndNewlines) != recoveryKey)
                    }
                    backupScope
                }
            case .check:
                WalletSection("Check a saved backup") {
                    SecureField("Backup recovery key", text: $restoreKey).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("Choose file to check…") { checkingFile = true; importing = true }.disabled(engine == nil || restoreKey.isEmpty || busy)
                    Text("Verifies the file and tests restoration without changing your wallets or moving funds.").font(.caption)
                }
            }
        }
        if !status.isEmpty { WalletSection { Text(status) } }
    }
    var body: some View {
        ScrollView { VStack(spacing: 20) { content }
            .walletPageContent(maxWidth: page == .overview && !restoreOnly ? 1120 : 680).textFieldStyle(WalletInputStyle())
        }.navigationTitle(title).walletPageBackground()
            .fileExporter(isPresented: $exporting, document: document, contentType: .data,
                defaultFilename: "Paperclip-\(Date().formatted(.iso8601.year().month().day())).pcbackup") { result in
                switch result {
                case .success:
                    if let exportOwner { UserDefaults.standard.set(Date(), forKey: "backup.saved." + exportOwner) }
                    loadDates()
                    status = "Encrypted file saved to your selected location. Cloud upload completion is managed by Files."
                case .failure: status = "Backup was not saved. Try again; keep your recovery key."
                }
                clearExport()
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.data]) { result in
                let key = restoreKey
                restoreKey = ""
                Task { await loadBackup(result, key: key) }
            }
            .confirmationDialog("Restore this wallet?", isPresented: $restoring) {
                Button("Restore as a new wallet") { Task { await restore() } }
                Button("Cancel", role: .cancel) { pending = nil }
            } message: {
                Text("Backup network: \(pending?.network ?? "unknown"). The native engine will validate recovery state before importing.")
            }
            .onAppear {
                loadDates()
                if page == .save {
                    LightningPaymentMonitor.shared.load(); LightningBridgeModel.shared.load(); LightningBridgeReceiveModel.shared.load()
                }
            }
            .onChange(of: store.walletID) { _, _ in clearExport(); restoreKey = ""; pending = nil; status = ""; loadDates() }
            .onChange(of: phase) { _, phase in
                if phase == .background { clearExport(); restoreKey = ""; pending = nil; restoring = false }
            }
    }
    @MainActor private func loadBackup(_ result: Result<URL, Error>, key: String) async {
        busy = true; defer { busy = false }
        let owner = store.walletID, checkOnly = checkingFile
        do {
            let url = try result.get()
            let archive = try await Task.detached {
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let file = try FileHandle(forReadingFrom: url)
                defer { try? file.close() }
                let data = try file.read(upToCount: EncryptedBackup.maximumBytes + 1) ?? Data()
                return try EncryptedBackup.open(data, recoveryKey: key)
            }.value
            guard phase == .active, owner == store.walletID else { return }
            if checkOnly {
                guard let engine else { throw BackupError.unsupportedFormat }
                let matches = try await engine.verifyRecoveryArchive(archive)
                guard phase == .active, owner == store.walletID else { return }
                if matches { UserDefaults.standard.set(Date(), forKey: "backup.checked." + owner); loadDates() }
                status = matches ? "Restore check passed for this wallet. Backup created " + archive.createdAt.formatted(date: .abbreviated, time: .shortened) + ". Recent payments may need a newer backup." : "Restore check passed, but this backup belongs to another wallet. No wallet was changed."
            } else { pending = archive; restoring = true }
        } catch { status = "Could not open backup. Check the file and recovery key. No wallet was changed." }
    }
    private func prepare() async {
        guard let engine else { return }
        busy = true; defer { busy = false }
        let owner = store.walletID, ticket = exportGeneration
        do {
            let archive = try await engine.exportRecoveryArchive()
            guard phase == .active, owner == store.walletID, ticket == exportGeneration else { return }
            exportOwner = owner
            let key = EncryptedBackup.generateRecoveryKey()
            document = BackupDocument(data: try EncryptedBackup.seal(archive, recoveryKey: key))
            recoveryKey = key; confirmation = ""
        } catch {
            guard ticket == exportGeneration else { return }
            clearExport(); status = "Could not create an encrypted backup. No file was exported."
        }
    }
    private func restore() async {
        guard let engine, let archive = pending else { return }
        busy = true; defer { busy = false; pending = nil }
        do {
            try await engine.restoreIntoEmptyWallet(archive)
            await store.load()
            status = "Recovery data imported. Open the Wallet tab to review restored payments and synchronize before spending."
        } catch { status = "Restore failed or an existing wallet prevented import. Check the native wallet status." }
    }
    private func clearExport() {
        exportGeneration = UUID()
        recoveryKey = ""; confirmation = ""; document = nil; exporting = false; exportOwner = nil
    }
}

struct RestoredPaymentSection: View {
    @EnvironmentObject private var store: WalletStore
    private var records: [AppPaymentReference] { store.restoredPaymentReferences }
    @State private var checking: AppPaymentReference?
    @State private var confirmation: AppPaymentReference?
    @State private var results: [AppPaymentReference: String] = [:]
    @State private var resolved = ""
    @State private var proofRecord: AppPaymentReference?
    @State private var proof = ""
    private struct NodeSelection: Identifiable {
        let id = UUID()
        let record: AppPaymentReference
        let config: LightningConnection
    }
    @State private var nodeSelection: NodeSelection?

    var body: some View {
        Group {
            if store.recoveryReadFailed {
                WalletSection("Payment recovery") {
                    Text("Unlock the device and reload the saved payment records.")
                    Button("Reload") { Task { await load() } }
                }
            } else if !records.isEmpty || !resolved.isEmpty {
                WalletSection("Payment recovery") {
                    if !resolved.isEmpty { Text(resolved).font(.subheadline) }
                    if !records.isEmpty {
                        DisclosureGroup("Review restored payments (\(records.count))") {
                            Text("Check each outcome with the original wallet, node or recipient before sending again.").font(.subheadline)
                            ForEach(records, id: \.self) { record in
                                VStack(alignment: .leading, spacing: 6) {
                                    Divider()
                                    Text(title(record.kind)).font(.headline)
                                    ForEach([record.paymentHash, record.txid, record.attemptID, record.nodeEndpoint].compactMap { $0 }, id: \.self) { value in
                                        Text(value).font(.caption.monospaced()).textSelection(.enabled).privacySensitive()
                                    }
                                    if let result = results[record] { Text(result).font(.subheadline) }
                                    if record.needsIndependentReview {
                                        Button("I verified the outcome…") { confirmation = record }.disabled(checking != nil)
                                    } else {
                                        if record.kind != .nodePayment || record.nodeEndpoint != nil {
                                            Button(checking == record ? "Checking…" : "Check status") { Task { await check(record) } }.disabled(checking != nil)
                                        }
                                        if record.nodeEndpoint == nil && record.kind != .walletWarning {
                                            Button("Assign original node…") {
                                                do {
                                                    let config = try LightningBridgeReceiveModel.shared.connection()
                                                    guard AppPaymentReference.isNodeOrigin(config.endpoint) else { throw ConnectionError.invalidEndpoint }
                                                    nodeSelection = NodeSelection(record: record, config: config)
                                                } catch { results[record] = "Connect the original node using its base URL in Lightning, then return here." }
                                            }
                                        }
                                        if record.kind == .bridgeSend {
                                            Button("Verify recipient payment proof…") { proofRecord = record; proof = "" }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .alert("Verify recipient payment proof", isPresented: Binding(get: { proofRecord != nil }, set: { if !$0 { proofRecord = nil; proof = "" } }), presenting: proofRecord) { record in
            SecureField("64-character payment preimage", text: $proof).textInputAutocapitalization(.never).autocorrectionDisabled()
            Button("Verify") {
                let matches = BridgeInvoice.verifies(preimage: proof, hash: record.paymentHash ?? "")
                proof = ""
                if matches {
                    var evidence = RecoveredPaymentEvidence(); evidence.verifiedBridgeSettlement = true
                    let owner = store.walletID
                    Task { await finish(record, owner: owner, evidence: evidence) }
                } else { results[record] = "The proof does not match this payment hash. The warning is still saved." }
            }
            Button("Cancel", role: .cancel) { proof = "" }
        } message: { _ in Text("Enter the preimage from the recipient’s payment receipt. Paperclip checks it locally.") }
        .confirmationDialog("Is this the original node?", isPresented: Binding(get: { nodeSelection != nil }, set: { if !$0 { nodeSelection = nil } }), presenting: nodeSelection) { selection in
            Button("Bind and check this node") {
                let owner = store.walletID
                Task {
                    do {
                        try await store.engine.bindRestoredNode(selection.record, profileID: owner, connection: selection.config)
                        await load()
                        if owner == store.walletID { await check(try selection.record.bindingOriginalNode(selection.config)) }
                    } catch { results[selection.record] = "The node or wallet changed. Review the original connection again." }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { selection in Text("\(selection.config.implementation.title)\n\(selection.config.endpoint)\nMatch this endpoint to the node used for the original payment.") }
        .confirmationDialog("Mark this payment as reviewed?", isPresented: Binding(get: { confirmation != nil }, set: { if !$0 { confirmation = nil } }), presenting: confirmation) { record in
            Button("I confirmed the final outcome") {
                let owner = store.walletID
                Task {
                    do { try await store.engine.acknowledgeRestoredReference(record, profileID: owner); await load() }
                    catch { store.recoveryReadFailed = true }
                }
            }
            Button("Keep for later", role: .cancel) {}
        } message: { _ in Text("Confirm only after checking the final outcome on the original wallet, node or with the recipient. This removes the restored warning.") }
    }

    private func title(_ kind: AppPaymentReference.Kind) -> String {
        switch kind {
        case .walletWarning: "Wallet payment"
        case .nodePayment: "Lightning node payment"
        case .bridgeSend: "Bridge payment"
        case .bridgeReceive: "Bridge receive"
        }
    }
    private func load() async { await store.loadRestoredPaymentReferences() }

    private func finish(_ record: AppPaymentReference, owner: String, evidence: RecoveredPaymentEvidence) async {
        guard let outcome = evidence.outcome(for: record.kind), owner == store.walletID else { return }
        do {
            try await store.engine.finishRestoredCheck(record, profileID: owner, evidence: evidence)
            resolved = outcome == .succeeded ? "\(title(record.kind)) confirmed." : "\(title(record.kind)) ended without completing."
            await load()
        } catch { store.recoveryReadFailed = true }
    }
    private func check(_ record: AppPaymentReference) async {
        guard checking == nil else { return }
        let owner = store.walletID
        checking = record; defer { checking = nil }
        var messages: [String] = []
        var evidence = RecoveredPaymentEvidence()
        if record.kind == .walletWarning {
            do { evidence.wallet = try await store.engine.checkRestoredWalletWarning(record, profileID: owner) }
            catch { messages.append("Synchronize the original wallet and check Activity.") }
        }
        if let token = record.bridgeStatusToken, let hash = record.paymentHash {
            do {
                let status = try await LightningBridgeModel.shared.client().status(hash: hash, token: token)
                evidence.bridgeFailed = status.failed
                if status.state == "settled" {
                    evidence.verifiedBridgeSettlement = BridgeInvoice.verifies(preimage: status.preimage ?? "", hash: hash)
                    messages.append(evidence.verifiedBridgeSettlement ? "Bridge settlement proof verified." : "Bridge settlement proof could not be verified.")
                } else if record.kind == .bridgeReceive {
                    messages.append(status.failed ? "The Bridge quote ended. Check the original node for receipt." : "The Bridge is still tracking this receive.")
                } else { messages.append("Bridge: " + status.title) }
            } catch { messages.append("Bridge status unavailable. Check the original Bridge connection.") }
        }
        if record.kind == .bridgeSend && evidence.verifiedBridgeSettlement {
            await finish(record, owner: owner, evidence: evidence)
            return
        }
        if let endpoint = record.nodeEndpoint, let implementation = record.nodeImplementation, let hash = record.paymentHash {
            do {
                let service = LightningBridgeReceiveModel.shared
                let config = try service.connection()
                guard config.endpoint == endpoint, config.implementation == implementation else { throw ConnectionError.invalidEndpoint }
                let node = try await service.node(config)
                if record.kind == .bridgeReceive {
                    let state = try await node.recoveredInvoice(hash: hash).state
                    guard try service.connection() == config else { throw ConnectionError.invalidEndpoint }
                    evidence.received = state == .paid ? .succeeded : (state == .ended ? .failed : nil)
                    messages.append("Original node invoice: " + state.rawValue + ".")
                } else {
                    let terminal: String?
                    if implementation == .lnd { terminal = try LNDStreamResponse.terminalState(await node.trackPayment(hash: hash), hash: hash) }
                    else { terminal = try LightningPaymentState.terminalState(in: await node.payments(hash: hash), hash: hash, implementation: implementation) }
                    guard try service.connection() == config else { throw ConnectionError.invalidEndpoint }
                    evidence.node = terminal == "succeeded" ? .succeeded : (terminal == "failed" ? .failed : nil)
                    if let terminal { messages.append("Original node payment: " + terminal + ".") }
                }
            } catch { messages.append("Reconnect the original node and check its payment history.") }
        } else if record.kind == .bridgeSend, let hash = record.paymentHash {
            do {
                let funding = try await store.engine.inspectRestoredBridgeFunding(hash: hash, profileID: owner)
                evidence.wallet = funding
            } catch { messages.append("Check the original funding wallet.") }
        }
        guard owner == store.walletID, !Task.isCancelled else { return }
        if evidence.outcome(for: record.kind) != nil {
            await finish(record, owner: owner, evidence: evidence)
        } else {
            if record.kind == .bridgeSend && (evidence.node == .succeeded || evidence.wallet == .succeeded) {
                messages.append("Funding confirmed. Recipient settlement still needs verification.")
            }
            messages.append("Final outcome unknown. The warning remains saved.")
            results[record] = messages.joined(separator: "\n")
        }
    }
}

private struct LegacyPaymentAssignment: View {
    let walletID: String
    let walletName: String
    let changed: () -> Void
    @ObservedObject private var payments = LightningPaymentMonitor.shared
    @ObservedObject private var sends = LightningBridgeModel.shared
    @ObservedObject private var receives = LightningBridgeReceiveModel.shared
    @State private var chosen: OldPayment?
    @State private var status = ""

    private struct OldPayment: Identifiable {
        let kind: AppPaymentReference.Kind
        let hash: String
        var id: String { kind.rawValue + hash }
        var title: String {
            switch kind {
            case .nodePayment: "Node payment"
            case .bridgeSend: "Bridge payment"
            default: "Bridge receive"
            }
        }
    }
    private var unassigned: [OldPayment] {
        var list = [OldPayment]()
        if let node = payments.pending, node.walletID == nil { list.append(OldPayment(kind: .nodePayment, hash: node.hash)) }
        list += sends.records.filter { $0.walletID == nil && $0.submitted && !$0.canStartAnother }.map { OldPayment(kind: .bridgeSend, hash: $0.id) }
        list += receives.records.filter { $0.walletID == nil && $0.needsRecovery }.map { OldPayment(kind: .bridgeReceive, hash: $0.id) }
        return list
    }
    var body: some View {
        Group {
            if !unassigned.isEmpty {
                Text("Earlier payments without an assigned wallet stay on this device. Select each payment that belongs in this wallet’s backup.").font(.subheadline)
                ForEach(unassigned) { record in
                    Button { chosen = record } label: {
                        VStack(alignment: .leading) {
                            Text(record.title)
                            Text(record.hash).font(.caption.monospaced()).lineLimit(1).truncationMode(.middle)
                        }
                    }
                }
                if !status.isEmpty { Text(status).font(.caption) }
            }
        }
        .confirmationDialog("Include this payment in \(walletName)?", isPresented: Binding(get: { chosen != nil }, set: { if !$0 { chosen = nil } }), presenting: chosen) { record in
            Button("Assign to this wallet") {
                do {
                    switch record.kind {
                    case .nodePayment: try payments.assignWallet(walletID, hash: record.hash)
                    case .bridgeSend:
                        guard sends.records.contains(where: { $0.id == record.hash && $0.walletID == nil && $0.submitted && !$0.canStartAnother }) else { throw BridgeError.invalidQuote }
                        try sends.update(record.hash) { $0.walletID = walletID }
                    case .bridgeReceive: try receives.assignWallet(walletID, hash: record.hash)
                    case .walletWarning: return
                    }
                    changed(); status = ""
                } catch { status = "The payment changed. Check its current status and try again." }
            }
            Button("Cancel", role: .cancel) {}
        } message: { record in Text("Match this payment hash in the original wallet or node before assigning it.\n\(record.hash)") }
    }
}
