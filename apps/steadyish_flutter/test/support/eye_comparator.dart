import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

/// Compares pictures the way an eye would.
///
/// Processors round gradients and the edges of letters a little differently.
/// That is not a change of design, so a small difference in a color does not
/// count, and neither does one pixel in a thousand.
final class EyeComparator extends LocalFileComparator {
  /// Creates a comparator for the pictures beside [testFile].
  EyeComparator(super.testFile);

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final (now, before) = (
      await _pixels(imageBytes),
      await _pixels(Uint8List.fromList(await getGoldenBytes(golden))),
    );
    if (now.length == before.length) {
      var changed = 0;
      for (var i = 0; i < now.length; i += 4) {
        for (var channel = i; channel < i + 4; channel++) {
          if ((now[channel] - before[channel]).abs() > 8) {
            changed++;
            break;
          }
        }
      }
      if (changed <= now.length / 4 / 1000) return true;
    }
    // Writes the pictures and the differences to the folder `failures`.
    return super.compare(imageBytes, golden);
  }

  static Future<Uint8List> _pixels(Uint8List png) async {
    final codec = await ui.instantiateImageCodec(png);
    final frame = await codec.getNextFrame();
    return (await frame.image.toByteData())!.buffer.asUint8List();
  }
}
