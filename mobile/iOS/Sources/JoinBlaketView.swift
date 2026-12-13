import SwiftUI
import PaperclipMobile

private struct JarBondFunding {
    let address: String
    let month: String
    let coins: [JoinBlaketJarCoin]
    var total: UInt64 { coins.reduce(0) { $0 + $1.value } }
}

private struct JarsSendView: View {
    let jar: JoinBlaketJar
    let wallet: String
    let previewOnly: Bool
    var bond: JarBondFunding? = nil
    var withdrawal: JoinBlaketBondCoin? = nil
    let prepare: (JoinBlaketSendDraft) async throws -> JoinBlaketSendReview
    let commit: (JoinBlaketSendReview, JoinBlaketSendDraft) async throws -> JoinBlaketPayment
    let discard: (String) async throws -> JoinBlaketPayment
    let activity: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var scanningRecipient = false
    @State private var destination = ""
    @State private var amount = ""
    @State private var rate = "1"
    @State private var feeLimit = "1000"
    @State private var coinjoin = false
    @State private var busy = false
    @State private var attempted = false
    @State private var submitting = false
    @State private var draft: JoinBlaketSendDraft?
    @State private var review: JoinBlaketSendReview?
    @State private var result: JoinBlaketPayment?
    @State private var message: String?
    @State private var task: Task<Void, Never>?
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let review, let draft, result == nil {
                        WalletSection(draft.bondOutpoint != nil ? "Review bond withdrawal" : draft.bondLocktime == nil ? "Review jar payment" : "Review bond funding") {
                            PaymentReviewHero(amount: "\((review.payment.quote?.amount_sat ?? draft.amountSat).formatted()) sats", source: jar.name, caption: draft.bondOutpoint != nil || draft.bondLocktime == nil ? "Recipient receives" : "Amount to lock")
                            LabeledContent("From", value: jar.name)
                            LabeledContent("Payment type", value: draft.bondOutpoint != nil ? "Bond withdrawal" : draft.bondLocktime != nil ? "Bond funding" : draft.coinjoin ? "CoinJoin" : "Direct · no CoinJoin")
                            if let q = review.payment.quote {
                                if draft.coinjoin {
                                    WalletReviewDetail(title: "Maker fees", value: "\((q.maker_fee_sat ?? 0).formatted()) sats")
                                    WalletReviewDetail(title: "Your mining fee", value: "\((q.mining_fee_sat ?? 0).formatted()) sats")
                                    Text("With \(q.maker_count ?? 0) makers · sent through your Jam node").font(.caption)
                                    Text("CoinJoin does not use RBF. Discarding a review may leave coins reserved briefly.").font(.caption).foregroundStyle(PaperclipTheme.muted)
                                } else { WalletReviewDetail(title: "Mining fee", value: "\(q.fee_sat.formatted()) sats") }
                                WalletReviewDetail(title: "Total debit", value: "\(q.total_sat.formatted()) sats", emphasized: true)
                            }
                            if draft.bondLocktime != nil, let q = review.payment.quote {
                                WalletReviewDetail(title: "Bond unlock date", value: q.bondUnlockDescription)
                                Text(draft.bondOutpoint != nil ? "Withdraws this entire bond, less the mining fee. This bond will no longer support your maker." : "These coins cannot be spent before the unlock date. Bond funding is public; earnings are not guaranteed.").font(.caption)
                                if let point = draft.bondOutpoint { Text(point).font(.caption.monospaced()).textSelection(.enabled) }
                            }
                            Text(draft.destination).font(.footnote.monospaced()).textSelection(.enabled)
                            Text("Wallet: \(wallet)").font(.caption).foregroundStyle(PaperclipTheme.muted)
                            Text("Review expires \(Date(timeIntervalSince1970: Double(review.expires)), style: .time)").font(.caption)
                            Button(draft.bondOutpoint != nil ? "Withdraw bond" : draft.bondLocktime == nil ? "Send payment" : "Fund bond") { run { submitting = true; self.review = nil; result = try await commit(review, draft) } }
                                .buttonStyle(WalletPrimaryButtonStyle())
                            Button("Discard unsent review", role: .cancel) { run { _ = try await discard(draft.id); self.review = nil; self.draft = nil; attempted = false } }
                        }
                    } else if let result {
                        WalletSection(result.state.label) {
                            Text(result.state == .submitted ? "The transaction was submitted. Confirmation is still pending." : "The payment may have reached the network. Check its status before another action.")
                            Button("View payment activity", action: activity).buttonStyle(WalletPrimaryButtonStyle())
                        }
                    } else if busy && attempted {
                        WalletSection(submitting ? "Submitting payment" : draft?.coinjoin == true ? "Preparing CoinJoin" : "Preparing payment") {
                            Text(submitting ? "Waiting for your Jam node. Keep this screen open; the payment will not be sent again automatically." : draft?.coinjoin == true ? "Finding participants and checking the exact fees. This can take up to three minutes. Nothing is broadcast until you review and send." : "Checking the recipient, coins and fees before review.")
                        }
                    } else if attempted {
                        WalletSection("Check payment activity") {
                            Text("A request was started. Its saved state must be checked before creating another payment.")
                            Button("View payment activity", action: activity).buttonStyle(WalletPrimaryButtonStyle())
                        }
                    } else {
                        WalletSection(withdrawal != nil ? "Withdraw fidelity bond" : "\(bond == nil ? "Send" : "Fund") from \(jar.name)") {
                            if let bond {
                                Text("Unlocks \(bond.month)-01 at 00:00 UTC. Back up your Jam wallet first; these coins will be locked.").font(.subheadline)
                                LabeledContent("Selected coins", value: "\(bond.coins.count)")
                                LabeledContent("Total before mining fee", value: "\(bond.total.formatted()) sats")
                                Text("The mining fee comes out of this total. The review shows the exact amount to lock.").font(.caption)
                                Text(bond.address).font(.footnote.monospaced())
                            } else {
                                TextField("XBT address", text: $destination).textInputAutocapitalization(.never).autocorrectionDisabled()
                                Button { scanningRecipient = true } label: {
                                    Label("Scan recipient", systemImage: "qrcode.viewfinder")
                                }.accessibilityIdentifier("jars-scan-recipient")
                            }
                            if let withdrawal {
                                LabeledContent("Bond value", value: "\(withdrawal.value_sat.formatted()) sats").accessibilityIdentifier("jars-withdraw-value")
                                LabeledContent("Unlock date", value: withdrawal.unlockDescription)
                                Text("Withdraws the entire bond, less the mining fee. Your node checks maturity again before sending.").font(.caption)
                            } else if bond == nil { TextField("Amount (sats)", text: $amount).keyboardType(.numberPad) }
                            if bond == nil && withdrawal == nil { Toggle("CoinJoin", isOn: $coinjoin).accessibilityIdentifier("jars-send-coinjoin")
                            Text(coinjoin ? "Pay with other participants. Review maker and mining fees before sending. If CoinJoin is unavailable, no direct payment is made." : "Direct payment. This transaction will not use CoinJoin.")
                                .font(.caption).foregroundStyle(PaperclipTheme.muted) }
                            LabeledContent("Mining rate (sat/vB)") { TextField("1", text: $rate).keyboardType(.numberPad).multilineTextAlignment(.trailing) }
                            LabeledContent("Maximum total fees (sats)") { TextField("1000", text: $feeLimit).keyboardType(.numberPad).multilineTextAlignment(.trailing) }
                            Button("Review payment") {
                                run {
                                    guard let sats = withdrawal?.value_sat ?? bond?.total ?? UInt64(amount), let rate = UInt64(rate), rate <= 10000, let maxFee = UInt64(feeLimit) else { throw JoinBlaketError.invalidResponse }
                                    let value = try JoinBlaketSendDraft(jar: jar.id, destination: bond?.address ?? destination.trimmingCharacters(in: .whitespacesAndNewlines), amountSat: sats, feeRateMillisatVb: rate * 1000, maxFeeSat: maxFee, coinjoin: coinjoin, bondLocktime: try withdrawal?.locktime ?? bond.map { try JoinBlaketBond.locktime(month: $0.month) }, bondOutpoint: withdrawal?.outpoint, fundingInputs: bond?.coins.map(\.utxo))
                                    submitting = false; draft = value; attempted = true
                                    review = try await prepare(value)
                                }
                            }.buttonStyle(WalletPrimaryButtonStyle()).disabled(previewOnly)
                        }
                    }
                    if busy { ProgressView().frame(maxWidth: .infinity) }
                    if let message { Text(message).font(.subheadline) }
                }.walletPageContent().id("jar-send-content").textFieldStyle(WalletInputStyle()).disabled(busy)
            }.walletPageBackground().navigationTitle(withdrawal != nil ? "Withdraw bond" : bond == nil ? "Jar payment" : "Fund fidelity bond").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
                .fullScreenCover(isPresented: $scanningRecipient) {
                    QRScannerView(title: "Scan recipient", instruction: withdrawal == nil ? "Scan an XBT address or payment request." : "Scan an address without an amount. The entire bond is withdrawn.") { frame in
                        guard !busy, !attempted, bond == nil, review == nil else { return (true, "") }
                        do {
                            let payment = try PaymentInput.onchainRecipient(frame, sweep: withdrawal != nil)
                            destination = payment.destination
                            amount = payment.amountSat.map { String($0) } ?? ""
                            message = "Check the recipient and amount before reviewing."
                            return (true, "")
                        } catch {
                            return (false, withdrawal == nil ? "Scan an on-chain XBT payment." : "Scan an address without an amount.")
                        }
                    }
                }
                .onDisappear { task?.cancel() }
                .onChange(of: review?.payment.id) { _, _ in proxy.scrollTo("jar-send-content", anchor: .top) }
        }
    }
    private func run(_ action: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }; busy = true; message = nil
        task = Task { @MainActor in
            defer { busy = false }
            do { try await action() } catch { message = error.localizedDescription }
        }
    }
}

