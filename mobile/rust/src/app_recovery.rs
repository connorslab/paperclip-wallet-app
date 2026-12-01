//! Mobile-only lookup references. These fields cannot authorize spending or carry node credentials.
use anyhow::{Context, ensure};
use serde::Deserialize;
use serde_json::Value;

#[derive(Deserialize)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
struct Reference<'a> {
	kind: &'a str,
	payment_hash: Option<&'a str>,
	txid: Option<&'a str>,
	#[serde(rename = "attemptID")]
	attempt_id: Option<&'a str>,
	node_endpoint: Option<&'a str>,
	node_implementation: Option<&'a str>,
	bridge_status_token: Option<&'a str>,
}

fn lower_hex(value: &str, length: usize) -> bool {
	value.len() == length && value.bytes().all(|byte| byte.is_ascii_digit() || (b'a'..=b'f').contains(&byte))
}

fn origin(endpoint: &str) -> bool {
	if endpoint.len() > 2048 || endpoint.bytes().any(|byte| byte.is_ascii_whitespace() || byte.is_ascii_control() || byte == b'\\') {
		return false;
	}
	let Some((scheme, authority)) = endpoint.split_once("://") else { return false; };
	let authority = authority.strip_suffix('/').unwrap_or(authority);
	if !matches!(scheme, "http" | "https") || authority.is_empty() || authority.contains(['/', '@', '#', '?']) {
		return false;
	}
	url::Url::parse(endpoint).is_ok_and(|url| url.host().is_some())
}

pub(super) fn validate(envelope: &Value, owner: &str) -> anyhow::Result<()> {
	let fields = envelope.as_object().context("Missing app payment recovery envelope")?;
	ensure!(fields.len() == 3 && envelope["version"].as_u64() == Some(1), "Unsupported app payment recovery data");
	ensure!(envelope["owner"].as_str() == Some(owner), "App payment recovery data belongs to another wallet");
	let records = envelope["records"].as_array().context("Missing app payment recovery records")?;
	ensure!(records.len() <= 2048, "Too many app payment recovery records");
	for record in records {
		// Replace parser errors before they reach logs or the UI; these fields are private.
		let reference = Reference::deserialize(record).map_err(|_| anyhow::anyhow!("Invalid app payment recovery record"))?;
		let bridge = matches!(reference.kind, "bridge_send" | "bridge_receive");
		ensure!(bridge || matches!(reference.kind, "node_payment" | "wallet_warning"), "Unknown app payment record kind");
		ensure!(reference.kind == "wallet_warning" || reference.payment_hash.is_some(), "Missing original payment hash");
		ensure!(reference.payment_hash.is_none_or(|id| lower_hex(id, 64)) && reference.txid.is_none_or(|id| lower_hex(id, 64)), "Invalid app payment reference");
		ensure!(reference.attempt_id.is_none_or(|id| !id.is_empty() && id.len() <= 128
			&& id.bytes().all(|byte| byte.is_ascii_alphanumeric() || b"._-".contains(&byte))), "Invalid payment attempt reference");
		ensure!(matches!((reference.node_endpoint, reference.node_implementation), (None, None))
			|| reference.node_endpoint.is_some_and(origin) && matches!(reference.node_implementation, Some("cln" | "lnd")), "Invalid original node binding");
		ensure!(reference.bridge_status_token.is_none_or(|token| bridge && reference.payment_hash.is_some() && lower_hex(token, 32)), "Invalid Bridge status reference");
	}
	Ok(())
}

#[cfg(test)]
mod tests {
	use super::*;
	use serde_json::json;

	#[test]
	fn accepts_private_lookup_references_and_rejects_authorization_fields() {
		let owner = "af".repeat(32);
		let hash = "bc".repeat(32);
		let token = "10".repeat(16);
		let envelope = |records: Value| json!({"version":1,"owner":owner,"records":records});
		let valid = envelope(json!([
			{"kind":"wallet_warning"},
			{"kind":"wallet_warning","txid":hash,"attemptID":"old_warning-1.2"},
			{"kind":"node_payment","paymentHash":hash,"nodeEndpoint":"https://[::1]:3010/","nodeImplementation":"cln"},
			{"kind":"bridge_send","paymentHash":hash,"bridgeStatusToken":token},
			{"kind":"bridge_receive","paymentHash":hash}
		]));
		validate(&valid, &owner).unwrap();
		assert!(validate(&valid, &"cb".repeat(32)).is_err());
		for record in [
			json!({"kind":"node_payment","paymentHash":hash,"bridgeStatusToken":token}),
			json!({"kind":"bridge_send","bridgeStatusToken":token}),
			json!({"kind":"wallet_warning","attemptID":"original/id?secret"}),
			json!({"kind":"node_payment","paymentHash":hash,"nodeEndpoint":"https://node.invalid"}),
			json!({"kind":"wallet_warning","preimage":hash}),
			json!({"kind":"wallet_warning","approved":true}),
			json!({"kind":"wallet_warning","paymentHash":"abc"}),
		] {
			assert!(validate(&envelope(json!([record])), &owner).is_err());
		}
		assert!(validate(&envelope(json!(vec![json!({"kind":"wallet_warning"});2049])), &owner).is_err());
	}

	#[test]
	fn node_binding_is_only_an_origin() {
		for endpoint in ["https://cln.invalid", "http://localhost:3010/", "https://[::1]"] {
			assert!(origin(endpoint));
		}
		for endpoint in ["https://n.invalid/token", "https://u@n.invalid", "https://@n.invalid",
			"https://n.invalid/#x", "https://n.invalid/?secret", "https://n.invalid//", "file:///tmp",
			"https://n.invalid/a/..", "https://n.invalid/\\", " https://n.invalid"] {
			assert!(!origin(endpoint));
		}
	}
}
