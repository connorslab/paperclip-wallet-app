package xyz.paperclip.wallet

import java.net.InetSocketAddress
import java.net.Proxy
import java.net.URI
import java.security.MessageDigest
import java.security.cert.CertPathValidatorException
import java.security.cert.CertificateException
import java.security.cert.CertificateExpiredException
import java.security.cert.CertificateNotYetValidException
import java.security.cert.X509Certificate
import java.util.concurrent.TimeUnit
import javax.net.ssl.SSLContext
import javax.net.ssl.SSLException
import javax.net.ssl.SSLPeerUnverifiedException
import javax.net.ssl.X509TrustManager
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.OkHttpClient

internal class NodePinMismatch : CertificateException("The node TLS certificate does not match any saved SHA256 fingerprint")

/** Used only after validating the endpoint, exact leaf pin and explicit Tor route. */
internal object NodeHTTPTransport {
	private val fingerprintFormat = Regex("(?:[0-9A-Fa-f]{64}|(?:[0-9A-Fa-f]{2}:){31}[0-9A-Fa-f]{2})")

	fun certificatePins(raw: String): Set<String> {
		if (raw.isEmpty()) return emptySet()
		val values = raw.split(',').map(String::trim)
		require(values.size <= 4 && values.all(fingerprintFormat::matches)) {
			"Enter up to four SHA-256 certificate fingerprints, using 64 hex digits or 32 colon-separated byte pairs per fingerprint."
		}
		return values.map { it.replace(":", "").lowercase() }.toSet()
	}

	fun tlsFailure(error: Exception): String? {
		val causes = generateSequence<Throwable>(error) { it.cause }.toList()
		if (causes.none { it is SSLException }) return null
		return when {
			causes.any { it is NodePinMismatch } ->
				"The REST server’s certificate differs from the saved fingerprint. Verify the current SHA-256 fingerprint on your node before updating it here."
			causes.any { it is CertificateExpiredException || it is CertificateNotYetValidException ||
				(it is CertPathValidatorException && it.reason in setOf(CertPathValidatorException.BasicReason.EXPIRED, CertPathValidatorException.BasicReason.NOT_YET_VALID)) } ->
				"The REST server’s certificate is outside its validity dates. Check the phone’s clock and the certificate on your node."
			causes.any { it is SSLPeerUnverifiedException } ->
				"Check that the HTTPS REST hostname matches the name on the node’s certificate."
			causes.any { it is CertificateException || it is CertPathValidatorException } ->
				"The phone could not verify the REST certificate. For a self-signed certificate, enter its SHA-256 fingerprint from your trusted node settings."
			else ->
				"TLS could not establish a secure connection. Check that this is the node’s HTTPS REST address and port. Changing access permissions won’t fix a TLS handshake."
		}
	}

	fun create(endpoint: String, pin: String, route: String): OkHttpClient {
			val b =
				OkHttpClient.Builder()
					.followRedirects(false)
					.followSslRedirects(false)
					.retryOnConnectionFailure(false)
					.connectTimeout(30, TimeUnit.SECONDS)
					.readTimeout(60, TimeUnit.SECONDS)
					.callTimeout(90, TimeUnit.SECONDS)
					.cache(null)
			b.proxy(
				if (route.isBlank()) Proxy.NO_PROXY
				else
					URI(route).let {
						require(it.scheme == "socks5h" && it.host != null && it.port in 1..65535)
						Proxy(Proxy.Type.SOCKS, InetSocketAddress(it.host, it.port))
					},
			)
			val pins = certificatePins(pin)
			if (pins.isNotEmpty()) {
				val expectedHost = endpoint.toHttpUrl().host
				fun matches(cert: X509Certificate) =
					MessageDigest.getInstance("SHA-256").digest(cert.encoded).joinToString("") {
						"%02x".format(it)
					} in pins
				val trust =
					object : X509TrustManager {
						override fun getAcceptedIssuers(): Array<X509Certificate> = emptyArray()

						override fun checkClientTrusted(
							chain: Array<X509Certificate>,
							authType: String,
						) {
							throw CertificateException("Client certificates are unsupported")
						}

						override fun checkServerTrusted(
							chain: Array<X509Certificate>,
							authType: String,
						) {
							if (chain.isEmpty()) throw CertificateException("The host did not provide a certificate")
							if (!matches(chain[0])) throw NodePinMismatch()
						}
					}
				val tls = SSLContext.getInstance("TLS").apply { init(null, arrayOf(trust), null) }
				b.sslSocketFactory(tls.socketFactory, trust)
				// Exact leaf pin is the user's trust anchor, including self-signed onion
				// certificates.
				b.hostnameVerifier { host, session ->
					host == expectedHost &&
						runCatching { matches(session.peerCertificates[0] as X509Certificate) }
							.getOrDefault(false)
				}
			}
			return b.build()
	}
}
