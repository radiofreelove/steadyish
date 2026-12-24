import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Checks a published edition with the real `openssl` program, the way a
/// curious reader would.
bool opensslVerifies(List<int> envelope, Uint8List publicKey) {
  final json = jsonDecode(utf8.decode(envelope)) as Map<String, Object?>;
  final dir = Directory.systemTemp.createTempSync('steadyish_openssl');
  try {
    String write(String name, List<int> bytes) =>
        (File('${dir.path}/$name')..writeAsBytesSync(bytes)).path;
    // The fixed start of every Ed25519 public key in DER form (RFC 8410).
    const prefix = [48, 42, 48, 5, 6, 3, 43, 101, 112, 3, 33, 0];
    final result = Process.runSync('openssl', [
      'pkeyutl', '-verify', '-pubin', '-keyform', 'DER', //
      '-inkey', write('key.der', [...prefix, ...publicKey]),
      '-rawin', '-in',
      write('payload', base64Decode(json['payload']! as String)),
      '-sigfile',
      write('signature', base64Decode(json['signature']! as String)),
    ]);
    return result.exitCode == 0;
  } finally {
    dir.deleteSync(recursive: true);
  }
}
