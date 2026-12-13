package xyz.paperclip.wallet

import android.content.Context
import java.io.File
import java.util.Base64
import java.util.UUID
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject

internal object NativeBridge {
	init {
		System.loadLibrary("paperclip_android")
	}

	external fun cancelSync(id: Long)

	external fun call(request: ByteArray, seed: ByteArray): ByteArray
}

/** UI state prepared before a wallet selection commits. Never includes wallet keys. */
class WalletSelection internal constructor(
	val balance: Long,
	val confirmed: Long,
	val immature: Long,
	val network: String,
	val connection: Connection,
	val pending: JSONObject?,
)

class WalletEngine private constructor(context: Context) {
	private val appContext = context.applicationContext

	companion object {
		@Volatile private var instance: WalletEngine? = null

		fun shared(context: Context): WalletEngine =
			instance
				?: synchronized(this) {
					instance ?: WalletEngine(context.applicationContext).also { instance = it }
				}
	}

	private val vault = SecureStore(context)
	private val root = File(context.noBackupFilesDir, "wallets").apply { mkdirs() }
	private val mutex = Mutex()
	private var record: JSONObject? = null
	private var opened = false
	private var connected = false
	@Volatile private var activeSync = 0L
	private val syncSequence = java.util.concurrent.atomic.AtomicLong(0)

	fun cancelSync() {
		activeSync.takeIf { it > 0 }?.let(NativeBridge::cancelSync)
	}

	private fun invoke(
		op: String,
		fields: JSONObject = JSONObject(),
		seed: ByteArray? = null,
	): JSONObject {
		val key =
			seed
				?: record
					?.optString("seed")
					?.takeIf { it.isNotEmpty() }
					?.let { Base64.getDecoder().decode(it) }
				?: ByteArray(64)
		try {
			val response =
				NativeBridge.call(fields.put("op", op).toString().toByteArray(Charsets.UTF_8), key)
			val result =
				try {
					JSONObject(String(response, Charsets.UTF_8))
				} finally {
					response.fill(0)
				}
			if (result.has("error")) error(result.getString("error"))
			return result.getJSONObject("ok")
		} finally {
			key.fill(0)
		}
	}

	private suspend fun <T> serial(work: () -> T): T =
		withContext(Dispatchers.IO) { mutex.withLock { work() } }

	internal suspend fun joinBlaketJars(response: JSONObject): JSONObject = serial {
		invoke("joinblaket_jars", JSONObject().put("utxos", response.getJSONArray("utxos")), ByteArray(64))
	}

	private fun readJSON(name: String): JSONObject? =
		vault.read(name)?.let { bytes ->
			try {
				JSONObject(String(bytes, Charsets.UTF_8))
			} finally {
				bytes.fill(0)
			}
		}

	private fun registry(): WalletRegistry {
		val index =
			readJSON("wallet-registry")?.let(::WalletRegistry)
				?: WalletRegistry.migrate(readJSON("wallet")).also { saveRegistry(it) }
		readJSON("wallet-removal")?.let { finishRemoval(index, it.getString("id")) }
		return index
	}

	private fun finishRemoval(index: WalletRegistry, id: String) {
		require(UUID.fromString(id).toString() == id)
		val directory = File(root, id)
		require(directory.canonicalFile.parentFile == root.canonicalFile)
		check(!directory.exists() || directory.deleteRecursively()) {
			"Could not finish removing local wallet data"
		}
		val pending = pendingRecords()
		pending.remove(id)
		vault.write("wallet-pending", pending.toString().toByteArray())
		if (readJSON("wallet")?.optString("id") == id) {
			vault.delete("wallet")
			vault.delete("pending")
		}
		if (index.entries().any { it.getString("id") == id }) index.remove(id)
		saveRegistry(index)
		ExpiryReminders.forget(appContext, id)
		PaymentAlerts(appContext).forget(id)
		vault.delete("wallet-removal")
	}

	suspend fun removeWallet(
		id: String,
		expectedName: String,
		confirmation: String,
		backupAcknowledged: Boolean,
	) = serial {
		val index = registry()
		val selected =
			index.entries().firstOrNull { it.getString("id") == id }
				?: error("Wallet no longer exists")
		require(
			selected.optString("name", "Wallet") == expectedName &&
				backupAcknowledged &&
				confirmation == "REMOVE $expectedName",
		) {
			"Verify your backup and type the exact removal confirmation"
		}
		if (opened) invoke("close")
		opened = false
		connected = false
		record = null
		vault.write("wallet-removal", JSONObject().put("id", id).toString().toByteArray())
		finishRemoval(index, id)
	}

	private fun saveRegistry(r: WalletRegistry) {
		val bytes = r.json().toString().toByteArray()
		try {
			vault.write("wallet-registry", bytes)
		} finally {
			bytes.fill(0)
		}
	}

	private fun saveRecord(r: JSONObject) {
		val index = registry()
		index.put(r)
		saveRegistry(index)
	}

	suspend fun profiles() = serial {
		registry().entries().map {
			WalletProfile(
				it.getString("id"),
				it.optString("name", "Wallet"),
				it.optString("kind", "hot"),
				it.getString("network"),
			)
		}
	}

	suspend fun activeID() = serial { registry().selected()?.getString("id") }

