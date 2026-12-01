package xyz.paperclip.wallet

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class PortablePaymentRecoveryTest {
	private val hash = "1".repeat(64)
	private val token = "a".repeat(32)
	private fun node() = JSONObject().put("hash", hash.uppercase()).put("wallet", "ours").put("state", "pending")
		.put("endpoint", "https://original.test").put("implementation", "cln").put("invoice", "private-invoice")
		.put("credential", "private-credential")
	private fun bridge() = JSONObject().put("hash", hash).put("wallet", "ours").put("submitted", true)
		.put("quote", JSONObject().put("token", token).put("preimage", "private-preimage")).put("source", "node")
		.put("node_endpoint", "https://original.test/private-path").put("node_implementation", "cln")
	@Test fun expiredIncomingBridgeStillNeedsItsOriginalNodeReceipt() {
		val incoming = bridge().put("receive", true).put("funding", "not_sent").put("bridge", "expired")
		assertEquals(1, PortablePaymentRecovery.export(hash, "ours", null, null, null, JSONArray().put(incoming)).getJSONArray("records").length())
		incoming.put("node_state", "ended")
		assertFalse(PortablePaymentRecovery.unsettledBridge(incoming))
	}
	@Test fun originalNodeReviewSeparatesPrivateRouteFromDisplayOrigin() {
		val notice = RecoveryNotice("wallet", "node_payment", hash, "")
		val c = NodeConnection("cln", "https://original.test/private-path", "AAAA")
		val first = RecoveryNodeReview.from(notice, c)
		assertEquals("https://original.test", first.origin)
		assertFalse(first.toString().contains("private-path"))
		assertNotEquals(first, RecoveryNodeReview.from(notice, c.copy(endpoint = "https://original.test/another-path")))
	}
	@Test fun guardsUnknownLightningOfferHashAndAllowsUnrelatedPayments() {
		for (destination in listOf("LNO1offer", "merchant@example.test", "LNURLP://example.test/pay", "bitcoin:?lno=offer"))
			assertTrue(PortablePaymentRecovery.mayUseLightning(destination))
		assertFalse(PortablePaymentRecovery.mayUseLightning("tark1address"))
		val refs = listOf(JSONObject().put("kind", "bridge_send").put("paymentHash", hash))
		assertTrue(PortablePaymentRecovery.blocksWalletPayment(refs, true, null))
		assertTrue(PortablePaymentRecovery.blocksWalletPayment(refs, true, hash))
		assertFalse(PortablePaymentRecovery.blocksWalletPayment(refs, true, "2".repeat(64)))
		assertFalse(PortablePaymentRecovery.blocksWalletPayment(refs, false, null))
		assertTrue(PortablePaymentRecovery.blocksWalletPayment(listOf(JSONObject().put("kind", "wallet_warning")), false, null))
	}
	@Test fun rejectsMalformedPrivateOrDowngradedArchives() {
		val envelope = PortablePaymentRecovery.export(hash, "ours", null, null, node(), null)
		PortablePaymentRecovery.validate(envelope)
		for (key in listOf("invoice", "credential", "preimage", "bridgeStatusToken")) {
			val copy = JSONObject(envelope.toString())
			copy.getJSONArray("records").getJSONObject(0).put(key, token)
			assertThrows(Exception::class.java) { PortablePaymentRecovery.validate(copy) }
		}
		val unsafe = JSONObject(envelope.toString())
		unsafe.getJSONArray("records").getJSONObject(0).put("nodeEndpoint", "https://user:pw@example.test/")
		assertThrows(Exception::class.java) { PortablePaymentRecovery.validate(unsafe) }
		val malformed = JSONObject(envelope.toString()).put("unexpected", true)
		assertThrows(Exception::class.java) { PortablePaymentRecovery.validate(malformed) }
		val v2 = JSONObject().put("version", 2).put("appRecovery", envelope)
		assertTrue(assertThrows(Exception::class.java) { BackupArchive.validate(v2) }.message!!.contains("recovery records"))
	}

	@Test fun exportFiltersOwnerOutcomeAndSecretFieldsAndPreservesReferences() {
		val mine = bridge()
		val bridges = JSONArray().put(mine).put(bridge().put("wallet", "other")).put(bridge().put("verified", true))
		val imported = JSONArray().put(JSONObject().put("kind", "wallet_warning"))
		val warning = JSONObject().put("state", "unknown").put("destination", "private-recipient")
		val result = PortablePaymentRecovery.export(hash, "ours", imported, warning, node(), bridges)
		val rows = PortablePaymentRecovery.records(result.getJSONArray("records"))
		assertEquals(listOf("wallet_warning", "node_payment", "bridge_send"), rows.map { it.getString("kind") })
		assertEquals("https://original.test", rows[1].getString("nodeEndpoint"))
		assertEquals(token, rows[2].getString("bridgeStatusToken"))
		assertFalse(rows[2].has("nodeEndpoint")); assertFalse(result.toString().contains("private-"))
		for (n in listOf(node().put("wallet", "other"), node().also { it.remove("wallet") }, node().put("state", "failed"))) {
			assertEquals(0, PortablePaymentRecovery.export(hash, "ours", null, null, n, null).getJSONArray("records").length())
		}
	}
}
