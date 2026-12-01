package xyz.paperclip.wallet

import java.net.URI
import org.json.JSONArray
import org.json.JSONObject

/** An encrypted archive carries status references, never the original payment request or approval. */
internal object PortablePaymentRecovery {
	private val hashPattern = Regex("[0-9a-f]{64}")
	private val tokenPattern = Regex("[0-9a-f]{32}")
	fun records(array: JSONArray?) = (0 until (array?.length() ?: 0)).map { array!!.getJSONObject(it) }

	private val referenceKeys = setOf("kind", "paymentHash", "txid", "attemptID", "nodeEndpoint", "nodeImplementation", "bridgeStatusToken")
	fun safeOrigin(value: String): Boolean {
		val uri = runCatching { URI(value) }.getOrNull() ?: return false
		return value.toByteArray().size <= 2048 && uri.scheme in listOf("http", "https") && !uri.host.isNullOrBlank() &&
			uri.rawUserInfo == null && uri.rawQuery == null && uri.rawFragment == null && uri.rawPath in listOf("", "/")
	}
	fun validate(envelope: JSONObject) {
		require(envelope.keys().asSequence().toSet() == setOf("version", "owner", "records") &&
			(envelope.opt("version") as? Number)?.toDouble() == 1.0 && hashPattern.matches(envelope.opt("owner") as? String ?: ""))
		val entries = envelope.getJSONArray("records")
		require(entries.length() <= 2048)
		for (r in records(entries)) {
			require(r.keys().asSequence().all { it in referenceKeys && r.get(it) is String })
			val kind = r.getString("kind")
			require(kind in setOf("wallet_warning", "node_payment", "bridge_send", "bridge_receive"))
			require(kind == "wallet_warning" || r.has("paymentHash"))
			for (key in listOf("paymentHash", "txid")) require(!r.has(key) || hashPattern.matches(r.getString(key)))
			require(!r.has("attemptID") || r.getString("attemptID").matches(Regex("[A-Za-z0-9_.-]{1,128}")))
			require(r.has("nodeEndpoint") == r.has("nodeImplementation"))
			require(!r.has("nodeEndpoint") || safeOrigin(r.getString("nodeEndpoint")) && r.getString("nodeImplementation") in setOf("lnd", "cln"))
			require(!r.has("bridgeStatusToken") || kind in setOf("bridge_send", "bridge_receive") && tokenPattern.matches(r.getString("bridgeStatusToken")))
		}
	}

	fun mayUseLightning(destination: String): Boolean {
		val value = PaymentInput.normalize(destination)
		// Offers, Lightning addresses, LNURL and multipath Bitcoin URIs can resolve to an invoice only at payment time.
		return value.startsWith("ln", ignoreCase = true) || '@' in value ||
			value.startsWith("bitcoin:", ignoreCase = true) && '?' in value
	}

	fun blocksWalletPayment(records: List<JSONObject>, lightning: Boolean, hash: String?) = records.any {
		it.opt("kind") == "wallet_warning" ||
			lightning && it.opt("kind") in setOf("node_payment", "bridge_send") && (hash == null || it.opt("paymentHash") == hash)
	}

	fun unsettledBridge(r: JSONObject): Boolean {
		if (!r.optBoolean("submitted") || r.optBoolean("verified")) return false
		if (r.optBoolean("receive")) return r.optString("node_state") !in setOf("paid", "ended")
		return !(r.optString("funding") in setOf("failed", "not_sent") && r.optString("bridge") in setOf("failed", "aborted", "expired"))
	}

