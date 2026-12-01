package xyz.paperclip.wallet

import org.json.JSONObject
import java.util.UUID

internal data class JoinBlaketSendDraft(val jar: Int, val destination: String, val amountSat: Long,
	val feeRateMillisatVb: Long, val maxFeeSat: Long,
	val id: String = (UUID.randomUUID().toString() + UUID.randomUUID().toString()).replace("-", ""),
	val coinjoin: Boolean = false, val bondLocktime: Long? = null, val bondOutpoint: String? = null, val fundingInputs: List<String>? = null) {
	val purpose: String get() = if (bondOutpoint != null) "withdraw_bond" else if (bondLocktime == null) "send" else "fund_bond"
	val sweepsInputs: Boolean get() = fundingInputs != null || bondOutpoint != null
	init { validate() }
	fun validate() {
		if (fundingInputs != null) require(bondOutpoint == null && bondLocktime != null && !coinjoin && maxFeeSat < amountSat &&
			fundingInputs.size in 1..200 && fundingInputs.distinct().size == fundingInputs.size && fundingInputs.all(JoinBlaketBondCoin::validOutpoint)) { "Select distinct confirmed coins from one jar" }
		if (bondOutpoint != null) require(JoinBlaketBondCoin.validOutpoint(bondOutpoint) && jar == 0 && !coinjoin && maxFeeSat < amountSat && bondLocktime != null && bondLocktime in 1_577_836_800L..4_099_766_400L) { "Select one bond for full withdrawal" }
		else require(bondLocktime == null || (!coinjoin && bondLocktime > java.time.Instant.now().epochSecond && bondLocktime <= 4_099_766_400L)) { "Review the future bond unlock date; bond funding cannot use CoinJoin" }
		require(JoinBlaketPayment.validId(id) && jar in 0..4 && destination.matches(Regex("[A-Za-z0-9]{14,90}"))) { "Review the jar and XBT address" }
		require(amountSat in 1..2_100_000_000_000_000L && maxFeeSat > 0 && maxFeeSat <= 2_100_000_000_000_000L - amountSat && feeRateMillisatVb in 1000..10_000_000) { "Review the amount and mining fee limit" }
	}
	fun checkFundingInputs(quote: JSONObject, paired: Boolean) {
		val selected = fundingInputs ?: return
		// The paired proxy verifies input equality and zero change before redacting both fields.
		if (paired && !quote.has("inputs") && !quote.has("change_sat")) return
		val rows = quote.getJSONArray("inputs")
		val used = (0 until rows.length()).map { rows.getJSONObject(it).getString("outpoint") }
		val change = quote.get("change_sat")
		require(used.size == selected.size && used.toSet() == selected.toSet() && (change == 0 || change == 0L)) { "Jam changed the selected bond inputs" }
	}
	fun body(): JSONObject {
		validate()
		return JSONObject().put("id",id).put("purpose",purpose).put("jar",jar).put("destination",destination)
			.put("amount_sat",if(sweepsInputs) 0 else amountSat).put("send_max",sweepsInputs).put("fee_rate_millisat_vb",feeRateMillisatVb)
			.put("max_fee_sat",maxFeeSat).put("max_total_sat",if(sweepsInputs) amountSat else amountSat+maxFeeSat).put("rbf",!coinjoin).put("coinjoin",coinjoin).apply { bondLocktime?.let { put("bond_locktime",it) }; (fundingInputs ?: bondOutpoint?.let(::listOf))?.let { put("input_utxos",org.json.JSONArray(it)) } }
	}
}