@MainActor private final class JoinBlaketModel: ObservableObject {
    @Published var connection = JoinBlaketConnection()
    @Published var wallets: [String] = []
    @Published var selectedWallet = ""
    @Published var jars: [JoinBlaketJar] = []
    @Published var session: JoinBlaketSession? {
        didSet { statusCheckedAt = session == nil ? nil : Date() }
    }
    @Published var statusCheckedAt: Date?
    func hasCurrentMakerStatus(at date: Date) -> Bool {
        guard let statusCheckedAt else { return false }
        return (-30...120).contains(date.timeIntervalSince(statusCheckedAt))
    }
    @Published var busy = false
    @Published var message: String?
    @Published var address: String?
    @Published var coins: [JoinBlaketJarCoin] = []
    @Published var bondInventory: JoinBlaketBondInventory?
    @Published var previewOnly = false
    @Published var needsRefresh = false
    private var client: JoinBlaketClient?
    @Published private(set) var authorizationRevision: UInt64 = 0
    private var authorization: JoinBlaketAuthorization? {
        didSet { authorizationRevision &+= 1 }
    }
    @Published var pairingStage: String?
    @Published var pairingStartingTor = false
    @Published var paired = false
    @Published var canSend = true
    @Published private(set) var savedPairing = false
    private var attemptedRestore = false
    private var pairingAccount: String {
#if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("-jam-reconnect-test") { return "jars-pairing-relaunch-test" }
#endif
        return "jars-pairing-v1"
    }
    func restorePairing(retry: Bool = false) async throws {
        guard session == nil, retry || !attemptedRestore else { return }
        attemptedRestore = true
        guard let data = try WalletKeychain.read(pairingAccount) else { savedPairing = false; return }
        savedPairing = true
        guard let text = String(data: data, encoding: .utf8), (try? JoinBlaketPairing(text: text)) != nil else {
            throw WalletFailure(message: "Your saved Jars pairing is invalid or expired. Create a new pairing code on your host.")
        }
        try await pair(text, save: false)
    }
    func autoRestore() async {
        guard !attemptedRestore, !busy else { return }
        busy = true
        defer { busy = false }
        do { try await restorePairing() }
        catch {
            if Task.isCancelled { attemptedRestore = false }
            else { message = error.localizedDescription }
        }
    }
    func pair(_ text: String, save: Bool = true) async throws {
        let pairing = try JoinBlaketPairing(text: text)
        var resolved = pairing.connection
        pairingStage = "Verifying Jars connection…"; pairingStartingTor = resolved.useTor
        defer { pairingStage = nil; pairingStartingTor = false }
        if resolved.useTor { resolved.torProxy = try await EmbeddedTor.shared.proxy(for: resolved.torProxy) }
        pairingStartingTor = false
        pairingStage = "Checking Jars wallet…"
        let candidate = try JoinBlaketClient(connection: resolved, pairing: pairing)
        let auth = try pairing.authorization()
        let current = try await candidate.status(auth)
        let snapshot = try await Self.inventory(candidate.coins(auth))
        try Task.checkCancellation()
        if save { try WalletKeychain.save(Data(text.utf8), account: pairingAccount); savedPairing = true }
        client = candidate; authorization = auth; selectedWallet = pairing.wallet
        session = current; jars = snapshot.jars; coins = snapshot.coins; paired = true; canSend = pairing.canSend; needsRefresh = false
        address = nil; bondInventory = nil
    }
    func forgetPairing() throws {
        try WalletKeychain.delete(pairingAccount)
        savedPairing = false; attemptedRestore = true
        client = nil; authorization = nil; session = nil; jars = []; coins = []; paired = false; canSend = true
        selectedWallet = ""; wallets = []; address = nil; bondInventory = nil
    }
    func perform(_ action: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }; busy = true; message = nil
        Task { defer { busy = false }; do { try await action() } catch { message = error.localizedDescription } }
    }
    func connect() async throws {
        paired = false; canSend = true
        session = nil; authorization = nil; jars = []; coins = []; address = nil; wallets = []; bondInventory = nil
        var resolved = connection
        if resolved.useTor { resolved.torProxy = try await EmbeddedTor.shared.proxy(for: resolved.torProxy) }
        let candidate = try JoinBlaketClient(connection: resolved)
        wallets = try await candidate.wallets()
        client = candidate; selectedWallet = wallets.first ?? ""
        if wallets.isEmpty { message = "Create a separate wallet in Jam, then refresh this connection." }
    }
    func unlock(password: String, passphrase: String) async throws {
        guard let client else { return }
        authorization = try await client.unlock(wallet: selectedWallet, password: password, passphrase: passphrase)
        try await refresh()
    }
    func refresh() async throws {
        guard let client, let authorization else { return }
        needsRefresh = true
        statusCheckedAt = nil
        let revision = authorizationRevision
        let current = try await client.status(authorization)
        let snapshot = try await Self.inventory(client.coins(authorization))
        guard revision == authorizationRevision else { throw JoinBlaketError.sessionExpired }
        jars = snapshot.jars; coins = snapshot.coins; session = current; needsRefresh = false
    }
    private static func inventory(_ response: Data) async throws -> (jars: [JoinBlaketJar], coins: [JoinBlaketJarCoin]) {
        struct Raw: Decodable { let utxos: [JoinBlaketJarCoin] }
        struct Normalized: Decodable { let jars: [JoinBlaketJar] }
        let normalized = try await NativeWallet.shared.joinBlaketJars(response)
        let decoder = JSONDecoder()
        let jars = try decoder.decode(Normalized.self, from: JSONSerialization.data(withJSONObject: normalized)).jars
        return (jars, try decoder.decode(Raw.self, from: response).utxos.filter(\.canFundBond))
    }
    func payments() async throws -> [JoinBlaketPayment] {
#if DEBUG
        if previewOnly { return [try previewPayment()] }
#endif
        guard let client, let authorization else { throw JoinBlaketError.sessionExpired }
        return try await client.payments(authorization)
    }
    func checkPayment(_ id: String) async throws -> JoinBlaketPayment {
#if DEBUG
        if previewOnly {
            previewRecoveryChecks += 1
            if previewRecoveryChecks == 1 { throw URLError(.timedOut) }
            return try previewPayment()
        }
#endif
        guard let client, let authorization else { throw JoinBlaketError.sessionExpired }
        return try await client.checkPayment(id: id, authorization: authorization)
    }
    func market(_ amount: UInt64) async throws -> (session: JoinBlaketSession, market: JoinBlaketMarket) {
#if DEBUG
        if previewOnly {
            let now = Int64(Date().timeIntervalSince1970)
            let rows: [[String: Any]] = (0..<12).map { i in
                ["id": i, "maker": "J5Synthetic\(i)", "fee": "100", "relative": false,
                 "min_sat": 27300, "max_sat": 1000000 + i, "fee_sat": 100,
                 "mining_contribution_sat": 0, "bond_verified": i % 2 == 0]
            }
            let data = try JSONSerialization.data(withJSONObject: ["amount_sat": amount, "fetched_at": now, "book_updated_at": now, "status": "fresh", "maker_count": 6, "median_fee_sat": "100", "offers": rows, "excluded_offer_count": 0])
            let value = try JSONDecoder().decode(JoinBlaketMarket.self, from: data)
            try value.validate(amount: amount)
            guard let session else { throw JoinBlaketError.sessionExpired }
            return (session, value)
        }
#endif
        guard !previewOnly, let client, let authorization else { throw JoinBlaketError.sessionExpired }
        return try await client.marketWithSession(amount: amount, authorization: authorization)
    }
    func prepareSend(_ draft: JoinBlaketSendDraft) async throws -> JoinBlaketSendReview {
        guard !previewOnly, canSend, let client, let authorization else { throw JoinBlaketError.sessionExpired }
        needsRefresh = true
        return try await client.prepareSend(draft, authorization: authorization)
    }
    func commitSend(_ review: JoinBlaketSendReview, _ draft: JoinBlaketSendDraft) async throws -> JoinBlaketPayment {
        guard !previewOnly, canSend, let client, let authorization else { throw JoinBlaketError.sessionExpired }
        return try await client.commitSend(review, draft: draft, authorization: authorization)
    }
    func discardPayment(_ id: String) async throws -> JoinBlaketPayment {
        guard !previewOnly, let client, let authorization else { throw JoinBlaketError.sessionExpired }
        return try await client.discardPayment(id: id, authorization: authorization)
    }
    func receive(_ jar: JoinBlaketJar) async throws {
        guard let client, let authorization else { return }
        address = try await client.receiveAddress(jar: jar.id, authorization: authorization)
    }
    func loadBonds() async throws {
        guard let client, let authorization else { throw JoinBlaketError.sessionExpired }
        bondInventory = nil
        bondInventory = try await client.bonds(authorization)
    }
    func prepareBond(month: String) async throws -> String {
#if DEBUG
        if previewOnly { return "bcrt1qsyntheticrecipient" }
#endif
        guard canSend, let client, let authorization else { throw JoinBlaketError.sessionExpired }
        return try await client.bondAddress(month: month, authorization: authorization)
    }
    func maker(start: Bool, minimum: UInt64, fee: UInt64, relativeFee: String? = nil) async throws {
        guard let client, let authorization else { return }
        needsRefresh = true
        statusCheckedAt = nil
        if start { try await client.startMaker(minimumSat: minimum, feeSat: fee, authorization: authorization, relativeFee: relativeFee) }
        else { try await client.stopMaker(authorization: authorization) }
        try await refresh()
    }
    func makerCapacity(minimum: UInt64, fee: UInt64, relativeFee: String?) async throws -> JoinBlaketMakerCapacity? {
        guard let client, let authorization else { throw JoinBlaketError.sessionExpired }
        return try await client.makerCapacity(minimumSat: minimum, feeSat: fee, authorization: authorization, relativeFee: relativeFee)
    }
