package xyz.paperclip.wallet

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import java.util.Base64
import kotlinx.coroutines.delay
import org.json.JSONObject

/** Selects a destination only. No payment is prepared by this screen. */
@Composable
internal fun HardwareBoardDestination(s: WalletState, onContinue: (String, String) -> Unit, onAddWallet: () -> Unit) {
	val source = s.profiles.firstOrNull { it.id == s.activeID && it.kind == "hardware" }
	var destinationID by remember(s.activeID) { mutableStateOf("") }
	val destinations = s.profiles.filter { it.kind == "hot" && it.network == source?.network }
	CardBlock("From your QR wallet") {
		Text(source?.name ?: "Choose a QR wallet", style = MaterialTheme.typography.titleMedium)
		Text("Your QR signer approves the funding transaction. After boarding, the receiving mobile wallet controls the Ark funds. Its backup protects their recovery.")
	}
	CardBlock("Receive in Ark") {
		if (destinations.isEmpty()) {
			Text("Add a mobile wallet on this network to receive your Ark funds.")
			OutlinedButton(onClick = onAddWallet, enabled = !s.busy) { Text("Add mobile wallet") }
		} else {
			destinations.forEach { profile ->
				FilterChip(selected = destinationID == profile.id, onClick = { destinationID = profile.id }, label = { Text(profile.name) })
			}
			WalletPrimaryButton(onClick = { source?.let { onContinue(it.id, destinationID) } },
				enabled = !s.busy && source != null && destinations.any { it.id == destinationID }) {
				Text("Continue to boarding")
			}
			Text("Next: enter an amount and review the full cost. Nothing is sent when you continue.", style = MaterialTheme.typography.bodySmall)
		}
	}
}

