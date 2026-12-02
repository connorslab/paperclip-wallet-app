package xyz.paperclip.wallet

import java.security.MessageDigest
import kotlinx.coroutines.runBlocking
import okhttp3.mockwebserver.MockResponse
import okhttp3.mockwebserver.MockWebServer
import okhttp3.tls.HandshakeCertificates
import okhttp3.tls.HeldCertificate
import org.junit.Assert.*
import org.junit.Test

class LightningRequestsTest {
	@Test fun setupRecognizesOnlyKnownGatewayErrorsInABoundedResponse() = runBlocking {
		val server = MockWebServer()
		server.start()
		try {
			val c = NodeConnection(endpoint = server.url("/").toString(), credential = "00", proxy = "")
			val client = okhttp3.OkHttpClient()
			val node = LightningNode(c, client)
			for ((error, guidance) in listOf(
				"""{"code":2,"message":"cannot determine data format of binary-encoded macaroon","details":[]}""" to "complete hexadecimal macaroon",
				"""{"code":2,"message":"expected 1 macaroon, got 0","details":[]}""" to "did not receive the macaroon",
				"""{"code":2,"message":"expected 1 macaroon, got 0 (sensitive detail)"}""" to "HTTP 500",
				"""{"code":2,"message":"expected 1 macaroon, got 0","details":["${"x".repeat(4096)}"]}""" to "HTTP 500",
				"""{"code":7,"message":"sensitive detail"}""" to "read permissions",
				"""{"code":16,"message":"sensitive detail"}""" to "authenticate",
				"""{"code":13,"message":"sensitive detail"}""" to "HTTP 500",
			)) {
				server.enqueue(MockResponse().setResponseCode(500).setBody(error))
				try { node.info(); fail("Expected gateway failure") }
				catch (e: RuntimeException) {
					assertTrue(e.message.orEmpty().contains(guidance))
					assertFalse(e.message.orEmpty().contains("sensitive detail"))
				}
			}
			for ((impl, path, guidance) in listOf(Triple("lnd", "v1/channels", "read permissions"),
				Triple("cln", "v1/getinfo", "HTTP 500"), Triple("lnd", "v1/invoices", "HTTP 500"))) {
				server.enqueue(MockResponse().setResponseCode(500).setBody("""{"code":7,"message":"sensitive detail"}"""))
				try {
					LightningNode(c.copy(implementation = impl), client).request(path)
					fail("Expected gateway failure")
				} catch (e: RuntimeException) {
					assertTrue(e.message.orEmpty().contains(guidance))
					assertFalse(e.message.orEmpty().contains("sensitive detail"))
				}
			}
		} finally { server.shutdown() }
	}

	@Test fun setupSeparatesWrongProtocolFromMacaroonPermissions() = runBlocking {
		val server = MockWebServer()
		server.start()
		try {
			val c = NodeConnection(endpoint = server.url("/").toString(), credential = "00", proxy = "")
			val node = LightningNode(c, okhttp3.OkHttpClient())
			for ((status, type, guidance) in listOf(
				Triple(415, "text/plain", "LND REST"), Triple(200, "application/grpc+proto", "LND REST"),
				Triple(200, "text/html; charset=UTF-8", "LND REST"), Triple(200, "text/plain", "LND REST"),
				Triple(401, "text/html", "HTTP 401"), Triple(403, "text/html", "HTTP 403"))) {
				server.enqueue(MockResponse().setResponseCode(status).setHeader("Content-Type", type).setBody("<html>fixture marker</html>"))
				try { node.info(); fail("Expected setup error for $status $type") }
				catch (e: IllegalStateException) {
					assertTrue(e.message.orEmpty().contains(guidance))
					assertFalse(e.message.orEmpty().contains("fixture marker"))
				}
			}
			assertEquals(6, server.requestCount)
		} finally { server.shutdown() }
	}

	@Test
	fun authenticatedInfoAndStatusUsePinnedTlsWithoutFollowingRedirects() =
		runBlocking<Unit> {
			val certificate = HeldCertificate.Builder().commonName("fixture").build()
			val server = MockWebServer()
			server.useHttps(
				HandshakeCertificates.Builder()
					.heldCertificate(certificate)
					.build()
					.sslSocketFactory(),
				false,
			)
			server.start()
			try {
				val pin =
					MessageDigest.getInstance("SHA-256")
						.digest(certificate.certificate.encoded)
						.joinToString("") { "%02x".format(it) }
				val connection =
					NodeConnection(
						endpoint = server.url("/").toString(),
						credential = "00",
						pin = pin,
						proxy = "",
					)
				val node = LightningNode(connection, LightningNode.transport(connection, ""))
				server.enqueue(
					MockResponse().setBody("{\"identity_pubkey\":\"02${"11".repeat(32)}\"}"),
				)
				assertEquals(66, node.info().getString("identity_pubkey").length)
				val info = server.takeRequest()
				assertEquals("/v1/getinfo", info.path)
				assertEquals("00", info.getHeader("Grpc-Metadata-macaroon"))
				val hash = "22".repeat(32)
				server.enqueue(
					MockResponse()
						.setBody(
							"{\"result\":{\"payment_hash\":\"$hash\",\"status\":\"SUCCEEDED\"}}\n",
						),
				)
				assertEquals("succeeded", NodePaymentStatus.decode(node.track(hash), hash))
				assertTrue(server.takeRequest().path!!.startsWith("/v2/router/track/"))
				server.enqueue(
					MockResponse().setResponseCode(302).addHeader("Location", server.url("/leak")),
				)
				try {
					node.info()
					fail("Redirect must be rejected")
				} catch (_: IllegalArgumentException) {}
				assertEquals(3, server.requestCount)
			} finally {
				server.shutdown()
			}
		}
}
