"""Add the isolated Jam and RPC-filter companions to an Umbrel candidate."""
import json
from pathlib import Path
import re


DEFAULT_NODE_APP = 'kilombino-bitcoin-knots'
NODE_EXPORTS = {
    DEFAULT_NODE_APP: ('APP_KILOMBINO_KNOTS', 'NODE_IP'),
    'blake2b-bitcoin-knots': ('APP_BLAKE2B', 'RPC_HOST'),
    'paulscode-knots-blake2b': ('APP_KNOTS_BLAKE2B', 'NODE_IP'),
    'bitcoin': ('APP_BITCOIN', 'NODE_IP'),
}


def add_bundled_jam(directory, image, app, node_app):
    if not re.fullmatch(r'[a-z0-9][a-z0-9.:/_-]*:[A-Za-z0-9_.-]+@sha256:[0-9a-f]{64}', image):
        raise ValueError('Jam needs its tested, immutable multi-architecture companion image')
    directory = Path(directory)
    compose = json.loads((directory / 'docker-compose.yml').read_text())
    services = compose['services']
    # Native phones present a scoped Jars bearer, not an Umbrel browser cookie.
    # Only this exact authenticated endpoint bypasses the additional app login.
    services['app_proxy']['environment']['PROXY_AUTH_WHITELIST'] = '/api/v1/paired-jars/request'
    common = {'image': image, 'user': '1000:1000', 'restart': 'unless-stopped',
        'stop_grace_period': '2m', 'security_opt': ['no-new-privileges:true'], 'cap_drop': ['ALL']}
    # Umbrel sources the exports of the declared dependency. Knots BLAKE2b
    # supplies a Compose hostname, not the IP field from the virtual bitcoin app.
    prefix, host_key = NODE_EXPORTS[node_app]
    host_var = f'{prefix}_{host_key}'
    host, port, user, password = ('${' + key + ':-}' for key in
        (host_var, f'{prefix}_RPC_PORT', f'{prefix}_RPC_USER', f'{prefix}_RPC_PASS'))
    node_environment = {'PYTHONUNBUFFERED': '1', 'NODE_BITCOIN_IP': host, 'NODE_BITCOIN_PORT': port,
        'NODE_BITCOIN_USER': user, 'NODE_BITCOIN_PASS': password}
    services['jam-rpc'] = {**common,
        'entrypoint': ['/opt/venv/bin/python', '/usr/local/lib/jm-xbt/paperclip-rpc-entry.py'],
        'environment': node_environment,
        'volumes': ['${APP_DATA_DIR}/jam-rpc:/rpc-filter']}
    services['jam'] = {**common, 'depends_on': ['wallet', 'jam-rpc'],
        'network_mode': 'service:wallet',
        'entrypoint': ['tini', '-g', '--', '/opt/venv/bin/python', '/usr/local/lib/paperclip/umbrel-jars-start.py'],
        'environment': {'JMWALLETD_HOST': '127.0.0.1', 'JM_XBT_RPC_FILTER': 'external',
            'BITCOIN_RPC_URL': 'http://' + app + '_jam-rpc_1:28187',
            'BITCOIN_RPC_COOKIE': '/run/jm-xbt-rpc/client.cookie',
            'PAPERCLIP_JAM_PUBLIC_CERT_FILE': '/run/paperclip-jam-public/cert.pem'},
        'volumes': ['${APP_DATA_DIR}/jam:/data', '${APP_DATA_DIR}/jam-rpc:/run/jm-xbt-rpc:ro',
            '${APP_DATA_DIR}/jam-public:/run/paperclip-jam-public',
            '${APP_DATA_DIR}/hooks/umbrel-jars-start.py:/usr/local/lib/paperclip/umbrel-jars-start.py:ro']}
    # Share only the network namespace, never Jam's wallet files or TLS key.
    # Its loopback HTTPS certificate remains valid without disabling hostname checks.
    wallet = services['wallet']
    # The wallet owns the namespace: a failed/stopped Jam must not take the
    # wallet UI down or prevent users reaching recovery and connection settings.
    wallet['volumes'].append('${APP_DATA_DIR}/jam-public:/run/paperclip-jam-public:ro')
    wallet['environment']['PAPERCLIP_UMBREL_INDEXERS'] = '${APP_PAPERCLIP_INDEXERS:-}'
    wallet['environment']['BARKD_JARS_PAIRING_ONION'] = '${APP_HIDDEN_SERVICE:-}'
    wallet['environment']['BARKD_JARS_PAIRING_HTTPS_ORIGINS'] = '${APP_PAPERCLIP_JARS_PAIRING_HTTPS_ORIGINS:-}'
    wallet['environment']['BARKD_JARS_PAIRING_CA_PEM'] = '${APP_PAPERCLIP_JARS_PAIRING_CA_PEM:-}'
    wallet['environment'].update(BARKD_JOINBLAKET_URL='https://localhost:28183',
        BARKD_JOINBLAKET_CA_FILE='/run/paperclip-jam-public/cert.pem',
        PAPERCLIP_NODE_RPC_URL='${' + host_var + ':+${' + prefix + '_RPC_PORT:+http://' + host + ':' + port + '}}',
        PAPERCLIP_NODE_RPC_USER=user, PAPERCLIP_NODE_RPC_PASSWORD=password)
    (directory / 'docker-compose.yml').write_text(json.dumps(compose, indent=2) + '\n')
    manifest = json.loads((directory / 'umbrel-app.yml').read_text())
    manifest['dependencies'] = [node_app]
    manifest['description'] += ' Includes a separate JoinBlaket/Jam wallet with five jars. The installed node is checked for BLAKE2b before Jam starts. Backups must include data, jam, jam-rpc and jam-public.'
    (directory / 'umbrel-app.yml').write_text(json.dumps(manifest, indent=2) + '\n')
    for volume in ('jam', 'jam-rpc', 'jam-public'):
        (directory / volume).mkdir()
        (directory / volume / '.gitkeep').touch()