	fun export(owner: String, wallet: String, imported: JSONArray?, warning: JSONObject?, node: JSONObject?, bridges: JSONArray?): JSONObject {
		require(hashPattern.matches(owner)) { "Update the wallet engine before saving a backup" }
		val result = JSONArray()
		val identities = mutableSetOf<List<String>>()
		fun add(r: JSONObject) {
			val fields = listOf("kind", "attemptID", "paymentHash", "txid", "nodeEndpoint", "nodeImplementation", "bridgeStatusToken")
			if (identities.add(fields.map { r.optString(it) })) {
				check(result.length() < 2048) { "Too many payment records for a portable backup" }
				result.put(r)
			}
		}
		fun nodeBinding(r: JSONObject, endpoint: String, implementation: String) {
			// A proxy path can contain a credential. Never copy an arbitrary path into a backup.
			if (safeOrigin(endpoint) && implementation in listOf("lnd", "cln"))
				r.put("nodeEndpoint", endpoint).put("nodeImplementation", implementation)
		}
		fun reference(r: JSONObject, key: String, value: String) {
			if (hashPattern.matches(value.lowercase())) r.put(key, value.lowercase())
		}
		records(imported).forEach(::add)
		if (warning != null && PaymentStatus.from(warning.optString("state")) !in listOf(PaymentStatus.COMPLETE, PaymentStatus.NOT_SENT)) {
			val r = JSONObject().put("kind", "wallet_warning")
			reference(r, "paymentHash", warning.optString("payment_hash"))
			reference(r, "txid", warning.optString("txid"))
			warning.optString("attempt_id").takeIf { it.matches(Regex("[A-Za-z0-9_.-]{1,128}")) }?.let { r.put("attemptID", it) }
			add(r)
		}
		if (node != null && node.opt("wallet") == wallet && node.optString("state") !in listOf("succeeded", "failed")) {
			val r = JSONObject().put("kind", "node_payment")
			reference(r, "paymentHash", node.optString("hash"))
			check(r.has("paymentHash")) { "Cannot back up an unidentified node payment" }
			nodeBinding(r, node.optString("endpoint"), node.optString("implementation"))
			add(r)
		}
		for (b in records(bridges)) {
			if (b.opt("wallet") != wallet || !unsettledBridge(b)) continue
			val r = JSONObject().put("kind", if (b.optBoolean("receive")) "bridge_receive" else "bridge_send")
			reference(r, "paymentHash", b.getString("hash"))
			check(r.has("paymentHash")) { "Cannot back up an unidentified Bridge payment" }
			nodeBinding(r, b.optString("node_endpoint"), b.optString("node_implementation"))
			val token = b.optJSONObject("quote")?.optString("token")?.lowercase()
			if (token != null && tokenPattern.matches(token)) r.put("bridgeStatusToken", token)
			add(r)
		}
		return JSONObject().put("version", 1).put("owner", owner).put("records", result)
	}

	fun legacy(r: JSONObject): JSONObject = JSONObject().put("state", "unknown")
		.put("payment_hash", r.opt("paymentHash")).put("txid", r.opt("txid")).put("attempt_id", r.opt("attemptID"))
}

/** Public display fields only. Status tokens never enter Compose or a ViewModel. */
data class RecoveryNotice(val wallet: String, val kind: String, val reference: String, val endpoint: String) {
	companion object {
		internal fun from(wallet: String, r: JSONObject) = RecoveryNotice(wallet, r.getString("kind"),
			listOf("paymentHash", "txid", "attemptID").mapNotNull { r.opt(it) as? String }.joinToString(" · "), r.optString("nodeEndpoint"))
	}
}

data class RecoveryNodeReview(val notice: RecoveryNotice, val implementation: String, val origin: String, val endpointDigest: String) {
	companion object {
		internal fun from(notice: RecoveryNotice, c: NodeConnection): RecoveryNodeReview {
			c.validate()
			val uri = URI(c.endpoint)
			val fingerprint = java.security.MessageDigest.getInstance("SHA-256").digest(c.endpoint.toByteArray())
				.joinToString("") { "%02x".format(it) }
			return RecoveryNodeReview(notice, c.implementation, "${uri.scheme}://${uri.rawAuthority}", fingerprint)
		}
	}
}
