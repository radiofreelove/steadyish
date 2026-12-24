import 'dart:io';
import 'dart:typed_data';

const _blocked4 = [
  ('0.0.0.0', 8),
  ('10.0.0.0', 8),
  ('100.64.0.0', 10),
  ('127.0.0.0', 8),
  ('169.254.0.0', 16),
  ('172.16.0.0', 12),
  ('192.0.0.0', 24),
  ('192.0.2.0', 24),
  ('192.88.99.0', 24),
  ('192.168.0.0', 16),
  ('198.18.0.0', 15),
  ('198.51.100.0', 24),
  ('203.0.113.0', 24),
  ('224.0.0.0', 3),
];

const _blocked6 = [
  ('2001::', 23),
  ('2001:db8::', 32),
  ('2002::', 16),
  ('3fff::', 20),
];

/// Whether [address] is on the open internet.
///
/// The IANA special-purpose registries list everything refused here. For
/// IPv6, only the global range 2000::/3 passes, minus its special blocks, so
/// addresses that wrap a private IPv4 address fail too.
bool isPublicAddress(InternetAddress address) {
  final raw = address.rawAddress;
  if (address.type == InternetAddressType.IPv4) {
    return !_blocked4.any((b) => _inside(raw, b.$1, b.$2));
  }
  return address.type == InternetAddressType.IPv6 &&
      _inside(raw, '2000::', 3) &&
      !_blocked6.any((b) => _inside(raw, b.$1, b.$2));
}

bool _inside(Uint8List address, String network, int bits) {
  final base = InternetAddress(network).rawAddress;
  for (var i = 0; i < bits; i++) {
    final mask = 0x80 >> (i % 8);
    if (address[i ~/ 8] & mask != base[i ~/ 8] & mask) return false;
  }
  return true;
}
