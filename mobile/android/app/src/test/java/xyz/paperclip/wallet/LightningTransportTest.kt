package xyz.paperclip.wallet

import java.io.IOException
import java.net.InetAddress
import java.net.Proxy
import java.security.MessageDigest
import kotlinx.coroutines.runBlocking
import okhttp3.Request
import okhttp3.mockwebserver.MockResponse
import okhttp3.mockwebserver.MockWebServer
import okhttp3.tls.HandshakeCertificates
import okhttp3.tls.HeldCertificate
import org.junit.Assert.*
import org.junit.Test

class LightningTransportTest {
	@Test
	fun exactCertificatePinAcceptsOnlyTheTrustedLeaf() {
		val cert =
			HeldCertificate.Builder()
				.commonName("test-node")
				.addSubjectAlternativeName("localhost")
				.build()
		val tls = HandshakeCertificates.Builder().heldCertificate(cert).build()
		val server = MockWebServer()
		server.useHttps(tls.sslSocketFactory(), false)
		server.start()
		try {
			val pin =
				MessageDigest.getInstance("SHA-256").digest(cert.certificate.encoded).joinToString(
					"",
				) {
					"%02x".format(it)
				}
			val c =
				NodeConnection(
					endpoint = server.url("/").toString(),
					credential = "00",
					pin = pin,
					proxy = "",
				)
			server.enqueue(MockResponse().setBody("{}"))
			LightningNode.transport(c, "")
				.newCall(Request.Builder().url(server.url("/v1/getinfo")).build())
				.execute()
				.use { assertEquals(200, it.code) }
			val bad = LightningNode.transport(c.copy(pin = "00".repeat(32)), "")
			assertThrows(IOException::class.java) {
				bad.newCall(Request.Builder().url(server.url("/v1/getinfo")).build()).execute()
			}
			assertEquals(1, server.requestCount)
		} finally {
			server.shutdown()
		}
	}

	@Test
	fun opensslLeafFingerprintVerifiesTheCanonicalEndpointAndKeepsFailuresDistinct() = runBlocking {
		val cert = HeldCertificate.Builder().commonName("fixture").build()
		val tls = HandshakeCertificates.Builder().heldCertificate(cert).build()
		val pin = MessageDigest.getInstance("SHA-256").digest(cert.certificate.encoded)
			.joinToString(":") { "%02X".format(it) }
		for ((bind, address) in listOf("127.0.0.1" to "LOCALHOST", "::1" to "[0:0:0:0:0:0:0:1]")) {
			val server = MockWebServer()
			server.useHttps(tls.sslSocketFactory(), false)
			server.start(InetAddress.getByName(bind), 0)
			try {
				val c = NodeConnection(endpoint = "https://$address:${server.port}", credential = "00", pin = pin, proxy = "")
				fun node(settings: NodeConnection) = LightningNode(settings, LightningNode.transport(settings, ""))
				for ((candidate, guidance) in listOf("" to "self-signed", "01".repeat(32) to "saved fingerprint")) {
					try { node(c.copy(pin = candidate)).info(); fail("Untrusted certificate must fail") }
					catch (e: IOException) { assertTrue(NodeHTTPTransport.tlsFailure(e).orEmpty().contains(guidance)) }
				}
				assertEquals(0, server.requestCount)
				server.enqueue(MockResponse().setBody("{}"))
				node(c).info()
				val verified = server.takeRequest()
				assertEquals("/v1/getinfo", verified.path)
				assertEquals("00", verified.getHeader("Grpc-Metadata-macaroon"))
				assertEquals(1, server.requestCount)
			} finally { server.shutdown() }
		}
	}

	@Test
	fun configuredTorNeverBecomesDirectAndRequestsAreNotReplayed() {
		val c = NodeConnection(endpoint = "https://example.onion:8180", credential = "00")
		assertThrows(IllegalArgumentException::class.java) { LightningNode.transport(c, "") }
		val client = LightningNode.transport(c, "socks5h://127.0.0.1:1")
		assertEquals(Proxy.Type.SOCKS, client.proxy!!.type())
		assertFalse(client.retryOnConnectionFailure)
		assertFalse(client.followRedirects)
	}
}