	suspend fun select(id: String) = serial {
		val index = registry()
		val previous = index.selected()
		index.select(id)
		val target = checkNotNull(index.selected())
		// Read all wallet-bound UI metadata before changing the native session or
		// persistent selection. A later read failure must not leave the old UI
		// controlling a newly selected wallet.
		val pending = pendingFor(id)
		val settings = connectionFor(target)
		val network = target.getString("network")
		fun snapshot(overview: JSONObject) = WalletSelection(overview.getLong("total_sat"), overview.optLong("confirmed_sat"), overview.optLong("immature_sat"), network, settings, recoveredPending(pending))
		if (previous?.getString("id") == id && opened) return@serial snapshot(invoke("overview_onchain"))
		val reopenPrevious = opened
		if (opened) invoke("close")
		opened = false
		connected = false
		try {
			record = target
			// Do not persist an unusable selection. Keep legacy provisioning
			// completion in the same registry write as the successful switch.
			openStored(persistProvisioning = false)
			val selection = snapshot(invoke("overview_onchain"))
			saveRegistry(index)
			selection
		} catch (failure: Exception) {
			val closed = runCatching { invoke("close") }.isSuccess
			opened = false
			connected = false
			record = null
			val selectionPreserved = runCatching {
				registry().selected()?.getString("id") == previous?.getString("id")
			}.getOrDefault(false)
			if (!closed || !selectionPreserved) {
				throw IllegalStateException("Wallet switch could not finish. Saved data was preserved; restart Paperclip before retrying.", failure)
			}
			record = previous
			if (reopenPrevious && previous != null) {
				try { openStored() } catch (reopenFailure: Exception) {
					failure.addSuppressed(reopenFailure)
					throw IllegalStateException("The previous wallet could not reopen. Its saved data was preserved; restart Paperclip.", failure)
				}
			}
			throw failure
		}
	}

	suspend fun rename(id: String, name: String) = serial {
		val index = registry()
		index.rename(id, name)
		saveRegistry(index)
	}

	suspend fun hasWallet() = serial { registry().selected() != null }

	suspend fun phrase() = serial { invoke("seed_generate").getString("phrase") }

	suspend fun phraseFromEntropy(entropy: ByteArray) = serial {
		try {
			invoke(
					"seed_from_entropy",
					JSONObject().put("entropy", Base64.getEncoder().encodeToString(entropy)),
				)
				.getString("phrase")
		} finally {
			entropy.fill(0)
		}
	}

	suspend fun network(): String? = serial { registry().selected()?.getString("network") }

	suspend fun create(phrase: String, network: String = "xbt-regtest", name: String = "Wallet") =
		serial {
			require(network in listOf("xbt-mainnet", "xbt-regtest")) { "Unsupported network" }
			require(name.isNotBlank() && name.length <= 80)
			val derived = invoke("seed_derive", JSONObject().put("phrase", phrase))
			val index = registry()
			check(
				index.entries().none {
					it.optString("seed") == derived.getString("seed") &&
						it.getString("network") == network
				},
			) {
				"This wallet is already imported"
			}
			val id = UUID.randomUUID().toString()
			val next =
				JSONObject()
					.put("seed", derived.getString("seed"))
					.put("phrase", phrase)
					.put("network", network)
					.put("id", id)
					.put("name", name)
					.put("kind", "hot")
					.put("provisioning", true)
			installProfile(next)
		}

	suspend fun importPublic(
		key: String,
		origin: String,
		script: String,
		hardware: Boolean,
		network: String,
		name: String,
	) = serial {
		require(name.isNotBlank() && name.length <= 80)
		val descriptor =
			invoke(
				"validate_public_wallet",
				JSONObject()
					.put("public_key", key)
					.put("origin", origin)
					.put("script", script)
					.put("hardware", hardware)
					.put("network", network),
			)
		val receive = descriptor.getString("receive")
		check(
			registry().entries().none {
				it.optString("descriptor") == receive && it.getString("network") == network
			},
		) {
			"This public wallet is already imported"
		}
		val next =
			JSONObject()
				.put("id", UUID.randomUUID().toString())
				.put("network", network)
				.put("kind", if (hardware) "hardware" else "watch")
				.put("descriptor", receive)
				.put("name", name)
				.put("provisioning", true)
		installProfile(next)
	}

	suspend fun previewPublic(
		key: String,
		origin: String,
		script: String,
		hardware: Boolean,
		network: String,
	) = serial {
		invoke(
			"validate_public_wallet",
			JSONObject()
				.put("public_key", key)
				.put("origin", origin)
				.put("script", script)
				.put("hardware", hardware)
				.put("network", network),
		)
	}

	suspend fun exportPublic(id: String) = serial {
		val profile = registry().entries().first { it.getString("id") == id }
		require(profile.optString("kind") in listOf("hardware", "watch"))
		JSONObject()
			.put("name", profile.optString("name"))
			.put("network", profile.getString("network"))
			.put("kind", profile.getString("kind"))
			.put("descriptor", profile.getString("descriptor"))
	}

