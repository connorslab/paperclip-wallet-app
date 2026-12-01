"""Start Jars after its restricted filter can read the node's wallet RPC."""
import base64
from http.client import HTTPConnection, HTTPException
import json
import os
from pathlib import Path
import time
from urllib.parse import urlsplit


def wallet_rpc_status(endpoint, cookie):
    waiting = 'Waiting for Jars to reach the XBT node through its RPC filter.'
    try:
        token = base64.b64encode(cookie.read_bytes().strip()).decode('ascii')
        address = urlsplit(endpoint)
        connection = HTTPConnection(address.hostname, address.port, timeout=5)
        try:
            connection.request('POST', '/', body=b'{"jsonrpc":"1.0","id":"jars-start","method":"listwallets","params":[]}',
                               headers={'Authorization': 'Basic ' + token, 'Content-Type': 'application/json'})
            response = connection.getresponse()
            reply = json.loads(response.read(262145))
            if not isinstance(reply, dict) or reply.get('id') != 'jars-start':
                return waiting
            error = reply.get('error')
            if isinstance(error, dict) and error.get('code') == -32601:
                return 'Jars requires a wallet-enabled XBT node. Wallet RPC is unavailable on the selected node.'
            if response.status == 200 and error is None and isinstance(reply.get('result'), list):
                return None
        finally:
            connection.close()
    except (OSError, HTTPException, ValueError):
        pass
    return waiting


if __name__ == '__main__':
    previous = None
    while message := wallet_rpc_status(os.environ['BITCOIN_RPC_URL'], Path(os.environ['BITCOIN_RPC_COOKIE'])):
        if message != previous:
            print(message, flush=True)
            previous = message
        time.sleep(5)
    os.execlp('jm-xbt-entrypoint', 'jm-xbt-entrypoint')