#if DEBUG
    private var previewRecoveryChecks = 0
    private func previewPayment() throws -> JoinBlaketPayment {
        let data = try JSONSerialization.data(withJSONObject: ["id": String(repeating: "a", count: 64),
            "state": previewRecoveryChecks > 1 ? "submitted" : "unknown",
            "quote": ["wallet": "UI fixture · no live funds", "jar": 2, "purpose": "send",
                "destination": "bc1qsyntheticdestination", "txid": String(repeating: "b", count: 64),
                "amount_sat": 20000, "fee_sat": 140, "total_sat": 20140]])
        return try JSONDecoder().decode(JoinBlaketPayment.self, from: data)
    }
    func preview() async throws {
        previewOnly = true
        selectedWallet = "UI test fixture · no live funds"
        if ProcessInfo.processInfo.arguments.contains("-jam-bond-withdraw-preview") {
            let fixture: [String: Any] = ["wallet": selectedWallet, "identity": "xbt-regtest:" + String(repeating: "c", count: 64), "chain_time": 1800000001,
                "bonds": [["outpoint": String(repeating: "1", count: 64) + ":0", "value_sat": 20000, "locktime": 1800000000, "confirmations": 6, "frozen": false, "signable": true]]]
            bondInventory = try JSONDecoder().decode(JoinBlaketBondInventory.self, from: JSONSerialization.data(withJSONObject: fixture))
        }
        let rows: [[String: Any]] = [
            ["utxo": String(repeating: "00", count: 32) + ":0", "value": 200000, "mixdepth": ProcessInfo.processInfo.arguments.contains("-jam-bond-funding-preview") ? 3 : 0, "confirmations": 6, "frozen": false],
            ["utxo": String(repeating: "00", count: 32) + ":1", "value": 75000, "mixdepth": 1, "confirmations": 0, "frozen": false],
        ]
        let snapshot = try await Self.inventory(JSONSerialization.data(withJSONObject: ["utxos": rows]))
        jars = snapshot.jars; coins = snapshot.coins
        let makerPreview = ProcessInfo.processInfo.arguments.contains("-jam-maker-listing-preview")
        session = try JSONDecoder().decode(JoinBlaketSession.self, from: JSONSerialization.data(withJSONObject: [
            "session": true, "maker_running": makerPreview, "nickname": "J5Synthetic11",
            "coinjoin_in_process": false, "wallet_name": selectedWallet, "rescanning": false]))
    }
#endif
}

struct JoinBlaketView: View {
    var connectionActive = true
    private enum MakerPage: String, Hashable {
        case settings = "Maker settings", market = "Order book", bond = "Fidelity bond", guide = "How earning works"
    }
    @State private var makerPage: MakerPage?
    @State private var editTerms = false
    @State private var reviewedCapacity: JoinBlaketMakerCapacity?
    @Environment(\.scenePhase) private var scenePhase
    @State private var overviewVisible = false
    @State private var visibleTool: MakerPage?
    private struct SendContext: Identifiable {
        let id = UUID()
        let jar: JoinBlaketJar
        var bond: JarBondFunding? = nil
        var withdrawal: JoinBlaketBondCoin? = nil
    }
    @State private var sendContext: SendContext?
    @State private var openSendActivity = false