	private fun installProfile(next: JSONObject) {
		val previous = registry().selected()
		// Match iOS: copy the selected profile's settings before switching.
		// The legacy fallback may belong to a different, previously used wallet.
		val settings = connectionFor(previous).also { it.validate() }
		next.put("connection", settings.json())
		val reopenPrevious = opened
		val id = UUID.fromString(next.getString("id")).toString()
		check(registry().entries().none { it.getString("id") == id }) { "Wallet is already registered" }
		val destination = File(root, id)
		check(!destination.exists()) { "Wallet data already exists; preserve it before retrying" }
		if (opened) invoke("close")
		opened = false
		connected = false
		try {
			record = next
			// Match iOS: finish native creation before committing keys/selection.
			openStored(persistProvisioning = false)
			saveRecord(next)
		} catch (failure: Exception) {
			val closed = runCatching { invoke("close") }.isSuccess
			opened = false
			connected = false
			record = null
			val unregistered = runCatching { registry().entries().none { it.getString("id") == id } }.getOrDefault(false)
			if (!closed || !unregistered) {
				throw IllegalStateException("Wallet setup could not finish. Data was preserved; restart Paperclip before retrying.", failure)
			}
			if (destination.exists() && !destination.deleteRecursively()) {
				failure.addSuppressed(IllegalStateException("Unregistered wallet data could not be removed"))
			}
			record = previous
			if (reopenPrevious && previous != null) {
				try { openStored() } catch (reopenFailure: Exception) {
					failure.addSuppressed(reopenFailure)
					throw IllegalStateException("Setup failed and the previous wallet could not reopen. Its saved data was preserved.", failure)
				}
			}
			throw failure
		}
	}

	private fun openStored(persistProvisioning: Boolean = true) {
		if (opened) return
		if (record == null) {
			record = registry().selected() ?: error("Create or restore a wallet first")
		}
		val r = record!!
		check(r.getString("network") in listOf("xbt-mainnet", "xbt-regtest")) {
			"Unsupported wallet network"
		}
		val id = UUID.fromString(r.getString("id")).toString()
		val directory = File(root, id)
		val exists = File(directory, "db.sqlite").exists()
		check(exists || r.optBoolean("provisioning")) {
			"Wallet database is missing. Restore a full backup; do not create a replacement."
		}
		invoke(
			if (exists) "open" else "create",
			JSONObject()
				.put("directory", directory.absolutePath)
				.put("network", r.getString("network"))
				.put("kind", r.optString("kind", "hot"))
				.put("descriptor", r.optString("descriptor")),
		)
		if (r.optBoolean("provisioning")) {
			r.put("provisioning", false)
			if (persistProvisioning) saveRecord(r)
		}
		opened = true
	}

	suspend fun open() = serial {
		openStored()
		invoke("overview_onchain")
	}

	suspend fun connection(): Connection = serial { connectionFor(registry().selected()) }

	private fun connectionFor(profile: JSONObject?): Connection {
		if (profile?.has("connection") == true) {
			val saved = profile.get("connection")
			check(saved is JSONObject) { "Saved wallet connection could not be read. Existing settings were preserved." }
			return Connection.from(saved)
		}
		return vault.read("connection")?.let { bytes ->
			try {
				Connection.from(JSONObject(String(bytes, Charsets.UTF_8)))
			} finally {
				bytes.fill(0)
			}
		} ?: Connection()
	}

	suspend fun connect(settings: Connection) {
		settings.validate()
		serial { connected = false }
		val route =
			if (settings.proxy == "builtin") EmbeddedTor.proxy(appContext) else settings.proxy
		val arkRoute =
			settings.arkRpc?.let {
				if (it.proxy == "builtin") EmbeddedTor.proxy(appContext) else it.proxy
			}
		serial {
			settings.validate()
			openStored()
			connected = false
			val config =
				invoke("config_template")
					.put("server_address", settings.server)
					.put(
						"electrum_address",
						if (settings.backend == "electrum") settings.endpoint else JSONObject.NULL,
					)
					.put(
						"esplora_address",
						if (settings.backend == "esplora") settings.endpoint else JSONObject.NULL,
					)
					.put(
						"bitcoind_address",
						if (settings.backend == "rpc") settings.endpoint else JSONObject.NULL,
					)
					.put("bitcoind_user", settings.username)
					.put("bitcoind_pass", settings.password)
					.put(
						"electrum_certificate_sha256",
						settings.certificatePin.ifEmpty { null } ?: JSONObject.NULL,
					)
					.put("socks5_proxy", route.ifEmpty { null } ?: JSONObject.NULL)
					.put("user_agent", "paperclip-android/${BuildConfig.VERSION_NAME}")
			val request = JSONObject().put("config", config)
			settings.arkRpc
				?.takeIf { record!!.optString("kind", "hot") == "hot" }
				?.let { rpc ->
					val arkConfig =
						JSONObject(config.toString())
							.put("electrum_address", JSONObject.NULL)
							.put("esplora_address", JSONObject.NULL)
							.put("bitcoind_address", rpc.endpoint)
							.put("bitcoind_user", rpc.username)
							.put("bitcoind_pass", rpc.password)
							.put("electrum_certificate_sha256", JSONObject.NULL)
							.put(
								"socks5_proxy",
								arkRoute?.takeIf { it.isNotEmpty() } ?: JSONObject.NULL,
							)
					request.put("ark_config", arkConfig)
				}
			invoke("connect", request)
			invoke("chain_health") // Never equate a constructed client with a healthy backend.
			vault.write("connection", settings.json().toString().toByteArray())
			record?.let {
				it.put("connection", settings.json())
				saveRecord(it)
			}
			connected = true
			if (WalletMaintenance.foreground && record!!.optString("kind", "hot") == "hot")
				invoke("receive_listen", JSONObject().put("enabled", true))
		}
	}

