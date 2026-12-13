package xyz.paperclip.wallet

import org.junit.Assert.*
import org.junit.Test

class PaymentInputTest {
	@Test
	fun onchainRecipientScan() {
		val address = "bcrt1q" + "x".repeat(38)
		val uri = "bitcoin:$address?amount=0.00000001"
		assertEquals(1L, PaymentInput.onchainRecipient(uri).amount)
		assertEquals(address, PaymentInput.onchainRecipient(address, sweep = true).destination)
		assertThrows(Exception::class.java) { PaymentInput.onchainRecipient(uri, sweep = true) }
		for (invalid in listOf("lightning:$address", "lnbc100u1example", "https://example.org", "$uri&amount=1", "ark1abc"))
			assertThrows(Exception::class.java) { PaymentInput.onchainRecipient(invalid) }
	}

	@Test
	fun scannerExtractsAmountWithoutFloatingPointRounding() {
		val request = PaymentInput.scan("bitcoin:bc1qfixture?amount=0.00000001&label=Example")
		assertEquals("bc1qfixture", request.destination)
		assertEquals(1L, request.amount)
		assertEquals("lnbcfixture", PaymentInput.scan("LIGHTNING:lnbcfixture").destination)
	}

	@Test
	fun unsupportedRequiredOrAmbiguousParametersAreRejected() {
		for (value in
			listOf(
				"bitcoin://host/address",
				"bitcoin:address?req-feature=1",
				"bitcoin:address?amount=1&amount=2",
				"bitcoin:address?amount=0",
				"bitcoin:address?amount=1e2",
				"bitcoin:address?amount=0.000000001",
				"bitcoin:address#fragment",
			)) {
			assertThrows(Exception::class.java) { PaymentInput.scan(value) }
		}
	}
}
