import 'dart:math';
import 'dart:typed_data';

/// A WAV file like the ones the voice model returns: 24 kHz, mono, 16-bit.
///
/// It hums in bursts, the way a voice does, so loudness can be measured.
Uint8List hum({required int seconds, double volume = 0.1}) {
  const rate = 24000;
  final samples = seconds * rate;
  final out = BytesBuilder()
    ..add('RIFF'.codeUnits)
    ..add(_le32(36 + samples * 2))
    ..add('WAVEfmt '.codeUnits)
    ..add([16, 0, 0, 0, 1, 0, 1, 0])
    ..add(_le32(rate))
    ..add(_le32(rate * 2))
    ..add([2, 0, 16, 0])
    ..add('data'.codeUnits)
    ..add(_le32(samples * 2));
  // Every tone below repeats after exactly one second.
  final second = ByteData(rate * 2);
  for (var i = 0; i < rate; i++) {
    final t = i / rate;
    final voice = sin(2 * pi * 140 * t) + 0.5 * sin(2 * pi * 420 * t);
    final burst = 0.55 + 0.45 * sin(2 * pi * 3 * t);
    second.setInt16(
      i * 2,
      (voice * burst * volume * 20000).round(),
      Endian.little,
    );
  }
  for (var i = 0; i < seconds; i++) {
    out.add(second.buffer.asUint8List());
  }
  return out.takeBytes();
}

List<int> _le32(int v) => [
  v & 255,
  (v >> 8) & 255,
  (v >> 16) & 255,
  (v >> 24) & 255,
];