	suspend fun walletDestinationAddress(id: String): String = serial {
		openStored()
		val index = registry()
		val source = index.selected() ?: error("Open the source wallet first")
		val target = index.entries().firstOrNull { it.getString("id") == id } ?: error("Destination wallet is unavailable")
		require(id != source.getString("id") && target.getString("network") == source.getString("network")) { "Choose another wallet on the same network" }
		val fields = JSONObject().put("directory", File(root, UUID.fromString(id).toString()).absolutePath)
			.put("network", target.getString("network")).put("kind", target.optString("kind", "hot"))
		if (target.has("descriptor")) fields.put("descriptor", target.getString("descriptor"))
		val key = target.optString("seed").takeIf { it.isNotEmpty() }?.let { Base64.getDecoder().decode(it) } ?: ByteArray(64)
		invoke("wallet_destination_address", fields, key).getString("address")
	}

	suspend fun prepareHardwareBoard(sourceID: String, amount: Long): JSONObject {
		val source = serial {
			openStored()
			check(connected && record!!.optString("kind", "hot") == "hot")
			val r = registry().entries().first { it.getString("id") == sourceID }
			require(
				r.getString("kind") == "hardware" &&
					r.getString("network") == record!!.getString("network"),
			)
			JSONObject(r.toString()).put("target_id", record!!.getString("id"))
		}
		val settings = source.optJSONObject("connection")?.let(Connection::from) ?: Connection()
		settings.validate()
		val route =
			if (settings.proxy == "builtin") EmbeddedTor.proxy(appContext) else settings.proxy
		return serial {
			openStored()
			check(connected && record!!.getString("id") == source.getString("target_id"))
			val current = registry().entries().first { it.getString("id") == sourceID }
			require(current.getString("descriptor") == source.getString("descriptor"))
			val config =
				invoke("config_template")
					.put("server_address", settings.server)
					.put(
						"electrum_address",
						if (settings.backend == "electrum") settings.endpoint else JSONObject.NULL,
					)
					.put(
						"esplora_address",
						if (settings.backend == "esplora") settings.endpoint else JSONObject.NULL,
					)
					.put(
						"bitcoind_address",
						if (settings.backend == "rpc") settings.endpoint else JSONObject.NULL,
					)
					.put("bitcoind_user", settings.username)
					.put("bitcoind_pass", settings.password)
					.put(
						"electrum_certificate_sha256",
						settings.certificatePin.ifEmpty { null } ?: JSONObject.NULL,
					)
					.put("socks5_proxy", route.ifEmpty { null } ?: JSONObject.NULL)
			val funding =
				JSONObject()
					.put("directory", File(root, UUID.fromString(sourceID).toString()).absolutePath)
					.put("descriptor", source.getString("descriptor"))
					.put("identity", Base64.getEncoder().encodeToString(ByteArray(64)))
					.put("config", config)
			invoke(
				"ark_hardware_prepare",
				JSONObject().put("amount_sat", amount).put("source", funding),
			)
		}
	}

	suspend fun call(op: String, fields: JSONObject = JSONObject()): JSONObject = serial {
		openStored()
		if (op in setOf("quote", "quote_onchain", "send", "send_onchain")) {
			val destination = PaymentInput.normalize(fields.optString("destination"))
			val lightning = op in setOf("quote", "send") && PortablePaymentRecovery.mayUseLightning(destination)
			val hash = if (lightning) runCatching { BridgeInvoice(destination).hash }.getOrNull() else null
			check(!PortablePaymentRecovery.blocksWalletPayment(restored(record), lightning, hash)) {
				"Check the restored payment in Settings → Backup & recovery before sending again"
			}
		}
		if (
			op !in
				listOf(
					"overview_onchain",
					"address_onchain",
					"addresses_onchain",
					"exit_status",
					"sign_message_onchain",
					"select_onchain_account",
				)
		)
			check(connected) { "Connect your chain backend in Settings first" }
		if (op == "sync_onchain") {
			val id = syncSequence.incrementAndGet()
			activeSync = id
			try {
				invoke(op, fields.put("sync_id", id))
			} finally {
				activeSync = 0
			}
		} else if (op in listOf("send", "send_onchain")) {
			val before = invoke("outgoing_payment").optJSONObject("attempt")?.optString("attempt_id")
			try { invoke(op, fields) } catch (failure: Exception) {
				// Bind this call's newly created native attempt even if its reply was
				// lost. Never adopt an older receipt solely by destination/amount.
				val attempt = invoke("outgoing_payment").optJSONObject("attempt")
				if (attempt != null && attempt.getString("attempt_id") != before) {
					val id = record!!.getString("id")
					val all = pendingRecords().put(id, attempt)
					vault.write("wallet-pending", all.toString().toByteArray())
				}
				throw failure
			}
		} else invoke(op, fields)
	}

	suspend fun callForWallet(
		id: String,
		op: String,
		fields: JSONObject = JSONObject(),
	): JSONObject = serial {
		openStored()
		check(record!!.getString("id") == id) {
			"Active wallet changed. Reopen this workflow in the original wallet."
		}
		require(op.startsWith("coinjoin_"))
		if (op !in setOf("coinjoin_status", "coinjoin_address"))
			check(connected) { "Connect the chain backend first" }
		invoke(op, fields)
	}

