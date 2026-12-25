import 'dart:convert';
import 'dart:typed_data';

/// What a PNG says about itself.
final class PngFacts {
  PngFacts._(this.width, this.height, this.bits, this.colorType, this.notes);

  /// Reads the header and the text notes of [bytes].
  factory PngFacts.read(Uint8List bytes) {
    final data = ByteData.sublistView(bytes);
    final notes = <String, String>{};
    for (var at = 8; at < bytes.length;) {
      final length = data.getUint32(at);
      if (latin1.decode(bytes.sublist(at + 4, at + 8)) == 'tEXt') {
        final body = bytes.sublist(at + 8, at + 8 + length);
        final end = body.indexOf(0);
        notes[latin1.decode(body.sublist(0, end))] = latin1.decode(
          body.sublist(end + 1),
        );
      }
      at += length + 12;
    }
    return PngFacts._(
      data.getUint32(16),
      data.getUint32(20),
      data.getUint8(24),
      data.getUint8(25),
      notes,
    );
  }

  /// Pixels across.
  final int width;

  /// Pixels down.
  final int height;

  /// Bits per channel.
  final int bits;

  /// 2 is red, green and blue without transparency.
  final int colorType;

  /// The text notes by name.
  final Map<String, String> notes;
}
