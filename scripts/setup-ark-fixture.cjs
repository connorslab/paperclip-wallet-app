// Only the initial regtest handshake and an empty mailbox. No signing or payments.
const http2 = require('node:http2');
const { execFileSync } = require('node:child_process');

function encode(type, input) {
  return execFileSync('protoc', [
    '-Iserver-rpc/protos', '--encode=bark_server.' + type, 'bark_server.proto'
  ], { input });
}

const key = '0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798'
  .match(/../g).map(byte => '\\x' + byte).join('');
const version = 0x584254000005;
const replies = new Map([
  ['Handshake', encode('HandshakeResponse',
    'min_protocol_version: ' + version + ' max_protocol_version: ' + version)],
  ['GetArkInfo', encode('ArkInfo', [
    'network: "regtest" server_pubkey: "' + key + '" mailbox_pubkey: "' + key + '"',
    'round_interval_secs: 60 nb_round_nonces: 2 vtxo_exit_delta: 144 vtxo_lifetime: 2016',
    'required_board_confirmations: 1 max_offboard_inputs: 32 max_vtxo_exit_depth: 1 exit_profile: 2',
    'fees { board{} offboard{} refresh{} lightning_receive{} lightning_send{} }'
  ].join('\n'))],
  ['ReadMailbox', Buffer.alloc(0)]
]);

const server = http2.createServer();
server.on('stream', (stream, headers) => {
  const payload = replies.get(headers[':path'].split('/').pop());
  stream.on('error', () => {}); // The client cancels background tasks on shutdown.
  stream.resume();
  stream.respond({ ':status': 200, 'content-type': 'application/grpc' }, { waitForTrailers: true });
  stream.on('wantTrailers', () => stream.sendTrailers({ 'grpc-status': payload ? '0' : '12' }));
  if (!payload) return stream.end();
  const frame = Buffer.alloc(5);
  frame.writeUInt32BE(payload.length, 1);
  stream.end(Buffer.concat([frame, payload]));
});
server.listen(0, '127.0.0.1', () => console.log('http://127.0.0.1:' + server.address().port));