	suspend fun backup(key: String): ByteArray = serial {
		openStored()
		val snapshot = invoke("backup")
		check(snapshot.optInt("recovery_version") == 2) { "Update the wallet engine before exporting a backup" }
		val r = record!!
		val bridgeRecords = attributedBridgeRecords()
		val nativeAttempt = invoke("outgoing_payment").optJSONObject("attempt")?.opt("attempt_id")
		val legacy = pendingRecords().optJSONObject(r.getString("id"))?.takeUnless {
			nativeAttempt is String && nativeAttempt == it.opt("attempt_id")
		}
		val recovery = PortablePaymentRecovery.export(snapshot.getString("app_recovery_owner"), r.getString("id"),
			r.optJSONArray("appRecoveryRecords"), legacy, readJSON("lightning-pending"), bridgeRecords)
		val archive =
			JSONObject()
				.put("version", 3)
				.put("appRecovery", recovery)
				.put("network", r.getString("network"))
				.put("walletID", r.getString("id"))
				.put("createdAt", System.currentTimeMillis() / 1000.0 - 978307200)
				.put("seed", r.getString("seed"))
				.put("seedPhrase", r.optString("phrase").ifEmpty { null } ?: JSONObject.NULL)
				.put("recoveryState", snapshot.getString("database"))
		BackupArchive.validate(archive)
		val plain = archive.toString().toByteArray()
		try {
			BackupCodec.seal(plain, key)
		} finally {
			plain.fill(0)
		}
	}

	suspend fun checkBackup(bytes: ByteArray, key: String): Boolean = serial {
		val plain = BackupCodec.open(bytes, key)
		val archive = try { BackupArchive.decode(plain) } finally { plain.fill(0) }
		requireRecoverySupport(archive)
		openStored()
		val phrase = if(archive.isNull("seedPhrase")) "" else archive.optString("seedPhrase")
		if(phrase.isNotEmpty()) require(invoke("seed_derive", JSONObject().put("phrase", phrase)).getString("seed") == archive.getString("seed")) { "Backup words do not match its seed" }
		val seed = Base64.getDecoder().decode(archive.getString("seed"))
		require(seed.size == 64) { "Invalid recovery seed" }
		val result = verifyArchive(archive, seed)
		check(result.getBoolean("verified")) { "Restore check did not complete" }
		result.getBoolean("matches_current")
	}

	suspend fun restore(bytes: ByteArray, key: String, testOnly: Boolean = false) = serial {
		val plain = BackupCodec.open(bytes, key)
		val archive =
			try {
				BackupArchive.decode(plain)
			} finally {
				plain.fill(0)
			}
		requireRecoverySupport(archive)
		val network = archive.getString("network")
		check(
			registry().entries().none {
				it.optString("seed") == archive.getString("seed") &&
					it.getString("network") == network
			},
		) {
			"This wallet is already present. Existing wallets are never overwritten by restore."
		}
		require(!testOnly || network == "xbt-regtest") {
			"Screenshot mode cannot import a mainnet wallet"
		}
		val previous = registry().selected()
		val settings = connectionFor(previous).also { it.validate() }
		val seed = Base64.getDecoder().decode(archive.getString("seed"))
		require(seed.size == 64) { "Invalid recovery seed" }
		val phrase = if (archive.isNull("seedPhrase")) "" else archive.optString("seedPhrase")
		if (phrase.isNotEmpty()) {
			val derived = invoke("seed_derive", JSONObject().put("phrase", phrase))
			require(derived.getString("seed") == archive.getString("seed")) {
				"Backup words do not match its seed"
			}
		}
		// Validate the database before closing the current wallet. A rejected
		// archive must not discard its active session or connection state.
		verifyArchive(archive, seed.copyOf())
		val reopenPrevious = opened
		val id = UUID.randomUUID().toString()
		val destination = File(root, id)
		check(!destination.exists()) { "Restore destination already exists; existing data was preserved" }
		if (opened) invoke("close")
		opened = false
		connected = false
		record = null
		try {
			invoke(
				"restore",
				JSONObject()
					.put("network", network)
					.put("directory", destination.absolutePath)
					.put("database", archive.getString("recoveryState"))
					.put("app_recovery", archive.optJSONObject("appRecovery")),
				seed,
			)
			val next = JSONObject().put("network", network).put("id", id)
				.put("seed", archive.getString("seed")).put("phrase", phrase)
				.put("connection", settings.json())
				.put("appRecoveryRecords", archive.optJSONObject("appRecovery")?.getJSONArray("records"))
			// Match iOS: open the restored database before committing its profile.
			// A failed open must never replace the persisted wallet selection.
			record = next
			openStored()
			saveRecord(next)
		} catch (failure: Exception) {
			val closed = runCatching { invoke("close") }.isSuccess
			opened = false
			connected = false
			record = null
			// Confirm registration did not commit before removing only this attempt's
			// new directory. Unreadable storage or an uncertain close preserves it.
			val unregistered = runCatching { registry().entries().none { it.getString("id") == id } }.getOrDefault(false)
			if (!closed || !unregistered) {
				throw IllegalStateException("Restore could not finish. Wallet data was preserved; restart Paperclip before trying again.", failure)
			}
			if (destination.exists() && !destination.deleteRecursively()) {
				failure.addSuppressed(IllegalStateException("Unregistered restore data could not be removed"))
			}
			record = previous
			if (reopenPrevious && previous != null) {
				try { openStored() } catch (reopenFailure: Exception) {
					failure.addSuppressed(reopenFailure)
					throw IllegalStateException("Restore failed and the previous wallet could not reopen. Its saved data was preserved.", failure)
				}
			}
			throw failure
		} finally { seed.fill(0) }
	}

	private fun verifyArchive(archive: JSONObject, seed: ByteArray): JSONObject {
		val recovery = archive.optJSONObject("appRecovery")
		val fields = JSONObject().put("network", archive.getString("network")).put("directory", root.absolutePath)
			.put("database", archive.getString("recoveryState")).put("app_recovery", recovery)
		val result = invoke("verify_backup", fields, seed)
		check(result.getBoolean("verified") && (recovery == null || recovery.getString("owner") == result.getString("app_recovery_owner"))) {
			"Backup recovery records do not belong to this wallet"
		}
		return result
	}

