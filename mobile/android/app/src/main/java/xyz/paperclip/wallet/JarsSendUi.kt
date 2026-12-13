package xyz.paperclip.wallet

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.selection.toggleable
import androidx.compose.ui.semantics.Role
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

@Composable internal fun JarsSendPage(client: JoinBlaketClient, auth: JoinBlaketAuthorization, jar: Int, name: String,
	close: () -> Unit, activity: () -> Unit, bond: Pair<String, String>? = null, withdrawal: JoinBlaketBondCoin? = null,
	fundingCoins: List<JarFundingCoin> = emptyList()) {
	val available = fundingCoins.filter { it.jar == jar }
	var selectedPoints by remember(jar, auth, bond, available) { mutableStateOf(emptySet<String>()) }
	val selectedCoins = available.filter { it.outpoint in selectedPoints }
	var destination by remember { mutableStateOf("") }; var amount by remember { mutableStateOf("") }
	var rate by remember { mutableStateOf("1") }; var feeLimit by remember { mutableStateOf("1000") }
	var coinjoin by remember { mutableStateOf(false) }; var busy by remember { mutableStateOf(false) }
	var submitting by remember { mutableStateOf(false) }
	var attempted by remember { mutableStateOf(false) }; var message by remember { mutableStateOf<String?>(null) }
	var draft by remember { mutableStateOf<JoinBlaketSendDraft?>(null) }
	var review by remember { mutableStateOf<JoinBlaketSendReview?>(null) }
	var result by remember { mutableStateOf<JoinBlaketPayment?>(null) }
	var scanningRecipient by remember(jar, auth, withdrawal, bond) { mutableStateOf(false) }
	if (scanningRecipient && !busy && !attempted && bond == null && review == null)
		QrScanner(onClose = { scanningRecipient = false }) { frame ->
			val payment = PaymentInput.onchainRecipient(frame, sweep = withdrawal != null)
			destination = payment.destination
			amount = payment.amount?.toString().orEmpty()
			message = "Check the recipient and amount before reviewing."
			true
		}
	val scroll = rememberScrollState()
	LaunchedEffect(review?.payment?.id, result?.state, attempted) { scroll.scrollTo(0) }
	val scope = rememberCoroutineScope()
	val focus = LocalFocusManager.current
	val keyboard = LocalSoftwareKeyboardController.current
	fun sats(value: Long) = java.text.NumberFormat.getIntegerInstance().format(value) + " sats"
	fun run(action: suspend () -> Unit) {
		if (busy) return
		focus.clearFocus(); keyboard?.hide()
		busy = true; message = null
		scope.launch {
			try { action() } catch (e: CancellationException) { throw e }
			catch (e: Exception) { message = e.message ?: "Check Jars payment activity before another action" }
			finally { busy = false }
		}
	}
	Column(Modifier.fillMaxHeight(0.94f).fillMaxWidth().padding(horizontal = 20.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
		Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = androidx.compose.ui.Alignment.CenterVertically) {
			Text(if(withdrawal != null) "Withdraw bond" else if(bond == null) "Jar payment" else "Fund fidelity bond", modifier = Modifier.weight(1f), style = MaterialTheme.typography.headlineSmall)
			TextButton(onClick = close) { Text("Close") }
		}
		Column(Modifier.weight(1f).verticalScroll(scroll).padding(bottom = 24.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
			WalletSurface {
				Column(Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
					val saved = review; val terms = draft; val receipt = result
					when {
						saved != null && terms != null && receipt == null -> {
							Text(if(terms.bondOutpoint != null) "Review bond withdrawal" else if(terms.bondLocktime == null) "Review jar payment" else "Review bond funding", style = MaterialTheme.typography.titleLarge)
							ReviewAmountHero(sats(checkNotNull(saved.payment.quote).amountSat), name, if (terms.bondOutpoint != null) "Recipient receives" else if (terms.bondLocktime != null) "Amount to lock" else if (terms.coinjoin) "CoinJoin" else "Direct · no CoinJoin")
							val q = checkNotNull(saved.payment.quote)
							if (terms.coinjoin) {
								ReviewDetailRow("Maker fees", sats(checkNotNull(q.makerFeeSat)))
								ReviewDetailRow("Your mining fee", sats(checkNotNull(q.miningFeeSat)))
								Text("With ${q.makerCount} makers · sent through your Jam node", style = MaterialTheme.typography.bodySmall)
								Text("CoinJoin does not use RBF. Discarding a review may leave coins reserved briefly.", style = MaterialTheme.typography.bodySmall)
							} else ReviewDetailRow("Mining fee", sats(q.feeSat))
							ReviewDetailRow("Total debit", sats(q.totalSat), emphasized = true)
							if (terms.bondLocktime != null) {
								ReviewDetailRow("Bond unlock date",q.bondUnlockDescription)
								Text(if (terms.bondOutpoint != null) "Withdraws this entire bond, less the mining fee. This bond will no longer support your maker." else "These coins cannot be spent before the unlock date. Bond funding is public; earnings are not guaranteed.",style=MaterialTheme.typography.bodySmall)
                                terms.bondOutpoint?.let { Text(it,style=MaterialTheme.typography.bodySmall) }
							}
							Text(terms.destination, style = MaterialTheme.typography.bodySmall)
							Text("Wallet: ${auth.wallet}", style = MaterialTheme.typography.bodySmall)
							Text("Review expires " + java.time.Instant.ofEpochSecond(saved.expires).atZone(java.time.ZoneId.systemDefault()).toLocalTime().withNano(0), style = MaterialTheme.typography.bodySmall)
							WalletPrimaryButton(enabled = !busy, modifier = Modifier.fillMaxWidth(), onClick = { run { submitting = true; review = null; result = client.commitSend(saved,terms,auth) } }) { Text(if (terms.bondOutpoint != null) "Withdraw bond" else if (terms.bondLocktime == null) "Send payment" else "Fund bond") }
							TextButton(enabled = !busy, onClick = { run { client.discardPayment(terms.id,auth); review = null; draft = null; attempted = false } }) { Text("Discard unsent review") }
						}
						receipt != null -> {
							Text(receipt.label, style = MaterialTheme.typography.titleLarge)
							Text(if (receipt.state == "submitted") "The transaction was submitted. Confirmation is still pending." else "The payment may have reached the network. Check its status before another action.")
							WalletPrimaryButton(onClick = activity, modifier = Modifier.fillMaxWidth()) { Text("View payment activity") }
						}
						busy && attempted -> {
							Text(if (submitting) "Submitting payment" else if (terms?.coinjoin == true) "Preparing CoinJoin" else "Preparing payment", style = MaterialTheme.typography.titleLarge)
							Text(if (submitting) "Waiting for your Jam node. Keep this screen open; the payment will not be sent again automatically." else if (terms?.coinjoin == true) "Finding participants and checking the exact fees. This can take up to three minutes. Nothing is broadcast until you review and send." else "Checking the recipient, coins and fees before review.")
						}
						attempted -> {
							Text("Check payment activity", style = MaterialTheme.typography.titleLarge)
							Text("A request was started. Its saved state must be checked before creating another payment.")
							WalletPrimaryButton(enabled = !busy, onClick = activity, modifier = Modifier.fillMaxWidth()) { Text("View payment activity") }
						}
						else -> {
							Text(if(withdrawal != null) "Withdraw fidelity bond" else "${if(bond == null) "Send" else "Fund"} from $name", style = MaterialTheme.typography.titleLarge)
							if (bond != null) {
								Text("Unlocks ${bond.second}-01 at 00:00 UTC. Back up your Jam wallet first; these coins will be locked.")
								Text("Select the coins to lock. The bond amount is fixed at their total less the mining fee.")
								LazyColumn(Modifier.fillMaxWidth().heightIn(max = 260.dp)) {
									items(available, key = { it.outpoint }) { coin ->
										val checked = coin.outpoint in selectedPoints
										Row(modifier = Modifier.fillMaxWidth().testTag("bond-coin-${coin.outpoint}").toggleable(
											value = checked, role = Role.Checkbox, enabled = !busy && (checked || selectedPoints.size < 200),
											onValueChange = { selectedPoints = if (it) selectedPoints + coin.outpoint else selectedPoints - coin.outpoint },
										).padding(vertical = 6.dp), verticalAlignment = androidx.compose.ui.Alignment.CenterVertically) {
											Checkbox(checked = checked, onCheckedChange = null)
											Column(Modifier.padding(start = 8.dp)) { Text(sats(coin.value)); Text(coin.outpoint, style = MaterialTheme.typography.bodySmall) }
										}
									}
								}
								ReviewDetailRow("Selected total", sats(selectedCoins.sumOf { it.value }))
								Text(bond.first,style=MaterialTheme.typography.bodySmall)
							} else {
								OutlinedTextField(destination, { destination = it }, label = { Text("XBT address") }, modifier = Modifier.fillMaxWidth(), enabled = !busy)
								TextButton(onClick = { scanningRecipient = true }, enabled = !busy, modifier = Modifier.testTag("jars-scan-recipient")) {
									Text(if (withdrawal == null) "Scan recipient" else "Scan address without amount")
								}
							}
							if (withdrawal != null) {
                                ReviewDetailRow("Bond value", sats(withdrawal.valueSat))
                                ReviewDetailRow("Unlock date", withdrawal.unlockDescription)
                                Text("Withdraws the entire bond, less the mining fee. Your node checks maturity again before sending.",style=MaterialTheme.typography.bodySmall)
                            } else if (bond == null) OutlinedTextField(amount, { amount = it }, label = { Text("Amount (sats)") }, modifier = Modifier.fillMaxWidth(), keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number), enabled = !busy)
							if (bond == null && withdrawal == null) { Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) { Text("CoinJoin"); Switch(coinjoin, { coinjoin = it }, enabled = !busy, modifier = Modifier.testTag("jars-send-coinjoin")) }
							Text(if (coinjoin) "Pay with other participants. Review maker and mining fees before sending. If CoinJoin is unavailable, no direct payment is made." else "Direct payment. This transaction will not use CoinJoin.", style = MaterialTheme.typography.bodySmall) }
							OutlinedTextField(rate, { rate = it }, label = { Text("Mining rate (sat/vB)") }, modifier = Modifier.fillMaxWidth(), keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number), enabled = !busy)
							OutlinedTextField(feeLimit, { feeLimit = it }, label = { Text("Maximum total fees (sats)") }, modifier = Modifier.fillMaxWidth(), keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number), enabled = !busy)
							WalletPrimaryButton(enabled = !busy && (bond == null || selectedCoins.isNotEmpty()), modifier = Modifier.fillMaxWidth(), onClick = { run {
								val feeRate = rate.toLong(); require(feeRate in 1..10000)
								val value = JoinBlaketSendDraft(jar,bond?.first ?: destination.trim(),withdrawal?.valueSat ?: if (bond != null) selectedCoins.sumOf { it.value } else amount.toLong(),feeRate*1000,feeLimit.toLong(), coinjoin = coinjoin, bondLocktime = withdrawal?.locktime ?: bond?.let { JoinBlaketBond.locktime(it.second) }, bondOutpoint = withdrawal?.outpoint, fundingInputs = bond?.let { selectedCoins.map { coin -> coin.outpoint } })
								submitting = false; draft = value; attempted = true; review = client.prepareSend(value,auth)
							} }) { Text("Review payment") }
						}
					}
				}
			}
			if (busy) LinearProgressIndicator(Modifier.fillMaxWidth())
			message?.let { Text(it) }
		}
	}
}