    @StateObject private var model = JoinBlaketModel()
    @ObservedObject private var pairingTor = EmbeddedTor.shared
    @State private var password = ""
    @State private var passphrase = ""
    @State private var selectedJar: UInt8 = 0
    @State private var minimum = "100000"
    @State private var makerFee = "100"
    @State private var relativeMode = false
    @State private var relativeRate = "0.00005"
    @State private var comparisonAmount = "100000"
    @State private var market: JoinBlaketMarket?
    @State private var marketNickname: String?
    @State private var marketUnavailable = false
    @State private var confirmMaker = false
    @State private var reviewingStop = false
    @State private var showPayments = false
    @State private var bondJar: UInt8?
    @State private var bondInputs: Set<String> = []
    @State private var bondMonth = ""
    @State private var bondYear = Calendar(identifier: .gregorian).component(.year, from: Date())
    @State private var bondNumber = 0
    @State private var pairingText = ""
    @State private var pairingReview: JoinBlaketPairing?
    @State private var scanningPairing = false
    @AppStorage("displayUnit") private var unit: BitcoinUnit = .sats
    private let colors: [Color] = [.orange, .blue, .red, .brown, .purple]
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if model.session == nil {
                    WalletSection {
                        Label("JoinBlaket", systemImage: "shuffle").font(.headline)
                        Text("Pair with Paperclip on your server to manage five jars and earn as a maker.").foregroundStyle(PaperclipTheme.muted)
                    }
                    pairingSetup
                    DisclosureGroup("Connect to a separate Jam server") { connection }
                } else {
                    connectedContent
                }
                if model.busy {
                    ProgressView(model.pairingStartingTor ? pairingTor.status : (model.pairingStage ?? "Working…"))
                        .frame(maxWidth: .infinity).accessibilityIdentifier("jars-connection-progress")
                }
                if let message = model.message { Text(message).font(.subheadline).textSelection(.enabled) }
            }.walletPageContent()
        }.walletPageBackground().navigationTitle("Jars").navigationBarTitleDisplayMode(.inline)
            .onAppear { overviewVisible = true; refreshConnectedJars() }
            .onDisappear { overviewVisible = false }
            .task(id: shouldRestore) {
                if shouldRestore { await model.autoRestore() }
            }
            .onChange(of: scenePhase) { _, phase in
                guard !model.previewOnly else { return }
                if phase == .background {
                    model.statusCheckedAt = nil
                    market = nil; marketNickname = nil; marketUnavailable = false
                } else if phase == .active {
                    if visibleTool == .market { refreshMarket() }
                    else if overviewVisible || visibleTool != nil { refreshConnectedJars() }
                }
            }
            .onChange(of: connectionActive) { _, active in
                if active && scenePhase == .active {
                    if visibleTool == .market { refreshMarket() } else { refreshConnectedJars() }
                }
            }
            .onChange(of: comparisonAmount) { _, _ in market = nil; marketUnavailable = false }
            .onChange(of: model.connection.endpoint) { _, _ in closeSessionPages() }
            .onChange(of: model.selectedWallet) { _, _ in closeSessionPages() }
            .onChange(of: model.authorizationRevision) { _, _ in closeSessionPages() }
            .onChange(of: makerPage) { _, _ in confirmMaker = false; reviewedCapacity = nil; editTerms = false }
            .onChange(of: minimum) { _, _ in reviewedCapacity = nil }
            .onChange(of: relativeMode) { _, _ in reviewedCapacity = nil }
            .onChange(of: relativeRate) { _, _ in reviewedCapacity = nil }
            .onChange(of: makerFee) { _, _ in reviewedCapacity = nil }
            .disabled(model.busy)
            .navigationDestination(item: $makerPage) { toolPage($0) }
            .sheet(item: $sendContext, onDismiss: { if openSendActivity { openSendActivity = false; showPayments = true } }) { context in
                NavigationStack {
                    JarsSendView(jar: context.jar, wallet: model.selectedWallet, previewOnly: model.previewOnly, bond: context.bond, withdrawal: context.withdrawal,
                        prepare: model.prepareSend, commit: model.commitSend, discard: model.discardPayment,
                        activity: { openSendActivity = true; sendContext = nil })
                }
            }
            .sheet(isPresented: $showPayments) {
                JoinBlaketRecoveryView(load: model.payments, check: model.checkPayment, discard: discardAction)
            }
            .fullScreenCover(isPresented: $scanningPairing) {
                QRScannerView { value in
                    do { pairingReview = try JoinBlaketPairing(text: value); pairingText = value }
                    catch { model.message = "Scan a current Paperclip Jars pairing code." }
                }
            }
#if DEBUG
            .task {
#if targetEnvironment(simulator)
                if ProcessInfo.processInfo.arguments.contains("-jam-reconnect-test"),
                   let text = ProcessInfo.processInfo.environment["PAPERCLIP_SYNTHETIC_PAIRING"] {
                    // Isolate the simulator's test account. The real verification button saves it.
                    do {
                        try model.forgetPairing()
                        pairingReview = try JoinBlaketPairing(text: text); pairingText = text
                    } catch { model.message = error.localizedDescription }
                }
#endif
                if ProcessInfo.processInfo.arguments.contains("-joinblaket-preview") {
                    do {
                        try await model.preview()
                        if ProcessInfo.processInfo.arguments.contains("-jam-bond-funding-preview") {
                            bondYear = 2099; bondNumber = 12; updateBondMonth()
                        }
                        showPayments = ProcessInfo.processInfo.arguments.contains("-jam-recovery-preview") } catch { model.message = error.localizedDescription }
                }
            }