internal data class JoinBlaketSendReview(val payment: JoinBlaketPayment, val approval: String,
	val walletIdentity: String, val network: String, val expires: Long) {
	companion object {
		fun parse(value: JSONObject, wallet: String): JoinBlaketSendReview {
			val q = value.getJSONObject("quote"); val expires = value.get("expires")
			require((expires is Int || expires is Long) && q.get("rbf") == (q.opt("coinjoin") != true)) { "Invalid Jam payment review" }
			return JoinBlaketSendReview(JoinBlaketPayment.parse(value,wallet),value.getString("approval"),q.getString("wallet_identity"),q.getString("network"),(expires as Number).toLong())
		}
	}
	fun validate(draft: JoinBlaketSendDraft, wallet: String, identity: String, now: Long = java.time.Instant.now().epochSecond) {
		draft.validate()
		val q = checkNotNull(payment.quote)
		require(payment.id == draft.id && payment.state == "prepared" && JoinBlaketPayment.validId(approval) && expires > now && expires <= now+300 &&
			walletIdentity == identity && network in setOf("xbt-mainnet","xbt-testnet","xbt-signet","xbt-regtest") &&
			identity.startsWith("$network:") && JoinBlaketPayment.validId(identity.removePrefix("$network:")) &&
			q.wallet == wallet && q.purpose == draft.purpose && q.bondLocktime == draft.bondLocktime && q.jar == draft.jar && q.destination == draft.destination && q.coinjoin == draft.coinjoin && q.bondOutpoint == draft.bondOutpoint && (if(draft.sweepsInputs) q.totalSat == draft.amountSat else q.amountSat == draft.amountSat) && q.feeSat <= draft.maxFeeSat) { "Jam review changed or expired. Check payment activity before another action." }
	}
}

private suspend fun JoinBlaketClient.sendIdentity(auth: JoinBlaketAuthorization): String {
	val value = request(listOf("wallet",auth.wallet,"paperclip","identity"),auth)
	require(value.getString("wallet") == auth.wallet) { "Jam wallet changed" }
	return value.getString("identity").also {
		val parts = it.split(':')
		require(parts.size == 2 && parts[0] in setOf("xbt-mainnet","xbt-testnet","xbt-signet","xbt-regtest") && JoinBlaketPayment.validId(parts[1])) { "Invalid Jam wallet identity" }
	}
}

internal suspend fun JoinBlaketClient.prepareSend(draft: JoinBlaketSendDraft, auth: JoinBlaketAuthorization): JoinBlaketSendReview {
	require(canDiscardReviews) { "This pairing permits management only" }
	draft.validate()
	val identity = sendIdentity(auth)
	val features = request(listOf("paperclip","capabilities"),auth)
	require(features.get("version") in listOf(1,2) && features.get("reviewed_direct_send") == true &&
		(!draft.coinjoin || (features.get("version") == 2 && features.opt("coinjoin_payments") == true))) { "Update the Jam companion before sending" }
	require(draft.bondLocktime == null || features.opt(if(draft.bondOutpoint == null) "bond_funding" else "bond_withdrawal") == true) { "Update the Jam companion before funding a bond" }
	val prepared = request(listOf("wallet",auth.wallet,"paperclip","payments"),auth,draft.body(),preparingCoinJoin=draft.coinjoin)
	draft.checkFundingInputs(prepared.getJSONObject("quote"), isPaired)
	val review = JoinBlaketSendReview.parse(prepared,auth.wallet)
	review.validate(draft,auth.wallet,identity)
	return review
}

internal suspend fun JoinBlaketClient.commitSend(review: JoinBlaketSendReview, draft: JoinBlaketSendDraft, auth: JoinBlaketAuthorization): JoinBlaketPayment {
	require(canDiscardReviews) { "This pairing permits management only" }
	review.validate(draft,auth.wallet,review.walletIdentity)
	val identity = sendIdentity(auth)
	require(identity == review.walletIdentity) { "Jam wallet changed since review" }
	val path = listOf("wallet",auth.wallet,"paperclip","payments",draft.id)
	val saved = request(if (isPaired) path + "review" else path,auth)
	val current = JoinBlaketPayment.parse(saved,auth.wallet)
	require(current.id == draft.id && current.quote == review.payment.quote) { "Jam payment changed" }
	if (current.needsCheck || current.state == "submitted") return current
	draft.checkFundingInputs(saved.getJSONObject("quote"), isPaired)
	val checked = JoinBlaketSendReview.parse(saved,auth.wallet)
	checked.validate(draft,auth.wallet,identity)
	require(checked.approval == review.approval) { "Jam approval changed" }
	val result = JoinBlaketPayment.parse(request(path + "commit",auth,JSONObject().put("approval",review.approval),walletIdentity=review.walletIdentity),auth.wallet)
	require(result.id == draft.id && result.quote == review.payment.quote && (result.needsCheck || result.state == "submitted")) { "Check Jars payment activity before another action" }
	return result
}