	private fun restored(profile: JSONObject?) = PortablePaymentRecovery.records(profile?.optJSONArray("appRecoveryRecords"))

	private fun localRouteKey(r: JSONObject) = r.getString("kind") + "-" + r.getString("paymentHash")

	private fun noticeFor(profile: JSONObject, r: JSONObject): RecoveryNotice {
		val portable = RecoveryNotice.from(profile.getString("id"), r)
		if (portable.endpoint.isNotEmpty() || !r.has("paymentHash")) return portable
		val route = profile.optJSONObject("recoveryNodeRoutes")?.optJSONObject(localRouteKey(r)) ?: return portable
		return portable.copy(endpoint = route.getString("origin"))
	}

	private fun currentReference(notice: RecoveryNotice): Pair<JSONObject, JSONObject> {
		val profile = checkNotNull(registry().selected())
		check(profile.getString("id") == notice.wallet) { "Wallet selection changed" }
		val r = restored(profile).firstOrNull { noticeFor(profile, it) == notice } ?: error("This payment record changed. Reopen Backup & recovery.")
		return profile to r
	}

	private fun configuredNode() = readJSON("lightning-connection")?.let(NodeConnection::from)
		?: error("Connect your original node in Lightning first")

	internal suspend fun reviewOriginalNode(notice: RecoveryNotice): RecoveryNodeReview = serial {
		currentReference(notice)
		check(notice.kind in setOf("node_payment", "bridge_receive", "bridge_send") && notice.endpoint.isEmpty())
		RecoveryNodeReview.from(notice, configuredNode())
	}

	internal suspend fun bindOriginalNode(review: RecoveryNodeReview) = serial {
		val (profile, r) = currentReference(review.notice)
		val c = configuredNode()
		check(!r.has("nodeEndpoint") && review.notice.endpoint.isEmpty() && review == RecoveryNodeReview.from(review.notice, c)) {
			"The record or node changed. Review the original connection again."
		}
		check(review.notice.kind in setOf("node_payment", "bridge_send", "bridge_receive"))
		if (PortablePaymentRecovery.safeOrigin(c.endpoint)) {
			r.put("nodeEndpoint", c.endpoint).put("nodeImplementation", c.implementation)
		} else {
			val routes = profile.optJSONObject("recoveryNodeRoutes") ?: JSONObject()
			routes.put(localRouteKey(r), JSONObject().put("digest", review.endpointDigest)
				.put("origin", review.origin).put("implementation", c.implementation))
			profile.put("recoveryNodeRoutes", routes)
		}
		saveRecord(profile)
		if (record?.opt("id") == review.notice.wallet) record = profile
	}

	internal suspend fun verifyRecipientProof(notice: RecoveryNotice, preimage: String) = serial {
		val (profile, r) = currentReference(notice)
		check(r.opt("kind") == "bridge_send" && BridgeSettlement.proof(preimage.trim(), r.getString("paymentHash"))) {
			"The recipient proof does not match this payment hash. The warning remains saved."
		}
		removeBackupReference(profile, r)
	}

	internal suspend fun requireClearRecovery(kinds: Set<String>, paymentHash: String? = null, outgoing: Boolean = true) = serial {
		val profile = registry().selected()
		val blocked = restored(profile).any { r ->
			val previousHash = r.opt("paymentHash") as? String
			r.opt("kind") in kinds || paymentHash != null && previousHash == paymentHash ||
				outgoing && r.opt("kind") == "wallet_warning" && (previousHash == null || paymentHash == null)
		}
		check(!blocked) {
			"Check the restored payment in Settings → Backup & recovery before sending again"
		}
	}

	private fun bridgeOwnerKey(b: JSONObject) =
		(if (b.optBoolean("receive")) "receive-" else "send-") + b.getString("hash")

	private fun attributedBridgeRecords(): JSONArray? {
		val bytes = vault.read("bridge-records") ?: return null
		val bridges = try { JSONArray(String(bytes, Charsets.UTF_8)) } finally { bytes.fill(0) }
		val owners = readJSON("bridge-recovery-owners")
		for (b in PortablePaymentRecovery.records(bridges)) {
			if (b.isNull("wallet")) b.put("wallet", owners?.opt(bridgeOwnerKey(b)))
		}
		return bridges
	}

	private fun unassignedBridgeNotice(id: String, b: JSONObject) = RecoveryNotice(id,
		if (b.optBoolean("receive")) "unassigned_bridge_receive" else "unassigned_bridge_send",
		b.getString("hash"), b.optString("node_endpoint").takeIf(PortablePaymentRecovery::safeOrigin).orEmpty())

	internal suspend fun backupNotices(id: String): List<RecoveryNotice> = serial {
		val profile = registry().selected()
		check(profile?.opt("id") == id) { "Wallet selection changed" }
		buildList {
			for (r in restored(profile)) add(noticeFor(profile!!, r))
			for (b in PortablePaymentRecovery.records(attributedBridgeRecords())) {
				if (b.isNull("wallet") && PortablePaymentRecovery.unsettledBridge(b)) add(unassignedBridgeNotice(id, b))
			}
			val local = readJSON("lightning-pending")
			if (local != null && local.isNull("wallet") && local.optString("state") !in setOf("succeeded", "failed"))
				add(RecoveryNotice(id, "unassigned_node", local.getString("hash"), local.optString("endpoint").takeIf(PortablePaymentRecovery::safeOrigin).orEmpty()))
		}
	}