#endif

    }
    private func closeSessionPages() {
        // A dismissed send must not reopen history for a replacement session.
        openSendActivity = false; showPayments = false; sendContext = nil
        makerPage = nil; market = nil; marketUnavailable = false
        bondJar = nil; bondInputs.removeAll()
        confirmMaker = false
    }
    private func refreshConnectedJars() {
        guard connectionActive, !model.previewOnly, model.session != nil, scenePhase == .active else { return }
        model.perform { try await model.refresh() }
    }
    private var shouldRestore: Bool {
#if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("-build61-preview") &&
           !ProcessInfo.processInfo.arguments.contains("-jam-reconnect-test") { return false }
#endif
        return connectionActive && scenePhase == .active && overviewVisible && model.session == nil
    }
    private var discardAction: ((String) async throws -> JoinBlaketPayment)? {
        guard model.canSend else { return nil }
        return { id in try await model.discardPayment(id) }
    }
    @ViewBuilder private var connectedContent: some View {
        WalletSection {
            HStack {
                Label("CoinJoin balance", systemImage: "shuffle").foregroundStyle(PaperclipTheme.muted)
                Spacer()
                Text("Experimental").font(.caption).foregroundStyle(PaperclipTheme.muted)
            }
            Text(unit.display(model.jars.reduce(UInt64(0)) { $0 + $1.total_sat })).font(.largeTitle.bold()).monospacedDigit()
            Text(model.selectedWallet).font(.subheadline).foregroundStyle(PaperclipTheme.muted)
            if model.paired {
                Text("Paired with your Paperclip host").font(.caption).foregroundStyle(PaperclipTheme.muted)
                Button("Forget this connection", role: .destructive) { model.perform { try model.forgetPairing() } }
            }
        }
        HStack {
            Text("Your jars").font(.title2.bold())
            Text("\(Int(selectedJar) + 1) of 5").font(.caption.monospacedDigit()).foregroundStyle(PaperclipTheme.muted)
            Spacer()
            Button { model.perform { try await model.refresh() } } label: { Image(systemName: "arrow.clockwise") }.accessibilityLabel("Refresh jars")
        }
        jarPicker
        Button { showPayments = true } label: {
            Label("Jars payment activity", systemImage: "clock.arrow.circlepath")
        }.disabled(model.previewOnly)
        WalletColumns {
            if let jar = model.jars.first(where: { $0.id == selectedJar }) {
                WalletSection(jar.name) {
                    LabeledContent("Confirmed", value: unit.display(jar.confirmed_sat))
                    if jar.pending_sat > 0 { LabeledContent("Pending", value: unit.display(jar.pending_sat)) }
                    if jar.frozen_sat > 0 { LabeledContent("Frozen", value: unit.display(jar.frozen_sat)) }
                    if jar.bond_sat > 0 { LabeledContent("Fidelity bonds", value: unit.display(jar.bond_sat)) }
                    Button { sendContext = SendContext(jar: jar) } label: { Label("Send from \(jar.name)", systemImage: "arrow.up.right").frame(maxWidth: .infinity) }
                        .buttonStyle(WalletPrimaryButtonStyle()).disabled(!model.canSend)
                    if !model.canSend { Text("This pairing manages jars. Sending requires a payment-authorized connection.").font(.caption).foregroundStyle(PaperclipTheme.muted) }
                    Button { model.perform { try await model.receive(jar) } } label: { Label("Receive into \(jar.name)", systemImage: "arrow.down.left").frame(maxWidth: .infinity) }.modifier(GlassAction()).disabled(model.previewOnly)
                    if let address = model.address {
                        ReceiveCode(value: address).frame(maxWidth: .infinity)
                        Text(address).font(.footnote.monospaced()).textSelection(.enabled)
                        ShareLink(item: address) { Label("Share address", systemImage: "square.and.arrow.up") }
                    }
                }
            }
        } secondary: {
            makerSection
        }
    }
    private var makerSection: some View {
        WalletSection("Earn with your jars") {
            makerStatus
            if model.session?.maker_running != true {
                Text(makerReadiness.nextStep).font(.subheadline).foregroundStyle(PaperclipTheme.muted)
            }
            makerRoute(.settings, subtitle: "Your fee and minimum amount", icon: "slider.horizontal.3")
            Divider()
            makerRoute(.market, subtitle: "Browse offers, fees and liquidity", icon: "chart.bar")
            Divider()
            makerRoute(.bond, subtitle: "Choose jar coins and an unlock date", icon: "lock.shield")
            Divider()
            makerRoute(.guide, subtitle: "A short guide to earning", icon: "questionmark.circle")
        }
    }
    private var makerStatus: some View {
        TimelineView(.periodic(from: .now, by: 5)) { context in
            VStack(alignment: .leading, spacing: 6) {
                if !model.hasCurrentMakerStatus(at: context.date) {
                    Label("Maker status needs refresh", systemImage: "arrow.clockwise")
                } else if let session = model.session, session.maker_running {
                    Label("Maker service running", systemImage: "server.rack")
                    let checked = marketNickname == session.makerNickname ? market : nil
                    if let text = session.offerStatus(in: checked, failed: marketUnavailable, now: context.date) {
                        Text(text).font(.subheadline).foregroundStyle(PaperclipTheme.muted)
                    }
                } else {
                    Label("Maker paused", systemImage: "pause.circle")
                }
            }
        }
    }
    private func makerRoute(_ page: MakerPage, subtitle: String, icon: String) -> some View {
        Button { makerPage = page } label: {
            HStack(spacing: 12) {
                Image(systemName: icon).frame(width: 28).foregroundStyle(PaperclipTheme.orange)
                VStack(alignment: .leading, spacing: 3) {
                    Text(page.rawValue).font(.headline).foregroundStyle(.primary)
                    Text(subtitle).font(.caption).foregroundStyle(PaperclipTheme.muted)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(PaperclipTheme.muted)
            }.frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(WalletNavigationButtonStyle()).accessibilityIdentifier("jars-tool-" + String(describing: page))
    }
    private func toolPage(_ page: MakerPage) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    switch page {
                    case .settings: makerSettings
                    case .market: marketSettings(proxy)
                    case .bond: bondSetup
                    case .guide: makerGuide
                    }
                    if model.busy { ProgressView().frame(maxWidth: .infinity) }
                    if let message = model.message { Text(message).font(.subheadline) }
                }.walletPageContent()
            }.walletPageBackground().navigationTitle(page.rawValue).navigationBarTitleDisplayMode(.inline)
                .onAppear {
                    visibleTool = page
                    if page == .market {
                        refreshMarket()
                    } else if page == .settings || page == .bond {
                        refreshConnectedJars()
                    }
                }
                .onDisappear { if visibleTool == page { visibleTool = nil } }
                .disabled(model.busy)
                .confirmationDialog(reviewingStop ? "Stop your server’s maker?" : "Start making on your Jam server?", isPresented: $confirmMaker) {
                    Button(reviewingStop ? "Stop maker" : "Start maker") {
                        model.perform {
                            market = nil; marketNickname = nil; marketUnavailable = false
                            try await model.maker(start: !reviewingStop, minimum: UInt64(minimum) ?? 0, fee: relativeMode ? 0 : (UInt64(makerFee) ?? 0), relativeFee: relativeMode ? relativeRate : nil)
                        }
                    }
                } message: {
                    Text(reviewingStop ? "Existing CoinJoins may need to finish before the maker stops." : "Minimum \(minimum) sats · \(offerFee). Mining contribution 0 sats. " + (reviewedCapacity?.guidance ?? legacyCapacityGuidance))
                }
        }
    }
    private var makerSettings: some View {
        WalletSection("Your maker offer") {
            if model.session?.maker_running == true {
                makerStatus
                if !model.previewOnly { Button("Refresh maker status", action: refreshConnectedJars) }
            }
            if model.session?.maker_running != true {
                LabeledContent("Minimum CoinJoin", value: "\((UInt64(minimum) ?? 0).formatted()) sats")
                LabeledContent("Maker fee", value: offerFee)
                DisclosureGroup("Edit maker terms", isExpanded: $editTerms) { makerTerms }
                if let capacity = reviewedCapacity {
                    Text(capacity.guidance).font(.subheadline).foregroundStyle(capacity.status == .insufficient ? PaperclipTheme.orange : PaperclipTheme.muted)
                } else {
                    Text(makerReadiness.nextStep).font(.subheadline).foregroundStyle(PaperclipTheme.muted)
                }
                if model.paired && model.session?.maker_capacity_check != true {
                    Text(legacyCapacityGuidance).font(.caption).foregroundStyle(PaperclipTheme.muted)
                }
                DisclosureGroup("Setup checks · \(makerReadiness.completedChecks) of 6") {
                    makerChecklist
                    if !model.previewOnly { Button("Refresh setup checks", action: refreshConnectedJars) }
                }
                if !makerReadiness.bond {
                    Button("Set up a fidelity bond") { makerPage = .bond }.accessibilityIdentifier("maker-open-bond")
                }
            }
            if model.session?.maker_running == true || makerReadiness.canStart {
                Button(model.session?.maker_running == true ? "Stop maker" : "Review maker setup", action: reviewMaker)
                    .buttonStyle(WalletPrimaryButtonStyle()).disabled(model.previewOnly || model.needsRefresh)
            }
        }
    }
    private var legacyCapacityGuidance: String {
        "This host checks capacity at startup. Keep your minimum below one jar’s available amount after 27,301 sats for change. Apricot deposits can count separately."
    }
    private var offerFee: String { relativeMode ? JoinBlaketMakerFee.label(relativeRate) + " per CoinJoin" : makerFee + " sats per CoinJoin" }
    private func reviewMaker() {
        reviewingStop = model.session?.maker_running == true
        if reviewingStop { confirmMaker = true; return }
        model.perform {
            reviewedCapacity = nil
            let capacity = try await model.makerCapacity(minimum: UInt64(minimum) ?? 0, fee: relativeMode ? 0 : UInt64(makerFee) ?? 0, relativeFee: relativeMode ? relativeRate : nil)
            reviewedCapacity = capacity
            if capacity?.status != .insufficient { confirmMaker = true }
        }
    }
    @ViewBuilder private var makerTerms: some View {
        amountField("Minimum CoinJoin", text: $minimum, accessibility: "Minimum CoinJoin (sats)")
        Text("Maker minimum: 27,300 sats or more. You can fund a bond separately.").font(.caption).foregroundStyle(PaperclipTheme.muted)
        Picker("Maker fee type", selection: $relativeMode) {
            Text("Fixed sats").tag(false); Text("Percentage").tag(true)
        }.pickerStyle(.segmented)
        if relativeMode {
            LabeledContent("Your fee") {
                Picker("Your fee", selection: $relativeRate) {
                    ForEach(JoinBlaketMakerFee.rates, id: \.self) { Text(JoinBlaketMakerFee.label($0)).tag($0) }
                }.pickerStyle(.menu).labelsHidden()
            }
            Text(JoinBlaketMakerFee.example(relativeRate)).font(.caption).foregroundStyle(PaperclipTheme.muted)
        } else {
            LabeledContent("Your fee") {
                Picker("Your fee per CoinJoin", selection: $makerFee) {
                    ForEach(JoinBlaketMakerFee.fixed, id: \.self) { Text("\($0) sats").tag(String($0)) }
                }.pickerStyle(.menu).labelsHidden()
            }
        }
    }
    private func marketSettings(_ proxy: ScrollViewProxy) -> some View {
        WalletSection("Order book") {
            makerStatus
            amountField("CoinJoin amount", text: $comparisonAmount, accessibility: "Compare CoinJoin amount (sats)")
            Text("Maker fees only · mining fees excluded.").font(.caption)
            TimelineView(.periodic(from: .now, by: 15)) { context in
                if let market { Text(market.summary(now: context.date)).font(.subheadline) }
            }
            if let market { Text("Fetched \(Date(timeIntervalSince1970: Double(market.fetched_at)), style: .time)").font(.caption).foregroundStyle(PaperclipTheme.muted) }
            if marketUnavailable { Text("Order book unavailable. Your selected fee is unchanged.").font(.caption) }
            Button("Refresh order book", action: refreshMarket)
            DisclosureGroup("About this order book") {
                Text("Your host’s snapshot of supported offers. The median uses one lowest eligible offer per verified bonded maker. Offers can change; browsing never changes your maker settings.").font(.caption).foregroundStyle(PaperclipTheme.muted)
            }
            if let market {
                JarsOrderBookRows(market: market,
                                  nickname: marketNickname == model.session?.makerNickname ? marketNickname : nil,
                                  pageChanged: { proxy.scrollTo("jars-orderbook-top", anchor: .top) }).id(market.fetched_at)
            }
        }
    }
    private func refreshMarket() {
        guard connectionActive, scenePhase == .active else { return }
        model.perform {
            let requestedAmount = comparisonAmount
            let revision = model.authorizationRevision
            market = nil; marketUnavailable = false; marketNickname = nil
            guard let amount = UInt64(requestedAmount), (27_300...2_100_000_000_000_000).contains(amount) else {
                model.message = "Choose a comparison amount of at least 27,300 sats."
                return
            }
            do {
                let result = try await model.market(amount)
                guard comparisonAmount == requestedAmount && revision == model.authorizationRevision else { return }
                model.session = result.session
                marketNickname = result.session.makerNickname
                market = result.market
            } catch {
                if comparisonAmount == requestedAmount && revision == model.authorizationRevision {
                    marketUnavailable = true; model.statusCheckedAt = nil
                }
            }
        }
    }
    private var makerGuide: some View {
        WalletSection("How earning works") {
            Text("Higher fees can reduce selection. Mining fee contribution: 0 sats.").font(.caption).foregroundStyle(PaperclipTheme.muted)
            Text("A maker offers coins for other people’s CoinJoins and can earn a fee when selected. Keep spendable coins in a jar and your server online. Your phone can close.").font(.subheadline)
            Text("JoinBlaket’s default takers require a fidelity bond. Bond coins remain yours but cannot be spent before the unlock date. They are separate from the coins your maker offers.").font(.subheadline)
            Text("Bond funding is public and can link back to its source. Back up your Jam wallet first; lock only coins you can leave untouched. A bond does not guarantee earnings.").font(.caption).foregroundStyle(PaperclipTheme.muted)
            Text("Fund a jar and wait for confirmation. In Fidelity bond, select coins from that jar and review the amount and unlock date. Once the bond confirms, review your maker terms.").font(.subheadline)
        }
    }
    private func amountField(_ title: String, text: Binding<String>, accessibility: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline.weight(.medium)).foregroundStyle(PaperclipTheme.muted)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                TextField("Amount", text: text).keyboardType(.numberPad).font(.title2.weight(.semibold)).monospacedDigit().accessibilityLabel(accessibility)
                Text("sats").font(.subheadline).foregroundStyle(PaperclipTheme.muted)
            }.padding(16).background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.primary.opacity(0.1)))
        }
    }
    private var jarPicker: some View {
        JarGridLayout {
            ForEach(model.jars) { jar in jarCell(jar) }
        }.padding(2).accessibilityElement(children: .contain).accessibilityIdentifier("jar-picker")
    }
    private func jarCell(_ jar: JoinBlaketJar) -> some View {
        let selected = selectedJar == jar.id
        let color = colors[Int(jar.id)]
        let status = jar.pending_sat > 0 ? "Incoming pending" : (selected ? "Selected" : "Jar \(Int(jar.id) + 1)")
        return Button { selectedJar = jar.id; model.address = nil } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    JarIllustration(color: color, funded: jar.total_sat > 0)
                        .scaleEffect(0.45).frame(width: 28, height: 32)
                    Text(jar.name).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                }
                Text(unit.display(jar.total_sat)).font(.subheadline.monospacedDigit()).foregroundStyle(.primary)
                Text(status)
                    .font(.caption).foregroundStyle(PaperclipTheme.muted)
            }.frame(maxWidth: .infinity, minHeight: 78, alignment: .leading).padding(12)
                .background(color.opacity(selected ? 0.18 : 0.08), in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).stroke(selected ? color : Color.clear, lineWidth: 2))
        }.buttonStyle(WalletNavigationButtonStyle()).accessibilityIdentifier("jar-\(jar.id)").accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var pairingSetup: some View {
        WalletSection(model.savedPairing && pairingReview == nil ? "Saved Jars connection" : "Pair with your server") {
            if let review = pairingReview {
                Text("Server").font(.caption).foregroundStyle(PaperclipTheme.muted)
                Text(review.endpoint).font(.subheadline).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                WalletReviewDetail(title: "Connection", value: review.connection.useTor ? "Built-in Tor" : "HTTPS")
                WalletReviewDetail(title: "Jars wallet", value: review.wallet)
                Text(review.canSend ? "Allows managing and sending funds from this Jars wallet for up to 30 days. Review each payment on this phone. Key export and your main wallet are not included." : "Allows balances, receive addresses, maker controls and payment status for up to 30 days. Sending, key export and your main wallet are not included.").font(.subheadline).foregroundStyle(PaperclipTheme.muted)
                Button("Verify and save connection") {
                    let text = pairingText
                    model.perform { try await model.pair(text); pairingText = ""; pairingReview = nil }
                }.buttonStyle(WalletPrimaryButtonStyle())
                Button("Cancel") { pairingText = ""; pairingReview = nil }.frame(maxWidth: .infinity)
            } else {
                if model.savedPairing {
                    if model.pairingStage != nil {
                        Text("Reconnecting to your Jars wallet…").font(.subheadline)
                    } else {
                        Button("Retry saved connection") { model.perform { try await model.restorePairing(retry: true) } }
                            .buttonStyle(WalletPrimaryButtonStyle())
                        DisclosureGroup("Pair with another host") { pairingInputs }
                        Button("Forget saved connection", role: .destructive) { model.perform { try model.forgetPairing() } }
                    }
                } else { pairingInputs }
            }
        }
    }
    @ViewBuilder private var pairingInputs: some View {
        Text("On your host, open Jars → Pair a phone → Tor. Scan the private code to connect from anywhere. Tor starts automatically.").font(.subheadline).foregroundStyle(PaperclipTheme.muted)
        Button("Scan pairing code") { scanningPairing = true }.buttonStyle(WalletPrimaryButtonStyle())
        SecureField("Paste pairing code", text: $pairingText).textInputAutocapitalization(.never).autocorrectionDisabled()
        Button("Review connection") {
            do { pairingText = pairingText.trimmingCharacters(in: .whitespacesAndNewlines); pairingReview = try JoinBlaketPairing(text: pairingText) }
            catch { model.message = "Pairing is invalid or expired. Create a new code on your host." }
        }.disabled(pairingText.isEmpty)
    }
    private var makerReadiness: JoinBlaketMakerReadiness {
        JoinBlaketMakerReadiness(minimum: minimum, fee: relativeMode ? "0" : makerFee, jars: model.jars, session: model.session, needsRefresh: model.needsRefresh, relativeFee: relativeMode ? relativeRate : nil)
    }
    private var makerChecklist: some View {
        let ready = makerReadiness
        return VStack(alignment: .leading, spacing: 12) {
            makerStep(ready.terms, "Amount and fee valid", "Review the minimum amount and fee")
            makerStep(ready.hasConfirmedFunds, "Jar has confirmed funds", "Fund one jar and wait for confirmation")
            makerStep(ready.funds, "One jar covers the minimum", "Choose a maker minimum covered by one jar")
            makerStep(ready.bond, "Bond funds detected", "Set up and fund a fidelity bond")
            makerStep(ready.server, "Jam is idle", "Wait for Jam to finish syncing or its current operation")
            makerStep(ready.fresh, "Status refreshed", "Refresh wallet status before continuing")
        }.padding(.vertical, 8).accessibilityElement(children: .contain).accessibilityLabel("Maker setup")
    }
    private func makerStep(_ complete: Bool, _ ready: String, _ needed: String) -> some View {
        Label(complete ? ready : needed, systemImage: complete ? "checkmark.circle.fill" : "circle")
            .font(.subheadline).foregroundStyle(complete ? PaperclipTheme.muted : PaperclipTheme.orange)
            .accessibilityLabel((complete ? "Ready: " : "Needed: ") + (complete ? ready : needed))
    }
    private var connection: some View {
        WalletSection("Connect to Jam") {
            TextField("HTTPS or onion address", text: $model.connection.endpoint).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
            TextField("Certificate SHA256 (optional)", text: $model.connection.certificateSHA256).textInputAutocapitalization(.never).autocorrectionDisabled()
            Toggle("Use Tor", isOn: $model.connection.useTor)
            Button("Find wallets") { model.perform { try await model.connect() } }.modifier(GlassAction())
            if !model.wallets.isEmpty {
                Picker("Wallet", selection: $model.selectedWallet) { ForEach(model.wallets, id: \.self) { Text($0).tag($0) } }
                SecureField("Jam wallet password", text: $password)
                DisclosureGroup("Wallet passphrase") {
                    SecureField("BIP39 passphrase, if your Jam wallet uses one", text: $passphrase)
                }
                Button("Unlock and view jars") {
                    let entered = password, enteredPassphrase = passphrase
                    password = ""; passphrase = ""
                    model.perform { try await model.unlock(password: entered, passphrase: enteredPassphrase) }
                }.modifier(GlassAction())
            }
        }
    }
    private var bondSetup: some View {
        WalletSection("Fidelity bonds") {
            Button("Check existing bonds") { model.perform { try await model.loadBonds() } }.disabled(model.previewOnly)
            if let inventory = model.bondInventory {
                if inventory.bonds.isEmpty { Text("No bond coins found in this Jam wallet.").font(.subheadline) }
                ForEach(inventory.bonds) { coin in
                    VStack(alignment: .leading, spacing: 8) {
                        LabeledContent("Bond value", value: "\(coin.value_sat.formatted()) sats")
                        Text("Unlocks \(coin.unlockDescription)").font(.caption)
                        Text(coin.outpoint).font(.caption2.monospaced()).textSelection(.enabled)
                        Text(!coin.signable ? "This Jam wallet cannot sign for this bond. Cold fidelity-bond withdrawals are not compatible with XBT SeedSigner." : coin.frozen ? "Frozen in Jam" : coin.confirmations == 0 ? "Awaiting confirmation" : coin.locktime >= inventory.chain_time ? "Locked · waiting for chain time" : "Ready to withdraw").font(.caption).foregroundStyle(PaperclipTheme.muted)
                        if coin.canWithdraw(chainTime: inventory.chain_time), let jar = model.jars.first(where: { $0.id == 0 }) {
                            Button("Review withdrawal") { sendContext = SendContext(jar: jar, withdrawal: coin) }
                                .buttonStyle(WalletPrimaryButtonStyle()).disabled(!model.canSend || model.session?.maker_running == true)
                        }
                    }
                    Divider()
                }
                if model.session?.maker_running == true { Text("Stop your maker before withdrawing a bond.").font(.caption) }
                Text("Maturity uses your node’s chain time. Withdrawals are checked again before review and broadcast.").font(.caption).foregroundStyle(PaperclipTheme.muted)
            }
            Text("Create a new bond").font(.headline)
            Text("Your Jam wallet holds the withdrawal key. Back it up before locking coins until your chosen month.").font(.subheadline)
            LabeledContent("Unlock month") {
                Picker("Unlock month", selection: $bondNumber) {
                    Text("Choose month").tag(0)
                    ForEach(1...12, id: \.self) { month in Text(Calendar.current.monthSymbols[month - 1]).tag(month) }
                }.labelsHidden()
            }
            LabeledContent("Unlock year") {
                Picker("Unlock year", selection: $bondYear) {
                    ForEach(min(2099, Calendar(identifier: .gregorian).component(.year, from: Date()))...2099, id: \.self) { year in Text(String(year)).tag(year) }
                }.labelsHidden()
            }
            .onChange(of: bondYear) { _, _ in updateBondMonth() }
            .onChange(of: bondNumber) { _, _ in updateBondMonth() }
            Text("Unlocks on the first day at 00:00 UTC. Review the amount and mining fee before sending.").font(.caption).foregroundStyle(PaperclipTheme.muted)
            bondFundingSelection

        }
    }
    @ViewBuilder private var bondFundingSelection: some View {
        let funded = model.jars.filter { $0.confirmed_sat > 0 }
        if !model.canSend {
            Text("To fund a bond from this phone, pair again with payment access.").font(.subheadline)
        } else if let source = funded.first(where: { $0.id == (bondJar ?? selectedJar) }) ?? funded.first {
            let eligible = model.coins.filter { $0.mixdepth == source.id }
            let selection = eligible.filter { bondInputs.contains($0.id) }
            Picker("Fund from", selection: Binding(get: { source.id }, set: { bondJar = $0; bondInputs.removeAll() })) {
                ForEach(funded) { jar in Text(jar.name).tag(jar.id) }
            }
            Text("Choose coins to lock").font(.headline)
            ForEach(eligible) { coin in
                Button {
                    if bondInputs.contains(coin.id) { bondInputs.remove(coin.id) }
                    else if selection.count < 200 { bondInputs.insert(coin.id) }
                } label: {
                    HStack {
                        Image(systemName: bondInputs.contains(coin.id) ? "checkmark.circle.fill" : "circle")
                        VStack(alignment: .leading) {
                            Text(unit.display(coin.value))
                            Text(coin.id).font(.caption2.monospaced()).foregroundStyle(PaperclipTheme.muted)
                        }
                    }
                }.accessibilityIdentifier("bond-input-" + coin.id).accessibilityAddTraits(bondInputs.contains(coin.id) ? .isSelected : [])
            }
            Button("Continue to bond funding") {
                let month = bondMonth, revision = model.authorizationRevision
                model.perform {
                    try JoinBlaketBond.validate(month: month)
                    let address = try await model.prepareBond(month: month)
                    guard revision == model.authorizationRevision, makerPage == .bond else { return }
                    sendContext = SendContext(jar: source, bond: JarBondFunding(address: address, month: month, coins: selection))
                }
            }.buttonStyle(WalletPrimaryButtonStyle()).disabled(selection.isEmpty || bondNumber == 0 || model.needsRefresh)
        } else {
            Text("No confirmed, unfrozen jar coins are available to fund a bond.").font(.subheadline)
        }
        if !model.previewOnly {
            Button("Refresh jar coins") { model.perform { try await model.refresh() } }
        }
    }
    private func updateBondMonth() {
        bondMonth = String(format: "%04d-%02d", bondYear, bondNumber)
    }
}