@Composable
internal fun HardwarePayment(s: WalletState, model: WalletModel, boarding: Boolean = false) {
	val unit = LocalBitcoinUnit.current
	var sourceID by remember(s.activeID) { mutableStateOf(if (boarding) s.hardwareBoardSourceID ?: "" else "") }
	val importOperation = if (boarding) "ark_hardware_import" else "hardware_import"
	var destination by remember(s.activeID) { mutableStateOf("") }
	var amount by remember(s.activeID) { mutableStateOf("") }
	var maximum by remember { mutableStateOf(false) }
	var scanning by remember { mutableStateOf(false) }
	var scanningRecipient by remember(s.activeID) { mutableStateOf(false) }
	var collector by remember(s.activeID) { mutableStateOf(SigningQrCollector()) }
	var prepared by remember(s.activeID) { mutableStateOf<JSONObject?>(null) }
	var verified by remember(s.activeID) { mutableStateOf("") }
	var showQr by remember { mutableStateOf(false) }
	var error by remember { mutableStateOf("") }
	var signed by remember { mutableStateOf("") }
	LaunchedEffect(s.toolsResult) {
		s.toolsResult?.let {
			if (it.has("psbt")) {
				prepared = it
				verified = ""
			} else if (it.optBoolean("verified")) verified = it.getString("txid")
		}
	}
	Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
		Text(
			if (boarding) "Hardware wallet to Ark" else "Hardware payment",
			style = MaterialTheme.typography.titleLarge,
		)
		Text(
			"Review the recipient, amount, fee and change on your hardware wallet. Every signature must use unified SIGHASH_ALL (0x21).",
		)
		if (prepared == null) {
			if (boarding) {
				Text(
					"Ark funds will use this mobile wallet’s keys and recovery backup after boarding. Keep a current encrypted backup and on-chain recovery funds. A deposit needs network confirmations and server registration before it is available. Check Activity if it stays pending; do not create another deposit to retry it.",
				)
				s.profiles
					.filter { it.kind == "hardware" && it.network == s.network }
					.forEach { profile ->
						FilterChip(
							sourceID == profile.id,
							{ sourceID = profile.id },
							label = { Text(profile.name) },
						)
					}
			} else {
				OwnedWalletDestination(s, destination) { destination = it }
				OutlinedTextField(
					destination,
					{ destination = it },
					label = { Text("XBT address") },
					modifier = Modifier.fillMaxWidth(),
				)
				TextButton(onClick = { scanningRecipient = true }, enabled = !s.busy) { Text("Scan recipient") }
				if (scanningRecipient && !s.busy)
					QrScanner(onClose = { scanningRecipient = false }) { frame ->
						val payment = PaymentInput.onchainRecipient(frame)
						destination = payment.destination
						maximum = false
						amount = payment.amount?.let { unit.input(it) }.orEmpty()
						true
					}
			}
			OutlinedTextField(
				amount,
				{ amount = it },
				label = { Text("Amount in ${unit.title}") },
				enabled = !maximum,
				modifier = Modifier.fillMaxWidth(),
			)
			if (!boarding)
				Row {
					Text("Send Max", Modifier.weight(1f))
					Switch(maximum, { maximum = it })
				}
			if (!s.connected) {
				Text(if (boarding) "Connect the receiving wallet before reviewing this deposit." else "Connect your wallet before reviewing this payment.")
				OutlinedButton(onClick = { model.connect(s.connection) }, enabled = !s.busy) { Text("Connect wallet") }
			}
			if (boarding)
				WalletPrimaryButton(
					onClick = { model.prepareHardwareBoard(sourceID, unit.backendAmount(amount)) },
					enabled = s.connected && !s.busy && sourceID.isNotEmpty(),
				) {
					Text("Review boarding")
				}
			else
				WalletPrimaryButton(
					onClick = {
						val f =
							JSONObject()
								.put("destination", destination.trim())
								.put("send_max", maximum)
						if (!maximum) unit.parse(amount)?.let { f.put("amount_sat", it) }
						model.tool("hardware_prepare", f)
					},
					enabled = s.connected && !s.busy,
				) {
					Text("Review payment")
				}
		} else {
			val p = prepared!!
			ReviewAmountHero(unit.display(p.getLong("amount_sat")),
				if (boarding) s.profiles.firstOrNull { it.id == sourceID }?.name ?: "QR wallet" else s.profiles.firstOrNull { it.id == s.activeID }?.name ?: "QR wallet")
			CardBlock(if (boarding) "Transfer details" else "Payment details") {
				Text("Recipient", style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
				SelectionContainer { Text(if (boarding) p.getString("address") else destination) }
				HorizontalDivider()
				ReviewDetailRow("Network fee", unit.display(p.getLong(if (boarding) "network_fee_sat" else "fee_sat")))
				ReviewDetailRow("Total debit", unit.display(p.getLong("total_sat")), emphasized = true)
				if (boarding) {
					HorizontalDivider()
					ReviewDetailRow("Recovery funding deducted", unit.display(p.getLong("reserve_sat")))
					ReviewDetailRow("Spendable in Ark", unit.display(p.getLong("net_sat")), emphasized = true)
				}
			}

			if (verified.isEmpty()) {
				Text(
					"On XBT Krux, choose Sign PSBT. On XBT SeedSigner, choose Scan. Compare the recipient, amount, fee, and change on your signer before approving.",
					style = MaterialTheme.typography.bodySmall,
				)
				WalletPrimaryButton(onClick = { showQr = !showQr }) {
					Text(if (showQr) "Hide signing QR" else "Show signing QR")
				}
				if (showQr) {
					val frames =
						remember(p) {
							SigningQr.frames(Base64.getDecoder().decode(p.getString("psbt")))
						}
					var index by remember(frames) { mutableStateOf(0) }
					LaunchedEffect(frames) {
						while (true) {
							delay(250)
							index = (index + 1) % frames.size
						}
					}
					NodeReceiveCode(frames[index])
					Text("Frame ${index+1} of ${frames.size}")
				}
				WalletPrimaryButton(
					onClick = {
						collector = SigningQrCollector()
						scanning = true
					},
					enabled = !s.busy,
				) {
					Text("Scan signed QR")
				}
				OutlinedTextField(
					signed,
					{ signed = it },
					label = { Text("Or paste signed PSBT/transaction") },
					modifier = Modifier.fillMaxWidth(),
				)
				TextButton(
					onClick = {
						runCatching { SigningQr.binary(signed) }
							.fold(
								onSuccess = { bytes ->
									model.tool(
										importOperation,
										JSONObject()
											.put(
												"signed",
												Base64.getEncoder().encodeToString(bytes),
											),
									)
								},
								onFailure = { error = "Invalid signed PSBT or transaction" },
							)
					},
					enabled = !s.busy && signed.isNotBlank(),
				) {
					Text("Verify pasted signature")
				}
			} else {
				Text("Signatures verified. Transaction matches the reviewed request.")
				SelectionContainer { Text(verified) }
				WalletPrimaryButton(
					onClick = {
						model.tool(
							if (boarding) "ark_hardware_commit" else "hardware_broadcast",
							JSONObject().put("txid", verified),
						)
						prepared = null
						verified = ""
						signed = ""
					},
					enabled = !s.busy,
				) {
					Text(if (boarding) "Confirm and board" else "Confirm and broadcast")
				}
			}
			TextButton(
				onClick = {
					model.tool(
						if (boarding) "ark_hardware_cancel" else "hardware_cancel",
						JSONObject().put("request_id", p.optString("request_id")),
					)
					prepared = null
					verified = ""
					signed = ""
					showQr = false
				},
				enabled = !s.busy,
			) {
				Text("Start over")
			}
		}
		if (error.isNotEmpty()) Text(error, color = MaterialTheme.colorScheme.error)
		s.result?.let { Text(PaymentStatus.from(it.optString("state")).title) }
	}
	if (scanning)
		QrScanner(onClose = { scanning = false }) { frame ->
			val data = collector.accept(frame)
			if (data == null) false
			else {
				model.tool(
					importOperation,
					JSONObject().put("signed", Base64.getEncoder().encodeToString(data)),
				)
				true
			}
		}
}
