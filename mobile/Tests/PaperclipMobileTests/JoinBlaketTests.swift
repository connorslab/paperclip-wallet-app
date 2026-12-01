import XCTest
@testable import PaperclipMobile

private final class JamStub: URLProtocol {
    static var reply = "{}"
    static var status = 200
    static var failure: URLError.Code?
    static var requests: [URLRequest] = []
    static var bodies: [Data] = []
    static var route: ((URLRequest) -> (Int, String))?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.requests.append(request)
        var body = request.httpBody ?? Data()
        if let stream = request.httpBodyStream {
            stream.open(); defer { stream.close() }
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let count = stream.read(&buffer, maxLength: buffer.count)
                if count <= 0 { break }
                body.append(contentsOf: buffer.prefix(count))
            }
        }
        Self.bodies.append(body)
        if let failure = Self.failure {
            client?.urlProtocol(self, didFailWithError: URLError(failure)); return
        }
        let reply = Self.route?(request) ?? (Self.status, Self.reply)
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: reply.0, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(reply.1.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

final class JoinBlaketTests: XCTestCase {
    func testUntrustedPairingExplainsNewCodeWithoutRetry() async throws {
        let pair = try JoinBlaketPairing(text: pairingText())
        let configuration = URLSessionConfiguration.ephemeral; configuration.protocolClasses = [JamStub.self]
        JamStub.requests = []; JamStub.failure = .serverCertificateUntrusted
        defer { JamStub.failure = nil; JamStub.requests = [] }
        let client = try JoinBlaketClient(connection: pair.connection, configuration: configuration, pairing: pair)
        do { _ = try await client.status(pair.authorization()); XCTFail("Untrusted certificate accepted") }
        catch { XCTAssertTrue(error.localizedDescription.contains("automatic certificate setup")) }
        XCTAssertEqual(JamStub.requests.count, 1)
        JamStub.failure = .timedOut
        do { _ = try await client.status(pair.authorization()); XCTFail("Timeout accepted") }
        catch { XCTAssertEqual((error as? URLError)?.code, .timedOut) }
        XCTAssertEqual(JamStub.requests.count, 2, "No automatic retry")
    }

    func testPairedBondInventoryUsesReadOnlyHostRoute() async throws {
        let pair = try JoinBlaketPairing(text: pairingText())
        let configuration = URLSessionConfiguration.ephemeral; configuration.protocolClasses = [JamStub.self]
        let client = try JoinBlaketClient(connection: pair.connection, configuration: configuration, pairing: pair)
        let file = Bundle.module.url(forResource: "jam-bonds", withExtension: "json", subdirectory: "Fixtures")!
        let cases = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [[String: Any]]
        var operations: [String] = []
        JamStub.route = { request in
            XCTAssertEqual(request.url!.path,"/api/v1/paired-jars/request")
            let fields = try! JSONSerialization.jsonObject(with: JamStub.bodies.last!) as! [String: Any]
            let operation = fields["operation"] as! String; operations.append(operation)
            if operation == "status" { return (200,"{\"session\":true,\"maker_running\":false,\"coinjoin_in_process\":false,\"rescanning\":false,\"wallet_name\":\"fixture.jmdat\"}") }
            XCTAssertEqual(operation,"bonds")
            return (200,String(decoding:try! JSONSerialization.data(withJSONObject:cases[0]["inventory"]!),as:UTF8.self))
        }
        let inventory = try await client.bonds(pair.authorization())
        XCTAssertEqual(inventory.bonds.count,1)
        XCTAssertEqual(operations,["status","bonds"])
    }
    func testBondInventoryMatchesSharedCases() throws {
        let file = Bundle.module.url(forResource: "jam-bonds", withExtension: "json", subdirectory: "Fixtures")!
        let cases = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [[String: Any]]
        for item in cases {
            let data = try JSONSerialization.data(withJSONObject: item["inventory"]!)
            let result = Result { let value = try JSONDecoder().decode(JoinBlaketBondInventory.self, from: data); try value.validate(wallet: "fixture.jmdat"); return value }
            switch result {
            case .success(let value):
                XCTAssertEqual(item["valid"] as? Bool,true,item["name"] as! String)
                XCTAssertEqual(value.bonds.map { $0.canWithdraw(chainTime: value.chain_time) },item["withdrawable"] as! [Bool])
            case .failure: XCTAssertEqual(item["valid"] as? Bool,false,item["name"] as! String)
            }
        }
    }
    func testSendReviewMatchesSharedCases() throws {
        let draft = try JoinBlaketSendDraft(jar: 0, destination: "bcrt1qsyntheticrecipient", amountSat: 20000, feeRateMillisatVb: 1000, maxFeeSat: 500, id: String(repeating: "a", count: 64))
        let file = Bundle.module.url(forResource: "jam-send-review", withExtension: "json", subdirectory: "Fixtures")!
        let cases = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [[String: Any]]
        for item in cases {
            let selected = try JoinBlaketSendDraft(jar: draft.jar, destination: draft.destination, amountSat: draft.amountSat, feeRateMillisatVb: draft.feeRateMillisatVb, maxFeeSat: draft.maxFeeSat, coinjoin: item["coinjoin"] as? Bool ?? false, bondLocktime: item["bond_locktime"] as? Int64, bondOutpoint: item["bond_outpoint"] as? String, id: draft.id)
            do {
                let review = try JoinBlaketSendReview(data: JSONSerialization.data(withJSONObject: item["review"]!))
                try review.validate(draft: selected, wallet: "fixture.jmdat", identity: "xbt-regtest:" + String(repeating: "c", count: 64), now: 2000000000)
                XCTAssertEqual(item["valid"] as? Bool, true, item["name"] as! String)
            } catch { XCTAssertEqual(item["valid"] as? Bool, false, item["name"] as! String) }
        }
        XCTAssertThrowsError(try JoinBlaketSendDraft(jar: 0, destination: draft.destination, amountSat: UInt64.max, feeRateMillisatVb: 1000, maxFeeSat: 1))
        for stamp: Int64 in [1,4_099_766_401] {
            XCTAssertThrowsError(try JoinBlaketSendDraft(jar:0,destination:draft.destination,amountSat:20000,feeRateMillisatVb:1000,maxFeeSat:500,bondLocktime:stamp))
        }
        XCTAssertThrowsError(try JoinBlaketSendDraft(jar:0,destination:draft.destination,amountSat:20000,feeRateMillisatVb:1000,maxFeeSat:500,coinjoin:true,bondLocktime:2100000000))
    }
    func testDirectSendBindsReviewAndNeverRepeatsLostCommit() async throws {
        let auth = try JoinBlaketAuthorization(wallet: "fixture.jmdat", token: "synthetic-token")
        let draft = try JoinBlaketSendDraft(jar: 0, destination: "bcrt1qsyntheticrecipient", amountSat: 20000, feeRateMillisatVb: 1000, maxFeeSat: 500, id: String(repeating: "a", count: 64))
        let file = Bundle.module.url(forResource: "jam-send-review", withExtension: "json", subdirectory: "Fixtures")!
        let cases = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [[String: Any]]
        var saved = cases[0]["review"] as! [String: Any]
        saved["expires"] = Int64(Date().timeIntervalSince1970) + 200
        var lost = false, identity = "xbt-regtest:" + String(repeating: "c", count: 64)
        JamStub.route = { request in
            let path = request.url!.path
            if path.hasSuffix("/identity") { return (200, "{\"wallet\":\"fixture.jmdat\",\"identity\":\"\(identity)\"}") }
            if path.hasSuffix("/capabilities") { return (200, "{\"version\":1,\"reviewed_direct_send\":true}") }
            if path.hasSuffix("/commit") { saved["state"] = "unknown"; if lost { return (504, "{}") } }
            return (200, String(decoding: try! JSONSerialization.data(withJSONObject: saved), as: UTF8.self))
        }
        let c = try client()
        let review = try await c.prepareSend(draft, authorization: auth)
        let request = try JSONSerialization.jsonObject(with: JamStub.bodies.last!) as! [String:Any]
        XCTAssertEqual(request["amount_sat"] as? Int, 20000); XCTAssertEqual(request["max_total_sat"] as? Int, 20500)
        identity = "xbt-regtest:" + String(repeating: "e", count: 64)
        do { _ = try await c.commitSend(review, draft: draft, authorization: auth); XCTFail("Changed wallet") } catch {}
        XCTAssertFalse(JamStub.requests.contains { $0.url!.path.hasSuffix("/commit") })
        identity = review.walletIdentity; lost = true
        do { _ = try await c.commitSend(review, draft: draft, authorization: auth); XCTFail("Lost response") } catch {}
        let observed = try await c.commitSend(review, draft: draft, authorization: auth)
        XCTAssertEqual(observed.state, .unknown)
        XCTAssertEqual(JamStub.requests.filter { $0.url!.path.hasSuffix("/commit") }.count, 1)
    }
    func testCoinJoinSendBindsReviewAndNeverRepeatsLostCommit() async throws {
        let auth = try JoinBlaketAuthorization(wallet: "fixture.jmdat", token: "synthetic-token")
        let draft = try JoinBlaketSendDraft(jar: 0, destination: "bcrt1qsyntheticrecipient", amountSat: 20000, feeRateMillisatVb: 1000, maxFeeSat: 500, coinjoin: true, id: String(repeating: "a", count: 64))
        let file = Bundle.module.url(forResource: "jam-send-review", withExtension: "json", subdirectory: "Fixtures")!
        let cases = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [[String: Any]]
        var saved = cases.first { $0["name"] as? String == "reviewed CoinJoin" }!["review"] as! [String: Any]
        saved["expires"] = Int64(Date().timeIntervalSince1970) + 200
        var supported = false
        var lost = false, identity = "xbt-regtest:" + String(repeating: "c", count: 64)
        JamStub.route = { request in
            let path = request.url!.path
            if path.hasSuffix("/identity") { return (200, "{\"wallet\":\"fixture.jmdat\",\"identity\":\"\(identity)\"}") }
            if path.hasSuffix("/capabilities") { return (200, supported ? "{\"version\":2,\"reviewed_direct_send\":true,\"coinjoin_payments\":true}" : "{\"version\":1,\"reviewed_direct_send\":true}") }
            if path.hasSuffix("/commit") { saved["state"] = "unknown"; if lost { return (504, "{}") } }
            return (200, String(decoding: try! JSONSerialization.data(withJSONObject: saved), as: UTF8.self))
        }
        let c = try client()
        do { _ = try await c.prepareSend(draft, authorization: auth); XCTFail("Unsupported CoinJoin cannot use direct sends") } catch { XCTAssertTrue(error.localizedDescription.contains("No direct payment was requested")) }
        XCTAssertFalse(JamStub.requests.contains { $0.httpMethod == "POST" })
        supported = true
        let review = try await c.prepareSend(draft, authorization: auth)
        let request = try JSONSerialization.jsonObject(with: JamStub.bodies.last!) as! [String:Any]
        XCTAssertEqual(request["coinjoin"] as? Bool, true); XCTAssertEqual(request["rbf"] as? Bool, false)
        XCTAssertEqual(request["amount_sat"] as? Int, 20000); XCTAssertEqual(request["max_total_sat"] as? Int, 20500)
        identity = "xbt-regtest:" + String(repeating: "e", count: 64)
        do { _ = try await c.commitSend(review, draft: draft, authorization: auth); XCTFail("Changed wallet") } catch {}
        XCTAssertFalse(JamStub.requests.contains { $0.url!.path.hasSuffix("/commit") })
        identity = review.walletIdentity; lost = true
        do { _ = try await c.commitSend(review, draft: draft, authorization: auth); XCTFail("Lost response") } catch {}
        let observed = try await c.commitSend(review, draft: draft, authorization: auth)
        XCTAssertEqual(observed.state, .unknown)
        XCTAssertEqual(JamStub.requests.filter { $0.url!.path.hasSuffix("/commit") }.count, 1)
    }
    func testPaymentPairingPreservesModeAndNeverRepeatsLostCommit() async throws {
        for mode in 0...4 {
            let coinjoin = mode == 1, bond = mode == 2 || mode == 4, withdrawal = mode == 3
            let selected = mode == 4 ? [String(repeating: "0", count: 64) + ":0", String(repeating: "1", count: 64) + ":1"] : nil
            let bondTime: Int64? = withdrawal ? 1800000000 : bond ? 2100000000 : nil
            JamStub.requests = []; JamStub.bodies = []
            let pair = try JoinBlaketPairing(text: pairingText(["scope":"jars_pay_v1"]))
            XCTAssertTrue(pair.canSend)
            let configuration = URLSessionConfiguration.ephemeral; configuration.protocolClasses = [JamStub.self]
            let client = try JoinBlaketClient(connection: pair.connection, configuration: configuration, pairing: pair)
            let auth = try pair.authorization()
            let draft = try JoinBlaketSendDraft(jar: 0, destination: "bcrt1qsyntheticrecipient", amountSat: 20000, feeRateMillisatVb: 1000, maxFeeSat: 500, coinjoin: coinjoin, bondLocktime: bondTime, bondOutpoint: withdrawal ? String(repeating: "1", count: 64) + ":0" : nil, fundingInputs: selected, id: String(repeating: "a", count: 64))
            let file = Bundle.module.url(forResource: "jam-send-review", withExtension: "json", subdirectory: "Fixtures")!
            let cases = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [[String: Any]]
            var saved = (withdrawal ? cases.first { $0["name"] as? String == "reviewed bond withdrawal" }! : bond ? cases.first { $0["name"] as? String == "reviewed bond funding" }! : coinjoin ? cases.first { $0["name"] as? String == "reviewed CoinJoin" }! : cases[0])["review"] as! [String: Any]
            if selected != nil {
                var quote = saved["quote"] as! [String: Any]
                quote["total_sat"] = 20000
                quote["amount_sat"] = 20000 - (quote["fee_sat"] as! Int)
                saved["quote"] = quote
            }
            saved["expires"] = Int64(Date().timeIntervalSince1970) + 200
            var operations: [String] = [], revoked = false, fundingSupported = false
            JamStub.route = { request in
                XCTAssertEqual(request.url!.path,"/api/v1/paired-jars/request")
                let body = try! JSONSerialization.jsonObject(with: JamStub.bodies.last!) as! [String: Any]
                XCTAssertNil(body["token"]); XCTAssertNil(body["password"]); XCTAssertEqual(body["wallet"] as? String,pair.wallet)
                let op = body["operation"] as! String; operations.append(op)
                if revoked { return (401,"{}") }
                if op == "identity" { return (200,"{\"wallet\":\"fixture.jmdat\",\"identity\":\"xbt-regtest:\(String(repeating: "c", count: 64))\"}") }
                if op == "payment_capabilities" { return (200,"{\"version\":2,\"reviewed_direct_send\":true,\"coinjoin_payments\":true,\"bond_funding\":\(fundingSupported),\"bond_withdrawal\":\(fundingSupported)}") }
                if op == "prepare_payment" {
                    let terms = body["send"] as! [String: Any]
                    XCTAssertEqual(terms["coinjoin"] as? Bool,coinjoin)
                    XCTAssertEqual(terms["amount_sat"] as? Int,20000)
                    XCTAssertEqual(terms["bond_locktime"] as? Int64,bondTime)
                    XCTAssertEqual(terms["bond_outpoint"] as? String,draft.bondOutpoint)
                    XCTAssertEqual(terms["funding_inputs"] as? [String],selected)
                } else if op == "commit_payment" {
                    XCTAssertEqual(body["wallet_identity"] as? String,"xbt-regtest:" + String(repeating: "c", count: 64))
                    XCTAssertEqual(body["approval"] as? String,saved["approval"] as? String)
                    saved["state"] = "unknown"; return (504,"{}")
                } else { XCTAssertEqual(op,"payment_review") }
                return (200,String(decoding: try! JSONSerialization.data(withJSONObject: saved),as: UTF8.self))
            }
            if bond || withdrawal {
                do { _ = try await client.prepareSend(draft,authorization: auth); XCTFail("Unsupported bond funding") } catch {}
                XCTAssertFalse(operations.contains("prepare_payment"))
            }
            fundingSupported = true
            let review = try await client.prepareSend(draft,authorization: auth)
            XCTAssertFalse(operations.contains("commit_payment"))
            do { _ = try await client.commitSend(review,draft: draft,authorization: auth); XCTFail("Lost response") } catch {}
            let observed = try await client.commitSend(review,draft: draft,authorization: auth)
            XCTAssertEqual(observed.state,.unknown)
            XCTAssertEqual(operations.filter { $0 == "commit_payment" }.count,1)
            revoked = true
            do { _ = try await client.commitSend(review,draft: draft,authorization: auth); XCTFail("Revoked pairing") } catch {}
            XCTAssertEqual(operations.filter { $0 == "commit_payment" }.count,1)
        }
    }

    private func pairingText(_ changes: [String: Any] = [:]) throws -> String {
        var value: [String: Any] = ["kind":"paperclip-jars-v1", "scope":"jars_manage_v1", "endpoint":"https://host.example.invalid", "wallet":"fixture.jmdat",
                                  "token":"pj1_" + String(repeating: "a", count: 64), "expires":4_000_000_000, "certificate_sha256":""]
        value.merge(changes) { _, new in new }
        return "paperclip-jars:" + (try JSONSerialization.data(withJSONObject: value)).base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
    func testLivePairingTLSWithSyntheticGrant() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let origin = env["PAPERCLIP_PAIRING_TEST_ORIGIN"], let pins = env["PAPERCLIP_PAIRING_TEST_PINS"] else {
            throw XCTSkip("Requires a reachable Paperclip host and verified certificate fingerprints")
        }
        // No real grant is used. Reaching the host's authorization rejection
        // proves the production client completed TLS and sent its status request.
        func reachesHost(_ fingerprints: String) async throws -> Bool {
            let pair = try JoinBlaketPairing(text: pairingText(["endpoint":origin, "certificate_sha256":fingerprints]))
            let client = try JoinBlaketClient(connection: pair.connection, pairing: pair)
            do {
                _ = try await client.status(pair.authorization())
                XCTFail("Host accepted a synthetic grant")
                return false
            } catch JoinBlaketError.pairingUnavailable {
                return true // Only the host's HTTP 401 maps to this error.
            } catch JoinBlaketError.pairingCertificateChanged {
                return false
            }
        }
        let matchesSet = try await reachesHost(pins)
        XCTAssertTrue(matchesSet)
        let acceptsUnrelated = try await reachesHost(String(repeating: "0", count: 64))
        XCTAssertFalse(acceptsUnrelated)
        if pins.contains(",") {
            var matches = 0
            for pin in pins.components(separatedBy: ",") {
                if try await reachesHost(pin) { matches += 1 }
            }
            XCTAssertEqual(matches, 1, "A single-leaf code must match this client's negotiated leaf")
        }
    }

    func testOnionPairingRequiresTorAndRetainsTLSPin() throws {
        let host = String(repeating: "a", count: 56) + ".onion"
        let pair = try JoinBlaketPairing(text: pairingText(["endpoint":"http://" + host]))
        XCTAssertTrue(pair.connection.useTor)
        XCTAssertEqual(pair.connection.torProxy, "builtin")
        let pin = String(repeating: "b", count: 64)
        let secure = try JoinBlaketPairing(text: pairingText(["endpoint":"https://" + host, "certificate_sha256":pin]))
        XCTAssertTrue(secure.connection.useTor)
        XCTAssertEqual(secure.connection.certificateSHA256, pin)
        var resolved = secure.connection; resolved.torProxy = "socks5h://127.0.0.1:19050"
        let configuration = URLSessionConfiguration.ephemeral
        _ = try JoinBlaketClient(connection: resolved, configuration: configuration, pairing: secure)
        XCTAssertEqual(configuration.timeoutIntervalForRequest, 90)
        XCTAssertEqual(configuration.proxyConfigurations.count, 1)
        XCTAssertFalse(try XCTUnwrap(configuration.proxyConfigurations.first).allowFailover)

        for changes: [String: Any] in [["endpoint":"http://short.onion"], ["endpoint":"https://short.onion"], ["endpoint":"http://" + host, "certificate_sha256":pin], ["endpoint":"http://" + host + "/?token=x"]] {
            XCTAssertThrowsError(try JoinBlaketPairing(text: pairingText(changes)))
        }
        var direct = secure.connection; direct.useTor = false
        XCTAssertThrowsError(try JoinBlaketClient(connection: direct, pairing: secure))
        var wrongPin = secure.connection; wrongPin.certificateSHA256 = ""
        XCTAssertThrowsError(try JoinBlaketClient(connection: wrongPin, pairing: secure))
    }
    func testPairingRejectsUnsafeEndpointsScopeAndExpiry() throws {
        for changes: [String: Any] in [["endpoint":"http://host.local"], ["endpoint":"https://user:secret@host.local"], ["scope":"all"], ["expires":1], ["wallet":"../other"], ["token":"main-wallet-token"], ["certificate_sha256":"invalid"]] {
            XCTAssertThrowsError(try JoinBlaketPairing(text: pairingText(changes)))
        }
        let pair = try JoinBlaketPairing(text: pairingText())
        XCTAssertEqual(pair.description, "Jars pairing (redacted)")
        XCTAssertFalse(String(reflecting: pair).contains(String(repeating: "a", count: 64)))
    }
    func testPairedTransportUsesOnlyScopedProxyAndNeverReplays() async throws {
        let pair = try JoinBlaketPairing(text: pairingText())
        let configuration = URLSessionConfiguration.ephemeral; configuration.protocolClasses = [JamStub.self]
        let c = try JoinBlaketClient(connection: pair.connection, configuration: configuration, pairing: pair)
        JamStub.reply = "{\"session\":true,\"wallet_name\":\"fixture.jmdat\",\"maker_running\":false,\"coinjoin_in_process\":false,\"rescanning\":false}"
        _ = try await c.status(pair.authorization())
        XCTAssertEqual(JamStub.requests.count, 1)
        XCTAssertEqual(JamStub.requests[0].url?.path, "/api/v1/paired-jars/request")
        XCTAssertEqual(JamStub.requests[0].httpMethod, "POST")
        let fields = try JSONSerialization.jsonObject(with: JamStub.bodies[0]) as! [String: Any]
        XCTAssertEqual(fields["operation"] as? String, "status")
        XCTAssertEqual(fields["wallet"] as? String, "fixture.jmdat")
        XCTAssertNil(fields["token"]); XCTAssertNil(fields["password"])
        JamStub.requests = []; JamStub.failure = .timedOut
        do { _ = try await c.status(pair.authorization()); XCTFail("Must surface timeout") } catch {}
        XCTAssertEqual(JamStub.requests.count, 1)
        JamStub.requests = []
        do { _ = try await c.unlock(wallet: pair.wallet, password: "synthetic"); XCTFail("No paired unlock") } catch {}
        do { _ = try await c.status(JoinBlaketAuthorization(wallet: "other.jmdat", token: "synthetic")); XCTFail("No other wallet") } catch {}
        let draft = try JoinBlaketSendDraft(jar: 0, destination: "bcrt1qsyntheticrecipient", amountSat: 20000, feeRateMillisatVb: 1000, maxFeeSat: 500)
        do { _ = try await c.prepareSend(draft, authorization: pair.authorization()); XCTFail("Management grant cannot prepare a send") } catch {}
        XCTAssertTrue(JamStub.requests.isEmpty)
    }
    func testPreviouslyFundedPairingLoadsEligibleOutputsWithBothScopes() async throws {
        let ordinary = String(repeating: "a", count: 64) + ":0"
        let coins: [[String: Any]] = [
            ["utxo":ordinary, "value":40000, "mixdepth":3, "confirmations":8, "frozen":false, "locktime":NSNull()],
            ["utxo":String(repeating:"b",count:64)+":0", "value":30000, "mixdepth":3, "confirmations":0, "frozen":false],
            ["utxo":String(repeating:"c",count:64)+":0", "value":30000, "mixdepth":3, "confirmations":3, "frozen":true],
            ["utxo":String(repeating:"d",count:64)+":0", "value":30000, "mixdepth":0, "confirmations":3, "frozen":false, "locktime":"2099-12-01 00:00:00"]
        ]
        let response = String(decoding: try JSONSerialization.data(withJSONObject:["utxos":coins]), as: UTF8.self)
        for scope in ["jars_manage_v1","jars_pay_v1"] {
            let pair = try JoinBlaketPairing(text: pairingText(["scope":scope]))
            let configuration = URLSessionConfiguration.ephemeral; configuration.protocolClasses = [JamStub.self]
            let client = try JoinBlaketClient(connection: pair.connection, configuration: configuration, pairing: pair)
            var operations: [String] = []
            JamStub.route = { _ in
                let body = try! JSONSerialization.jsonObject(with: JamStub.bodies.last!) as! [String: Any]
                let op = body["operation"] as! String
                operations.append(op)
                return op == "coins" ? (200,response) : (200,#"{"session":true,"wallet_name":"fixture.jmdat","maker_running":false,"coinjoin_in_process":false,"rescanning":false}"#)
            }
            struct Inventory: Decodable { let utxos: [JoinBlaketJarCoin] }
            let snapshot = try await client.coins(pair.authorization())
            let eligible = try JSONDecoder().decode(Inventory.self, from:snapshot).utxos.filter(\.canFundBond)
            XCTAssertEqual(eligible.map(\.utxo), [ordinary])
            XCTAssertEqual(eligible.first?.mixdepth,3)
            XCTAssertEqual(operations, ["status","coins"])
            XCTAssertEqual(pair.canSend, scope == "jars_pay_v1")
            if !pair.canSend {
                let draft = try JoinBlaketSendDraft(jar:3, destination:"bcrt1qsyntheticrecipient", amountSat:40000,
                    feeRateMillisatVb:1000, maxFeeSat:500, bondLocktime:2100000000, fundingInputs:[ordinary])
                do { _ = try await client.prepareSend(draft, authorization:pair.authorization()); XCTFail("Management grant prepared a bond") } catch {}
                XCTAssertEqual(operations, ["status","coins"])
            }
        }
        let jar = try JSONDecoder().decode(JoinBlaketJar.self, from: Data(#"{"id":3,"name":"Date","total_sat":100000,"confirmed_sat":40000,"pending_sat":30000,"frozen_sat":30000,"bond_sat":0}"#.utf8))
        for min in ["", "27301", "100000"] {
            let flags = JoinBlaketMakerReadiness(minimum:min, fee:"100", jars:[jar], session:nil, needsRefresh:false)
            XCTAssertTrue(flags.hasConfirmedFunds)
            XCTAssertEqual(flags.funds, min == "27301")
            XCTAssertFalse(flags.canStart)
        }
    }
    func testPairedBondRegistrationBindsWalletAndUnlockMonth() async throws {
        let pair = try JoinBlaketPairing(text: pairingText(["scope":"jars_pay_v1"]))
        let configuration = URLSessionConfiguration.ephemeral; configuration.protocolClasses = [JamStub.self]
        let client = try JoinBlaketClient(connection: pair.connection, configuration: configuration, pairing: pair)
        var month = "2099-12", wallet = pair.wallet
        JamStub.route = { _ in
            let body = try! JSONSerialization.jsonObject(with: JamStub.bodies.last!) as! [String:Any]
            if body["operation"] as? String == "status" {
                return (200,#"{"session":true,"wallet_name":"fixture.jmdat","maker_running":false,"coinjoin_in_process":false,"rescanning":false}"#)
            }
            XCTAssertEqual(body["operation"] as? String,"bond_address")
            XCTAssertEqual(body["lock_month"] as? String,"2099-12")
            let result = ["address":"bcrt1qsyntheticrecipient","wallet":wallet,"lock_month":month]
            return (200,String(decoding:try! JSONSerialization.data(withJSONObject:result),as:UTF8.self))
        }
        let address = try await client.bondAddress(month:month, authorization:pair.authorization())
        XCTAssertEqual(address,"bcrt1qsyntheticrecipient")
        month = "2099-11"
        do { _ = try await client.bondAddress(month:"2099-12", authorization:pair.authorization()); XCTFail("Accepted a different unlock month") } catch {}
        month = "2099-12"; wallet = "other.jmdat"
        do { _ = try await client.bondAddress(month:month, authorization:pair.authorization()); XCTFail("Accepted another wallet") } catch {}
    }
    func testBondFundingSweepBindsOnlyReviewedInputsAndRejectsChange() throws {
        let points = [String(repeating:"a",count:64)+":0",String(repeating:"b",count:64)+":1"]
        func draft(_ inputs: [String]) throws -> JoinBlaketSendDraft {
            try JoinBlaketSendDraft(jar:3, destination:"bcrt1qsyntheticrecipient", amountSat:20000, feeRateMillisatVb:1000, maxFeeSat:500, bondLocktime:2100000000, fundingInputs:inputs, id:String(repeating:"a",count:64))
        }
        XCTAssertThrowsError(try draft([])); XCTAssertThrowsError(try draft([points[0],points[0]]))
        XCTAssertThrowsError(try draft(["invalid"])); let send = try draft(points)
        let body = try JSONSerialization.jsonObject(with:send.body()) as! [String:Any]
        XCTAssertEqual(body["input_utxos"] as? [String],points); XCTAssertEqual(body["send_max"] as? Bool,true)
        XCTAssertEqual(body["amount_sat"] as? UInt64,0); XCTAssertEqual(body["max_total_sat"] as? UInt64,20000)
        let file = Bundle.module.url(forResource:"jam-send-review", withExtension:"json", subdirectory:"Fixtures")!
        let cases = try JSONSerialization.jsonObject(with: Data(contentsOf:file)) as! [[String:Any]]
        let saved = cases.first { $0["name"] as? String == "reviewed bond funding" }!["review"] as! [String:Any]
        func verify(_ used: [String]?, _ change: Int?, _ amount: Int = 20000, paired: Bool = false) throws {
            var review = saved, quote = saved["quote"] as! [String:Any]
            quote["inputs"] = used?.map { ["outpoint":$0] }; quote["change_sat"] = change
            quote["jar"] = 3; quote["total_sat"] = amount; quote["amount_sat"] = amount - (quote["fee_sat"] as! Int)
            review["quote"] = quote
            let parsed = try JoinBlaketSendReview(data:JSONSerialization.data(withJSONObject:review))
            try parsed.validate(draft:send, wallet:"fixture.jmdat", identity:"xbt-regtest:" + String(repeating:"c",count:64), paired:paired, now:2000000000)
        }
        XCTAssertNoThrow(try verify(points.reversed(),0))
        XCTAssertThrowsError(try verify([points[0],points[0]],0)); XCTAssertThrowsError(try verify(points,1))
        XCTAssertThrowsError(try verify(nil,nil)); XCTAssertNoThrow(try verify(nil,nil,paired:true))
        XCTAssertThrowsError(try verify(nil,nil,21000,paired:true))
    }
    func testRecoveryMatchesSharedCases() throws {
        let url = Bundle.module.url(forResource: "jam-recovery", withExtension: "json", subdirectory: "Fixtures")!
        let cases = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [[String: Any]]
        for item in cases {
            let data = try JSONSerialization.data(withJSONObject: item["payment"]!)
            do {
                let payment = try JSONDecoder().decode(JoinBlaketPayment.self, from: data)
                try payment.validate(wallet: "fixture.jmdat")
                XCTAssertEqual(item["valid"] as? Bool, true, item["name"] as! String)
                XCTAssertFalse(payment.state.label.lowercased().contains("successful"))
                if let quote = payment.quote, quote.purpose != "send" {
                    XCTAssertEqual(quote.bondUnlockDescription, quote.bond_locktime == nil ? "Unavailable — check your Jam host" : "2030-01-01 00:00 UTC")
                }
            } catch { XCTAssertEqual(item["valid"] as? Bool, false, item["name"] as! String) }
        }
    }
    func testRecoveryChecksAreReadOnlyAndFailuresDoNotReplay() async throws {
        let auth = try JoinBlaketAuthorization(wallet: "fixture.jmdat", token: "synthetic-token")
        let url = Bundle.module.url(forResource: "jam-recovery", withExtension: "json", subdirectory: "Fixtures")!
        let cases = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [[String: Any]]
        let record = try JSONSerialization.data(withJSONObject: cases[3]["payment"]!)
        let body = String(decoding: record, as: UTF8.self)
        var code = 200
        JamStub.route = { request in
            if request.url!.path == "/api/v1/session" { return (200, "{\"session\":true,\"wallet_name\":\"fixture.jmdat\",\"maker_running\":false,\"coinjoin_in_process\":false,\"rescanning\":false}") }
            return (code, request.url!.path.hasSuffix("/payments") ? "{\"payments\":[" + body + "]}" : body)
        }
        let c = try client()
        let rows = try await c.payments(auth)
        XCTAssertEqual(rows.count, 1)
        let checked = try await c.checkPayment(id: rows[0].id, authorization: auth)
        XCTAssertEqual(checked.state, .unknown)
        XCTAssertEqual(JamStub.requests.count, 4)
        XCTAssertTrue(JamStub.requests.allSatisfy { $0.httpMethod == "GET" && $0.url?.query == nil })
        code = 504; JamStub.requests = []
        do { _ = try await c.checkPayment(id: rows[0].id, authorization: auth); XCTFail("Must surface timeout") } catch {}
        XCTAssertEqual(JamStub.requests.count, 2)
        JamStub.requests = []
        do { _ = try await c.checkPayment(id: "../commit", authorization: auth); XCTFail("Must reject bad id") } catch {}
        XCTAssertTrue(JamStub.requests.isEmpty)
        code = 404
        do { _ = try await c.payments(auth); XCTFail("Missing companion is not empty history") } catch {}
    }
    func testRelativeMakerFeesUseExactFractionsAndPairingPreservesMode() async throws {
        let auth = try JoinBlaketAuthorization(wallet: "fixture.jmdat", token: "synthetic-token")
        JamStub.route = { request in
            if request.url!.path.hasSuffix("/maker-capacity") { return (404, "{}") }
            return (200, request.url!.path == "/api/v1/session" ? "{\"session\":true,\"wallet_name\":\"fixture.jmdat\",\"maker_running\":false,\"coinjoin_in_process\":false,\"rescanning\":false}" : "{}")
        }
        let c = try client()
        for rate in JoinBlaketMakerFee.rates {
            try await c.startMaker(minimumSat: 100000, feeSat: 0, authorization: auth, relativeFee: rate)
            let body = try JSONSerialization.jsonObject(with: JamStub.bodies.last!) as! [String:String]
            XCTAssertEqual(body["cjfee_r"], rate); XCTAssertEqual(body["cjfee_a"], "0"); XCTAssertEqual(body["ordertype"], "sw0reloffer")
        }
        JamStub.requests = []
        do { try await c.startMaker(minimumSat: 100000, feeSat: 123, authorization: auth); XCTFail("Off-grid fee") } catch {}
        do { try await c.startMaker(minimumSat: 100000, feeSat: 100, authorization: auth, relativeFee: "0.00005"); XCTFail("Mixed fee modes") } catch {}
        XCTAssertTrue(JamStub.requests.isEmpty)
        XCTAssertEqual(JoinBlaketMakerFee.label("0.00005"), "0.005%")
        let pair = try JoinBlaketPairing(text: pairingText())
        let configuration = URLSessionConfiguration.ephemeral; configuration.protocolClasses = [JamStub.self]
        let paired = try JoinBlaketClient(connection: pair.connection, configuration: configuration, pairing: pair)
        JamStub.reply = "{\"session\":true,\"wallet_name\":\"fixture.jmdat\",\"maker_running\":false,\"coinjoin_in_process\":false,\"rescanning\":false}"
        JamStub.route = nil
        try await paired.startMaker(minimumSat: 100000, feeSat: 0, authorization: pair.authorization(), relativeFee: "0.00005")
        let fields = try JSONSerialization.jsonObject(with: JamStub.bodies.last!) as! [String: Any]
        XCTAssertEqual(fields["operation"] as? String, "start_maker")
        XCTAssertEqual(fields["relative_fee"] as? String, "0.00005")
        XCTAssertEqual(fields["minimum_sat"] as? Int, 100000)
        XCTAssertNil(fields["fee_sat"])
        XCTAssertTrue(JamStub.requests.allSatisfy { $0.url?.path == "/api/v1/paired-jars/request" })
        JamStub.requests = []
        do { _ = try await paired.discardPayment(id: String(repeating: "a", count: 64), authorization: pair.authorization()); XCTFail("Management pairing cannot discard") } catch {}
        XCTAssertTrue(JamStub.requests.isEmpty)
    }
    func testMakerCapacityChecksExactTermsAndFailsClosedBeforeStart() async throws {
        let pair = try JoinBlaketPairing(text: pairingText())
        for paired in [false, true] {
            let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [JamStub.self]
            let client = try JoinBlaketClient(connection: pair.connection, configuration: config, pairing: paired ? pair : nil)
            var maximum = 100_000, guaranteed = 100_000, status = "insufficient", code = 200
            var starts = 0
            JamStub.route = { request in
                let body = try? JSONSerialization.jsonObject(with: JamStub.bodies.last!) as? [String: Any]
                let op = paired ? body?["operation"] as? String : request.url!.lastPathComponent
                switch op {
                case "status", "session":
                    return (200,#"{"session":true,"wallet_name":"fixture.jmdat","maker_running":false,"coinjoin_in_process":false,"rescanning":false,"maker_capacity_check":true}"#)
                case "maker_capacity", "maker-capacity":
                    if paired { XCTAssertEqual(body?["minimum_sat"] as? Int, 100_000); XCTAssertEqual(body?["fee_sat"] as? Int, 100) }
                    else { XCTAssertEqual(body?["minsize"] as? String, "100000"); XCTAssertEqual(body?["cjfee_a"] as? String, "100") }
                    return (code, "{\"wallet\":\"fixture.jmdat\",\"status\":\"\(status)\",\"minimum_sat\":100000,\"eligible_balance_sat\":190000,\"max_fillable_sat\":\(maximum),\"guaranteed_max_sat\":\(guaranteed),\"change_reserve_sat\":27301}")
                case "start", "start_maker": starts += 1; return (200,"{}")
                default: XCTFail("Unexpected operation"); return (500,"{}")
                }
            }
            let auth = try pair.authorization()
            let capacity = try await client.makerCapacity(minimumSat: 100_000, feeSat: 100, authorization: auth)
            XCTAssertEqual(capacity?.status, .insufficient); XCTAssertEqual(starts, 0)
            do { try await client.startMaker(minimumSat: 100_000, feeSat: 100, authorization: auth); XCTFail("Equal maximum blocks start") }
            catch JoinBlaketError.insufficientMakerCapacity(let reported) { XCTAssertEqual(reported, 100_000) }
            maximum += 1; status = "variable"
            try await client.startMaker(minimumSat: 100_000, feeSat: 100, authorization: auth)
            XCTAssertEqual(starts, 1)
            guaranteed = maximum; status = "ready"; code = 503
            do { try await client.startMaker(minimumSat: 100_000, feeSat: 100, authorization: auth); XCTFail("Offline preflight") } catch {}
            XCTAssertEqual(starts, 1)
            code = 200; status = "malformed"
            do { try await client.startMaker(minimumSat: 100_000, feeSat: 100, authorization: auth); XCTFail("Malformed preflight") } catch {}
            XCTAssertEqual(starts, 1)
            if paired {
                code = 404
                do { try await client.startMaker(minimumSat: 100_000, feeSat: 100, authorization: auth); XCTFail("Capable proxy 404") } catch {}
                XCTAssertEqual(starts, 1)
                code = 200; status = "unsupported"
                let legacy = try await client.makerCapacity(minimumSat: 100_000, feeSat: 100, authorization: auth)
                XCTAssertNil(legacy)
            }
        }
    }
    func testDiscardRejectsSubmittedPaymentsAndDoesNotRetryLostResponse() async throws {
        let auth = try JoinBlaketAuthorization(wallet: "fixture.jmdat", token: "synthetic-token"), id = String(repeating: "a", count: 64)
        let fixture = Bundle.module.url(forResource: "jam-recovery", withExtension: "json", subdirectory: "Fixtures")!
        let cases = try JSONSerialization.jsonObject(with: Data(contentsOf: fixture)) as! [[String:Any]]
        var row = cases[0]["payment"] as! [String:Any]; row["id"] = id
        var state = "prepared", lost = false
        JamStub.route = { request in
            if request.url!.path == "/api/v1/session" { return (200, "{\"session\":true,\"wallet_name\":\"fixture.jmdat\",\"maker_running\":false,\"coinjoin_in_process\":false,\"rescanning\":false}") }
            row["state"] = request.httpMethod == "POST" ? "cancelled" : state
            return (lost && request.httpMethod == "POST" ? 504 : 200, String(decoding: try! JSONSerialization.data(withJSONObject: row), as: UTF8.self))
        }
        let c = try client()
        let cancelled = try await c.discardPayment(id: id, authorization: auth); XCTAssertEqual(cancelled.state, .cancelled)
        XCTAssertEqual(JamStub.requests.filter { $0.httpMethod == "POST" }.count, 1)
        for next in ["submitting","unknown","submitted"] {
            state = next; JamStub.requests = []
            do { _ = try await c.discardPayment(id: id, authorization: auth); XCTFail("Must retain uncertain submission") } catch {}
            XCTAssertFalse(JamStub.requests.contains { $0.httpMethod == "POST" })
        }
        state = "prepared"; lost = true; JamStub.requests = []
        do { _ = try await c.discardPayment(id: id, authorization: auth); XCTFail("Lost reply") } catch {}
        XCTAssertEqual(JamStub.requests.filter { $0.httpMethod == "POST" }.count, 1)
    }
    func testOrderBookFixturesAndSorting() throws {
        struct Case: Decodable { let name: String; let valid: Bool; let value: JoinBlaketMarket }
        let url = Bundle.module.url(forResource: "jars-orderbook", withExtension: "json", subdirectory: "Fixtures")!
        let rows = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [[String: Any]]
        for row in rows {
            let data = try JSONSerialization.data(withJSONObject: row)
            let result = Result { let item = try JSONDecoder().decode(Case.self, from: data); try item.value.validate(amount: 50000, now: 2000000000); return item.value }
            XCTAssertEqual((try? result.get()) != nil, row["valid"] as? Bool, row["name"] as! String)
            if let book = try? result.get(), book.offers != nil {
                XCTAssertEqual(book.visibleOffers(eligibleOnly: false, largestFirst: false).map(\.id), [1,0,2])
                XCTAssertEqual(book.visibleOffers(eligibleOnly: true, largestFirst: false).map(\.id), [0])
                XCTAssertEqual(book.visibleOffers(eligibleOnly: false, largestFirst: true).map(\.id), [2,1,0])
            }
        }
    }
    func testMarketSummaryRejectsWrongAmountAndExpires() throws {
        let now = Int64(Date().timeIntervalSince1970)
        let data = try JSONSerialization.data(withJSONObject:["amount_sat":100000,"fetched_at":now,"book_updated_at":now,"status":"fresh","maker_count":2,"median_fee_sat":"75.5"])
        let value = try JSONDecoder().decode(JoinBlaketMarket.self, from: data)
        try value.validate(amount:100000, now:now)
        XCTAssertThrowsError(try value.validate(amount:200000, now:now))
        XCTAssertTrue(value.summary(now:Date(timeIntervalSince1970:Double(now+121))).contains("stale"))
    }
    func testMakerListingRequiresCurrentAuthenticatedNicknameAndFullBook() async throws {
        let now = Int64(Date().timeIntervalSince1970)
        let pair = try JoinBlaketPairing(text: pairingText())
        let url = Bundle.module.url(forResource: "jars-orderbook", withExtension: "json", subdirectory: "Fixtures")!
        let cases = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [[String: Any]]
        var book = cases[0]["value"] as! [String: Any]
        book["fetched_at"] = now; book["book_updated_at"] = now
        // This counterparty is outside the comparison amount and sorts last without ownership.
        let nickname = "J5SyntheticC"
        var session: [String: Any] = ["session": true, "wallet_name": pair.wallet, "maker_running": true,
            "rescanning": false, "coinjoin_in_process": false, "nickname": nickname]
        func json(_ object: [String: Any]) throws -> String {
            String(decoding: try JSONSerialization.data(withJSONObject: object), as: UTF8.self)
        }
        for paired in [false, true] {
            let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [JamStub.self]
            let client = try JoinBlaketClient(connection: pair.connection, configuration: config, pairing: paired ? pair : nil)
            var operations: [String] = []
            JamStub.route = { request in
                let op: String
                if paired {
                    let fields = try! JSONSerialization.jsonObject(with: JamStub.bodies.last!) as! [String: Any]
                    op = fields["operation"] as! String
                } else {
                    XCTAssertEqual(request.httpMethod, "GET")
                    op = request.url!.path == "/api/v1/session" ? "status" : "market"
                }
                operations.append(op)
                return (200, try! json(op == "status" ? session : book))
            }
            let snapshot = try await client.marketWithSession(amount: 50_000, authorization: pair.authorization())
            XCTAssertEqual(operations, ["status", "market"])
            XCTAssertEqual(snapshot.session.makerNickname, nickname)
            XCTAssertEqual(snapshot.session.offerStatus(in: snapshot.market), "Your offer is listed in this snapshot.")
            XCTAssertEqual(snapshot.market.visibleOffers(eligibleOnly: false, largestFirst: false, pinning: nickname).first?.maker, nickname)
            XCTAssertFalse(snapshot.market.visibleOffers(eligibleOnly: true, largestFirst: false, pinning: nickname).contains { $0.maker == nickname })
            XCTAssertEqual(snapshot.session.offerStatus(in: snapshot.market, now: Date(timeIntervalSince1970: Double(now + 121))),
                           "Refresh the order book to check your offer.")
        }
        func status() throws -> JoinBlaketSession {
            try JSONDecoder().decode(JoinBlaketSession.self, from: JSONSerialization.data(withJSONObject: session))
        }
        let sample = try JSONDecoder().decode(JoinBlaketMarket.self, from: JSONSerialization.data(withJSONObject: book))
        session["nickname"] = nickname.lowercased()
        XCTAssertTrue(try status().offerStatus(in: sample)?.contains("has not appeared") == true)
        session.removeValue(forKey: "nickname")
        XCTAssertTrue(try status().offerStatus(in: sample)?.contains("hasn’t reported") == true)
        session["nickname"] = nickname + "\n"
        XCTAssertNil(try status().makerNickname)
        session["nickname"] = nickname; session["maker_running"] = false
        XCTAssertNil(try status().makerNickname)
        XCTAssertNil(try status().offerStatus(in: sample))
    }
    func testMakerReadinessMatchesSharedCases() throws {
        struct Case: Decodable {
            let name: String, minimum: String, fee: String
            let jars: [JoinBlaketJar]
            let session: JoinBlaketSession?
            let needsRefresh: Bool
            let expected: [String: Bool]
        }
        let url = Bundle.module.url(forResource: "maker-readiness", withExtension: "json", subdirectory: "Fixtures")!
        for item in try JSONDecoder().decode([Case].self, from: Data(contentsOf: url)) {
            let value = JoinBlaketMakerReadiness(minimum: item.minimum, fee: item.fee, jars: item.jars, session: item.session, needsRefresh: item.needsRefresh)
            XCTAssertEqual(["terms": value.terms, "funds": value.funds, "bond": value.bond, "server": value.server, "fresh": value.fresh, "canStart": value.canStart], item.expected, item.name)
        }
    }
    override func setUp() { JamStub.reply = "{}"; JamStub.status = 200; JamStub.failure = nil; JamStub.requests = []; JamStub.bodies = []; JamStub.route = nil }
    func testBondMonthHasStrictUtcFutureBoundary() throws {
        let now = ISO8601DateFormatter().date(from: "2030-05-01T00:00:00Z")!
        for month in ["2030-05", "2030-04", "2030-00", "2030-13", "2030-6", "2100-01", "2019-12", "2031-01/other", "２０３１-01"] {
            XCTAssertThrowsError(try JoinBlaketBond.validate(month: month, now: now), month)
        }
        for month in ["2030-06", "2032-02", "2099-12"] { try JoinBlaketBond.validate(month: month, now: now) }
    }
    func testBondRegistersOnlyReviewedMonthAndDoesNotReplay() async throws {
        let auth = try JoinBlaketAuthorization(wallet: "wallet.jmdat", token: "synthetic-token")
        let state = "{\"session\":true,\"maker_running\":false,\"coinjoin_in_process\":false,\"wallet_name\":\"wallet.jmdat\",\"rescanning\":false}"
        var failAddress = false
        JamStub.route = { request in
            if request.url?.path == "/api/v1/session" { return (200, state) }
            return (failAddress ? 504 : 200, "{\"address\":\"bc1qsyntheticbond\"}")
        }
        let address = try await client().bondAddress(month: "2099-12", authorization: auth)
        XCTAssertEqual(address, "bc1qsyntheticbond")
        XCTAssertEqual(JamStub.requests.map { $0.url!.path }, ["/api/v1/session", "/api/v1/wallet/wallet.jmdat/address/timelock/new/2099-12"])
        XCTAssertTrue(JamStub.requests.allSatisfy { $0.httpMethod == "GET" && $0.url?.query == nil })
        JamStub.requests = []; failAddress = true
        do { _ = try await client().bondAddress(month: "2099-12", authorization: auth); XCTFail("Must surface uncertain response") } catch {}
        XCTAssertEqual(JamStub.requests.count, 2, "One status check and one address request; no replay")
        JamStub.requests = []
        do { _ = try await client().bondAddress(month: "2020-01", authorization: auth); XCTFail("Must reject past date") } catch {}
        XCTAssertTrue(JamStub.requests.isEmpty)
        do { _ = try await client().bondAddress(month: "2099-12", authorization: JoinBlaketAuthorization(wallet: "other.jmdat", token: "synthetic-token")); XCTFail("Must reject other wallet") } catch {}
        XCTAssertEqual(JamStub.requests.count, 1)
    }
    private func client() throws -> JoinBlaketClient {
        var connection = JoinBlaketConnection(); connection.endpoint = "https://jam.example.invalid"
        let configuration = URLSessionConfiguration.ephemeral; configuration.protocolClasses = [JamStub.self]
        return try JoinBlaketClient(connection: connection, configuration: configuration)
    }
    func testUnlockPassphraseIsExplicitAndNeverPutInURL() async throws {
        JamStub.reply = "{\"walletname\":\"wallet.jmdat\",\"token\":\"synthetic-token\"}"
        _ = try await client().unlock(wallet: "wallet.jmdat", password: "synthetic-password", passphrase: "synthetic-passphrase")
        let body = try JSONSerialization.jsonObject(with: JamStub.bodies[0]) as! [String: String]
        XCTAssertEqual(body["bip39_passphrase"], "synthetic-passphrase")
        XCTAssertEqual(body["password"], "synthetic-password")
        XCTAssertNil(JamStub.requests[0].url?.query)
        _ = try await client().unlock(wallet: "wallet.jmdat", password: "synthetic-password")
        let empty = try JSONSerialization.jsonObject(with: JamStub.bodies[1]) as! [String: String]
        XCTAssertNil(empty["bip39_passphrase"])
    }
    func testReceiveUsesSelectedJarAndNeverRetriesMutation() async throws {
        let auth = try JoinBlaketAuthorization(wallet: "wallet.jmdat", token: "synthetic-token")
        JamStub.reply = "{\"address\":\"synthetic-address\"}"
        let address = try await client().receiveAddress(jar: 3, authorization: auth)
        XCTAssertEqual(address, "synthetic-address")
        XCTAssertEqual(JamStub.requests.last?.url?.path, "/api/v1/wallet/wallet.jmdat/address/new/3")
        JamStub.requests = []; JamStub.failure = .timedOut
        do { _ = try await client().receiveAddress(jar: 3, authorization: auth); XCTFail("Must report uncertainty") } catch {}
        XCTAssertEqual(JamStub.requests.count, 1)
    }
    func testWrongWalletAndExpiredAuthorizationStopRefresh() async throws {
        let auth = try JoinBlaketAuthorization(wallet: "expected.jmdat", token: "synthetic-token")
        JamStub.reply = "{\"session\":true,\"maker_running\":false,\"coinjoin_in_process\":false,\"wallet_name\":\"different.jmdat\",\"rescanning\":false}"
        do { _ = try await client().coins(auth); XCTFail("Must reject other wallet") } catch {}
        XCTAssertEqual(JamStub.requests.count, 1)
        JamStub.requests = []; JamStub.status = 401
        do { _ = try await client().status(auth); XCTFail("Must reject expired token") } catch {}
        XCTAssertEqual(JamStub.requests.count, 1)
    }
    func testWalletPathsCannotEscapeAndTokenIsRedacted() async throws {
        let auth = try JoinBlaketAuthorization(wallet: "../other", token: "synthetic-secret")
        XCTAssertFalse(String(describing: auth).contains("synthetic-secret"))
        do { _ = try await client().receiveAddress(jar: 0, authorization: auth); XCTFail("Must reject path traversal") } catch {}
        XCTAssertTrue(JamStub.requests.isEmpty)
        do { _ = try await client().receiveAddress(jar: 5, authorization: auth); XCTFail("Must reject unknown jar") } catch {}
        XCTAssertTrue(JamStub.requests.isEmpty)
    }
    func testTransportPolicyRejectsClearnetHTTPAndUnroutedOnion() {
        for endpoint in ["http://start.local:28183", "https://example.onion"] {
            var c = JoinBlaketConnection(); c.endpoint = endpoint
            XCTAssertThrowsError(try c.validate())
        }
    }
}