private struct JarIllustration: View {
    let color: Color
    let funded: Bool
    var body: some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 14).fill(color.opacity(0.06))
            RoundedRectangle(cornerRadius: 10).fill(color.opacity(0.35)).frame(height: funded ? 35 : 4).padding(5)
            RoundedRectangle(cornerRadius: 14).stroke(color.opacity(0.65), lineWidth: 2)
            Capsule().fill(color).frame(height: 7).offset(y: -64)
        }.frame(width: 56, height: 62).frame(maxWidth: .infinity).accessibilityHidden(true)
    }
}

/// Two equal columns with an odd final jar centered. Heights grow with larger text.
private struct JarGridLayout: Layout {
    private let gap: CGFloat = 12
    private func rowHeights(_ width: CGFloat, _ views: Subviews) -> [CGFloat] {
        let cellWidth = max(0, (width - gap) / 2)
        return stride(from: 0, to: views.count, by: 2).map { start in
            (start..<min(start + 2, views.count)).map {
                views[$0].sizeThatFits(.init(width: cellWidth, height: nil)).height
            }.max() ?? 0
        }
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        let heights = rowHeights(width, subviews)
        return CGSize(width: width, height: heights.reduce(0, +) + gap * CGFloat(max(0, heights.count - 1)))
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let width = max(0, (bounds.width - gap) / 2)
        var y = bounds.minY
        for (row, height) in rowHeights(bounds.width, subviews).enumerated() {
            let start = row * 2
            let count = min(2, subviews.count - start)
            let x = count == 1 ? bounds.midX - width / 2 : bounds.minX
            for column in 0..<count {
                subviews[start + column].place(at: .init(x: x + CGFloat(column) * (width + gap), y: y), anchor: .topLeading,
                    proposal: .init(width: width, height: height))
            }
            y += height + gap
        }
    }
}