	internal suspend fun assignBackupOwner(notice: RecoveryNotice) = serial {
		check(registry().selected()?.opt("id") == notice.wallet)
		if (notice.kind in setOf("unassigned_bridge_send", "unassigned_bridge_receive")) {
			val b = PortablePaymentRecovery.records(attributedBridgeRecords()).singleOrNull {
				it.isNull("wallet") && PortablePaymentRecovery.unsettledBridge(it) && unassignedBridgeNotice(notice.wallet, it) == notice
			} ?: error("The saved Bridge payment changed. Review it again.")
			val owners = readJSON("bridge-recovery-owners") ?: JSONObject()
			val bytes = owners.put(bridgeOwnerKey(b), notice.wallet).toString().toByteArray()
			try { vault.write("bridge-recovery-owners", bytes) } finally { bytes.fill(0) }
			return@serial
		}
		check(notice.kind == "unassigned_node")
		val current = checkNotNull(readJSON("lightning-pending"))
		check(current.isNull("wallet") && current.opt("hash") == notice.reference && current.optString("endpoint").takeIf(PortablePaymentRecovery::safeOrigin).orEmpty() == notice.endpoint &&
			current.optString("state") !in setOf("succeeded", "failed")) { "The saved payment changed. Review it again." }
		val bytes = current.put("wallet", notice.wallet).toString().toByteArray()
		try { vault.write("lightning-pending", bytes) } finally { bytes.fill(0) }
	}

	internal suspend fun acknowledgeUnidentifiedWarning(notice: RecoveryNotice) {
		check(notice.kind == "wallet_warning" && notice.reference.isEmpty())
		serial {
			val profile = checkNotNull(registry().selected())
			check(profile.getString("id") == notice.wallet)
			val record = restored(profile).firstOrNull { RecoveryNotice.from(notice.wallet, it) == notice }
				?: error("This warning has already changed")
			check(listOf("paymentHash", "txid", "attemptID").none { record.has(it) })
			removeBackupReference(profile, record)
		}
	}

	private fun removeBackupReference(profile: JSONObject, reference: JSONObject) {
		val records = restored(profile).filter { it.toString() != reference.toString() }
		val next = JSONObject(profile.toString()).put("appRecoveryRecords", JSONArray(records))
		if (reference.has("paymentHash") && records.none { it.opt("kind") == reference.opt("kind") && it.opt("paymentHash") == reference.opt("paymentHash") })
			next.optJSONObject("recoveryNodeRoutes")?.remove(localRouteKey(reference))
		saveRecord(next)
		if (record?.opt("id") == profile.opt("id")) record = next
	}

	internal suspend fun checkBackupNotice(notice: RecoveryNotice): String {
		val (profile, r) = serial { currentReference(notice) }
		val hash = r.optString("paymentHash")
		suspend fun originalNode(): LightningNode {
			val c = serial { configuredNode() }
			val matches = if (r.has("nodeEndpoint")) c.endpoint == r.getString("nodeEndpoint") && c.implementation == r.getString("nodeImplementation")
			else {
				val bound = profile.optJSONObject("recoveryNodeRoutes")?.optJSONObject(localRouteKey(r))
				bound != null && bound.opt("digest") == RecoveryNodeReview.from(notice, c).endpointDigest && bound.opt("implementation") == c.implementation
			}
			check(matches) { "Reconnect the original node in Lightning before checking this payment" }
			return LightningNode.open(appContext, c)
		}
		val observations = mutableListOf<String>()
		suspend fun bridgeState(): String? {
			if (!r.has("bridgeStatusToken")) return null
			val quote = BridgeQuote(JSONObject().put("hash", hash).put("token", r.getString("bridgeStatusToken")))
			val key = serial { vault.read("bridge-api-key")?.let { try { String(it, Charsets.UTF_8) } finally { it.fill(0) } } }
			val status = try { LightningBridge(key.orEmpty()).status(quote) }
			catch (e: kotlinx.coroutines.CancellationException) { throw e }
			catch (_: Exception) { observations.add("Bridge status unavailable."); return null }
			val state = status.optString("state")
			if (state !in setOf("quoted", "offered", "funded", "paid", "paying", "settled", "failing", "aborting", "expiring", "failed", "aborted", "expired", "lost")) return null
			if (state == "settled" && !BridgeSettlement.proof(status.optString("preimage"), hash)) {
				observations.add("Bridge settlement proof could not be verified.")
				return null
			}
			observations.add(if (state == "settled") "Bridge settlement proof verified." else "Bridge reports $state.")
			return state
		}
		val outcome = when (notice.kind) {
			"node_payment" -> NodePaymentStatus.decode(originalNode().track(hash), hash)
			"bridge_receive" -> {
				bridgeState()
				val receipt = try { originalNode().recoveredReceipt(hash) }
				catch (e: kotlinx.coroutines.CancellationException) { throw e }
				catch (_: Exception) { observations.add("Check the original node for receipt."); null }
				when (receipt) {
					NodeInvoiceReceipt.PAID -> "succeeded"
					NodeInvoiceReceipt.ENDED -> "failed"
					else -> null
				}
			}
			"bridge_send" -> {
				val bridge = bridgeState()
				if (bridge == "settled") "succeeded" else {
					val funding = try {
						if (notice.endpoint.isNotEmpty()) NodePaymentStatus.decode(originalNode().track(hash), hash)
						else serial {
							if (!connected || record?.opt("id") != notice.wallet) null
							else invoke("inspect_payment_status", JSONObject().put("payment_hash", hash)).optString("state")
						}
					} catch (e: kotlinx.coroutines.CancellationException) { throw e }
					catch (_: Exception) { null }
					if (funding in setOf("succeeded", "paid")) observations.add("Funding confirmed. Recipient settlement still needs verification.")
					if (bridge in setOf("failed", "expired", "aborted") && funding in setOf("failed", "not_sent")) "failed" else null
				}
			}
			"wallet_warning" -> serial {
				openStored()
				check(connected && record?.opt("id") == notice.wallet) { "Connect the original wallet backend in Settings first" }
				val attempt = invoke("outgoing_payment").optJSONObject("attempt")
				val checked = when {
					r.has("attemptID") && attempt?.opt("attempt_id") == r.getString("attemptID") ->
						invoke("check_outgoing_payment").optJSONObject("attempt")?.optString("state")
					hash.isNotEmpty() -> invoke("inspect_payment_status", JSONObject().put("payment_hash", hash)).optString("state")
					r.has("txid") -> {
						val txid = r.getString("txid")
						val txs = invoke("activity").getJSONArray("onchain")
						if (PortablePaymentRecovery.records(txs).any { it.opt("txid") == txid && it.opt("confirmed") == true }) "completed" else null
					}
					else -> null
				}
				when (PaymentStatus.from(checked.orEmpty())) {
					PaymentStatus.COMPLETE -> "succeeded"
					PaymentStatus.NOT_SENT -> "failed"
					else -> null
				}
			}
			else -> null
		}
		if (outcome !in setOf("succeeded", "failed")) return (observations + "Outcome still unknown. The warning remains saved.").joinToString(" ")
		serial {
			val profile = checkNotNull(registry().selected())
			check(profile.opt("id") == notice.wallet)
			check(restored(profile).any { it.toString() == r.toString() }) { "The recovery record changed" }
			removeBackupReference(profile, r)
		}
		return if (outcome == "succeeded") "Payment confirmed." else "The original backend confirmed this payment ended without completing."
	}

