"""Run a native Jars pairing, restart, capacity and forget check on an iOS simulator."""
import argparse
import base64
from collections import Counter
import hashlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import ssl
import subprocess
import tempfile
from threading import Thread
import time


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("simulator", help="Simulator UDID")
    parser.add_argument("--derived-data", required=True)
    parser.add_argument("--result-bundle", required=True)
    args = parser.parse_args()
    wallet = "fixture.jmdat"
    token = "pj1_" + "a" * 64
    calls = Counter()
    coins = [{"utxo": "1" * 64 + ":0", "value": 120000, "confirmations": 6, "mixdepth": 0, "frozen": False},
             {"utxo": "2" * 64 + ":0", "value": 100000, "confirmations": 6, "mixdepth": 0, "frozen": False, "locktime": "2099-12-01"}]
    values = {
        "status": {"session": True, "wallet_name": wallet, "maker_running": False, "rescanning": False,
                   "coinjoin_in_process": False, "maker_capacity_check": True},
        "coins": {"utxos": coins},
        "maker_capacity": {"status": "insufficient", "wallet": wallet, "minimum_sat": 100000,
                           "eligible_balance_sat": 120000, "max_fillable_sat": 92799,
                           "guaranteed_max_sat": 90000, "change_reserve_sat": 27301},
    }

    class Fixture(BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def do_POST(self):
            fields = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
            op = fields["operation"]
            calls[op] += 1
            valid = (op in values and self.path == "/api/v1/paired-jars/request" and fields.get("wallet") == wallet
                     and self.headers.get("Authorization") == "Bearer " + token)
            data = json.dumps(values[op] if valid else {}).encode()
            self.send_response(200 if valid else 401)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)

    with tempfile.TemporaryDirectory() as scratch, ThreadingHTTPServer(("127.0.0.1", 0), Fixture) as server:
        cert, key = (Path(scratch) / name for name in ("cert.pem", "key.pem"))
        subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "1",
                        "-subj", "/CN=127.0.0.1", "-addext", "subjectAltName=IP:127.0.0.1",
                        "-keyout", key, "-out", cert], check=True, capture_output=True)
        context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        context.load_cert_chain(cert, key)
        server.socket = context.wrap_socket(server.socket, server_side=True)
        Thread(target=server.serve_forever, daemon=True).start()
        pairing = {"kind": "paperclip-jars-v1", "scope": "jars_manage_v1", "wallet": wallet, "token": token,
                   "endpoint": f"https://127.0.0.1:{server.server_port}", "expires": int(time.time()) + 3600,
                   "certificate_sha256": hashlib.sha256(ssl.PEM_cert_to_DER_cert(cert.read_text())).hexdigest()}
        code = "paperclip-jars:" + base64.urlsafe_b64encode(json.dumps(pairing).encode()).rstrip(b"=").decode()
        project = Path(__file__).resolve().parents[1] / "Paperclip.xcodeproj"
        try:
            subprocess.run(["xcodebuild", "-project", project, "-scheme", "Paperclip", "-configuration", "Debug",
                            "-destination", f"platform=iOS Simulator,id={args.simulator}", "-derivedDataPath", args.derived_data,
                            "-resultBundlePath", args.result_bundle, "-parallel-testing-enabled", "NO",
                            "-only-testing:PaperclipUITests/AdaptiveLayoutTests/testVerifiedPairingReconnectsAfterRelaunchAndForgettingPersists", "test"],
                           env={**os.environ, "TEST_RUNNER_PAPERCLIP_SYNTHETIC_PAIRING": code}, check=True)
        finally:
            server.shutdown()
        if set(calls) != set(values) or calls["coins"] < 2 or calls["maker_capacity"] != 1:
            raise RuntimeError(f"Unexpected fixture operations: {calls}")
        print("Saved grant restored over pinned HTTPS and forgotten after restart. Read-only fixture calls:", dict(calls))


if __name__ == "__main__":
    main()