/// A separate page keeps recovery details out of the compact jars grid.
private struct JoinBlaketRecoveryView: View {
    let load: () async throws -> [JoinBlaketPayment]
    let check: (String) async throws -> JoinBlaketPayment
    var discard: ((String) async throws -> JoinBlaketPayment)? = nil
    @State private var discardID: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss
    @State private var payments: [JoinBlaketPayment] = []
    @State private var busy = false
    @State private var loaded = false
    @State private var message: String?
    @AppStorage("displayUnit") private var unit: BitcoinUnit = .sats
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Your Jar transfers, with their latest known status.")
                        .font(.subheadline).foregroundStyle(PaperclipTheme.muted)
                    if loaded && payments.isEmpty { Text("No saved Paperclip payments in this Jam wallet.") }
                    ForEach(payments) { payment in
                        WalletSection {
                            HStack {
                                Label(payment.state.label, systemImage: payment.needsCheck ? "clock" : "doc.text")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(payment.needsCheck ? PaperclipTheme.orange : PaperclipTheme.muted)
                                    .padding(.horizontal, 12).padding(.vertical, 7)
                                    .background((payment.needsCheck ? PaperclipTheme.orange : PaperclipTheme.muted).opacity(0.10), in: Capsule())
                            }
                            if let quote = payment.quote {
                                PaymentReviewHero(amount: unit.display(quote.amount_sat),
                                    source: "Jar \(Int(quote.jar) + 1)",
                                    caption: quote.purpose == "send" ? "Payment amount" : quote.purpose == "fund_bond" ? "Bond funding" : "Bond withdrawal")
                                Divider()
                                WalletReviewDetail(title: quote.coinjoin == true ? "Total fees" : "Mining fee", value: unit.display(quote.fee_sat))
                                WalletReviewDetail(title: "Total debit", value: unit.display(quote.total_sat), emphasized: true)
                                DisclosureGroup("Payment details") {
                                    VStack(alignment: .leading, spacing: 12) {
                                        if quote.purpose != "send" { paymentReference("Bond unlock date", value: quote.bondUnlockDescription) }
                                        if quote.coinjoin == true {
                                            WalletReviewDetail(title: "Maker fees", value: unit.display(quote.maker_fee_sat ?? 0))
                                            WalletReviewDetail(title: "Your mining fee", value: unit.display(quote.mining_fee_sat ?? 0))
                                        }
                                        paymentReference("Destination", value: quote.destination)
                                        paymentReference("Transaction ID", value: quote.txid)
                                    }.padding(.top, 8).frame(maxWidth: .infinity, alignment: .leading)
                                }.font(.subheadline).padding(.vertical, 4)
                            }
                            if payment.needsCheck {
                                Text("This payment may have reached the network. Do not send it again.")
                                    .font(.subheadline).foregroundStyle(PaperclipTheme.muted)
                                Button { perform {
                                    let updated = try await check(payment.id)
                                    if let index = payments.firstIndex(where: { $0.id == payment.id }) {
                                        withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) { payments[index] = updated }
                                    }
                                } } label: { Label("Check status", systemImage: "arrow.clockwise") }
                                    .buttonStyle(WalletPrimaryButtonStyle())
                            } else {
                                Text(payment.state == .submitted ? "Seen by your node. Confirmation has not been checked." : "This review has not been sent.")
                                    .font(.footnote).foregroundStyle(PaperclipTheme.muted)
                            }
                            if payment.canDiscard {
                                if discard != nil { Button("Discard review") { discardID = payment.id }.disabled(busy) }
                                else { Text("Discard this unsent review in Jars on your Paperclip host.").font(.footnote).foregroundStyle(PaperclipTheme.muted) }
                            }
                        }
                    }
                    if busy { ProgressView().frame(maxWidth: .infinity) }
                    if let message {
                        Label(message, systemImage: "wifi.exclamationmark").font(.subheadline)
                            .foregroundStyle(PaperclipTheme.muted).padding(14).frame(maxWidth: .infinity, alignment: .leading)
                            .background(PaperclipTheme.muted.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
                    }
                }.walletPageContent().disabled(busy)
            }.walletPageBackground().navigationTitle("Jars payments").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { Button("Done") { dismiss() } }
                    ToolbarItem(placement: .topBarTrailing) { Button("Refresh") { refresh() }.disabled(busy) }
                }
                .confirmationDialog("Discard this unsent review?", isPresented: Binding(get: { discardID != nil }, set: { if !$0 { discardID = nil } }), titleVisibility: .visible) {
                    Button("Discard review", role: .destructive) {
                        guard let id = discardID, let discard else { return }; discardID = nil
                        perform { let updated = try await discard(id); payments = payments.map { $0.id == id ? updated : $0 } }
                    }
                    Button("Keep review", role: .cancel) { discardID = nil }
                } message: { Text("This releases reserved coins without sending a transaction. A submission that has already started cannot be discarded.") }
                .task { refresh() }
        }
    }
    private func paymentReference(_ label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(.caption).foregroundStyle(PaperclipTheme.muted)
            Text(value).font(.footnote.monospaced()).textSelection(.enabled)
        }
    }
    private func refresh() { perform { payments = try await load(); loaded = true } }
    private func perform(_ action: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }; busy = true; message = nil
        Task { defer { busy = false }; do { try await action() } catch { message = error is JoinBlaketError ? error.localizedDescription : "Could not check payment status. Check your connection and try again." } }
    }
}