	private fun pendingRecords(): JSONObject {
		readJSON("wallet-pending")?.let {
			return it
		}
		val all = JSONObject()
		val old = readJSON("wallet")
		val legacy = readJSON("pending")
		if (old != null && legacy != null) all.put(old.getString("id"), legacy)
		vault.write("wallet-pending", all.toString().toByteArray())
		return all
	}

	private fun requireRecoverySupport(archive: JSONObject) {
		if (archive.getInt("version") < 2) return
		val caps = invoke("backup_capabilities")
		check(caps.optInt("recovery_version") == 2 && (archive.getInt("version") < 3 || caps.optInt("app_recovery_version") == 1)) {
			"Update the wallet engine before restoring this backup"
		}
	}

	suspend fun savePending(result: JSONObject) = serial {
		val all = pendingRecords()
		val id = registry().selected()?.getString("id") ?: error("No active wallet")
		all.put(id, result)
		vault.write("wallet-pending", all.toString().toByteArray())
	}

	private fun pendingFor(id: String): JSONObject? {
		val all = pendingRecords()
		val warning = restored(registry().entries().firstOrNull { it.opt("id") == id }).firstOrNull { it.opt("kind") == "wallet_warning" }
		if (warning != null) return PortablePaymentRecovery.legacy(warning)
		if (!all.has(id)) return null
		val saved = all.get(id)
		check(saved is JSONObject) { "Saved payment status could not be read. Verify the payment outcome before trying again." }
		return saved
	}

	suspend fun pending() = serial {
		val id = registry().selected()?.getString("id") ?: return@serial null
		openStored()
		recoveredPending(pendingFor(id))
	}

	private fun recoveredPending(legacy: JSONObject?): JSONObject? {
		val native = invoke("outgoing_payment").optJSONObject("attempt")
		return PendingPaymentRecovery.select(legacy, native)
	}

	suspend fun checkPending(): JSONObject? {
		val notice = serial {
			val profile = registry().selected()
			restored(profile).firstOrNull { it.opt("kind") == "wallet_warning" }?.let { RecoveryNotice.from(profile!!.getString("id"), it) }
		}
		if (notice != null) {
			if (notice.reference.isNotEmpty()) checkBackupNotice(notice)
			return pending()
		}
		return serial { checkLocalPending() }
	}

	private fun checkLocalPending(): JSONObject? {
		openStored()
		check(connected) { "Connect your chain backend in Settings first" }
		val id = registry().selected()?.getString("id") ?: return null
		val previous = recoveredPending(pendingFor(id)) ?: return null
		val next = if (previous.optString("attempt_id").isNotEmpty()) {
			val saved = invoke("outgoing_payment").optJSONObject("attempt")
			check(saved?.optString("attempt_id") == previous.getString("attempt_id")) {
				"The saved warning refers to another payment. Verify its outcome before sending."
			}
			invoke("check_outgoing_payment").optJSONObject("attempt") ?: previous
		} else {
			val hash = previous.optString("payment_hash")
			if (hash.isEmpty()) return previous
			val result = invoke("inspect_payment_status", JSONObject().put("payment_hash", hash))
			JSONObject(previous.toString()).put("state", result.getString("state"))
		}
		val all = pendingRecords().put(id, next)
		vault.write("wallet-pending", all.toString().toByteArray())
		return next
	}

	suspend fun close() = serial {
		if (opened) invoke("close")
		opened = false
		connected = false
		record = null
	}
}