private struct JarsOrderBookRows: View {
    let market: JoinBlaketMarket
    let nickname: String?
    let pageChanged: () -> Void
    @State private var eligibleOnly = false
    @State private var largestFirst = false
    @State private var page = 0
    private var rows: [JoinBlaketOffer] { market.visibleOffers(eligibleOnly: eligibleOnly, largestFirst: largestFirst, pinning: nickname) }
    var body: some View {
        if market.offers == nil {
            Text("Update your Paperclip host to browse individual offers.").font(.caption)
        } else {
            TimelineView(.periodic(from: .now, by: 15)) { context in
                if market.hasCurrentBook(at: context.date) {
                    VStack(alignment: .leading, spacing: 12) {
                        Toggle("Eligible for this amount", isOn: $eligibleOnly)
                        Picker("Sort offers", selection: $largestFirst) {
                            Text("Lowest fee").tag(false)
                            Text("Largest offer").tag(true)
                        }.pickerStyle(.segmented)
                        Text("\(rows.count) offers · \(Set(rows.map(\.maker)).count) makers").font(.subheadline.bold()).id("jars-orderbook-top")
                        if rows.isEmpty { Text("No offers match this filter.").font(.subheadline) }
                        ForEach(Array(rows.dropFirst(page * 10).prefix(10))) { offer in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(offer.maker).font(.caption.monospaced()).textSelection(.enabled)
                                    if offer.maker == nickname { Text("Your offer").font(.caption.bold()).foregroundStyle(PaperclipTheme.orange) }
                                }
                                HStack {
                                    Text(offer.feeLabel).font(.headline)
                                    Spacer()
                                    Text(offer.bond_verified ? "Bond verified" : "Bond not verified").font(.caption).foregroundStyle(PaperclipTheme.muted)
                                }
                                Text("\(offer.min_sat.formatted())–\(offer.max_sat.formatted()) sats").font(.subheadline).monospacedDigit()
                                Text(offer.covers(market.amount_sat) ? "Maker fee at this amount: \(offer.fee_sat.formatted()) sats" : "Outside your comparison amount").font(.caption)
                                Text("Mining contribution: \(offer.mining_contribution_sat.formatted()) sats").font(.caption).foregroundStyle(PaperclipTheme.muted)
                            }.padding(.vertical, 8)
                            Divider()
                        }
                        if !rows.isEmpty {
                            HStack {
                                Button("Previous") { page -= 1 }.disabled(page == 0)
                                Spacer()
                                Text("\(page + 1) / \(max(1, (rows.count + 9) / 10))").font(.caption.monospacedDigit())
                                Spacer()
                                Button("Next") { page += 1 }.disabled((page + 1) * 10 >= rows.count)
                            }
                        }
                        if let excluded = market.excluded_offer_count, excluded > 0 { Text("\(excluded) unsupported or malformed offers excluded.").font(.caption) }
                    }
                } else { Text("Refresh to browse current offers.").font(.caption) }
            }
            .onChange(of: page) { _, _ in pageChanged() }
            .onChange(of: eligibleOnly) { _, _ in page = 0 }
            .onChange(of: largestFirst) { _, _ in page = 0 }
        }
    }
}
