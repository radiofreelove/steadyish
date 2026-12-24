import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:steadyish_core/steadyish_core.dart';
import 'package:steadyish_engine/steadyish_engine.dart';
import 'package:test/test.dart';

import 'support/fake_cloud.dart';
import 'support/wav.dart';

/// These tests run the real ffmpeg and ffprobe.
void main() {
  final encoder = FfmpegEncoder(repo.models.voice);

  test('turns a raw take into the file the app expects', () async {
    final clip = await encoder.encode(hum(seconds: 12, volume: 0.02));
    expect(clip.durationSeconds, 12);
    expect(clip.sha256, AudioDigest.sha256Hex(clip.bytes));
    expect(clip.bytes.length, lessThan(200000));

    final dir = Directory.systemTemp.createTempSync('steadyish_test');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/clip.m4a')..writeAsBytesSync(clip.bytes);

    final probe = Process.runSync('ffprobe', [
      '-v',
      'error',
      '-show_streams',
      '-show_format',
      '-of',
      'json',
      file.path, //
    ]);
    final info = jsonDecode(probe.stdout as String) as Map<String, Object?>;
    final stream = (info['streams']! as List<Object?>).single! as Map;
    expect(
      (stream['codec_name'], stream['sample_rate'], stream['channels']),
      ('aac', '48000', 1),
    );

    // The index comes before the sound, so playback starts at once.
    final head = latin1.decode(clip.bytes);
    expect(head.indexOf('moov'), lessThan(head.indexOf('mdat')));

    final meter = Process.runSync('ffmpeg', [
      '-hide_banner', '-nostats', '-i', file.path, //
      '-af', 'ebur128', '-f', 'null', '-',
    ]);
    final loudness = RegExp(r'I:\s+(-[\d.]+) LUFS')
        .allMatches(meter.stderr as String)
        .last[1]!;
    expect(double.parse(loudness), closeTo(-16, 1.5));
  });

  test('the same take always gives the same file', () async {
    final take = hum(seconds: 2);
    final one = await encoder.encode(take);
    expect((await encoder.encode(take)).sha256, one.sha256);
  });

  test('refuses noise that is not a sound file', () async {
    await expectLater(
      encoder.encode(Uint8List.fromList(List.filled(4000, 7))),
      throwsA(isA<AudioProblem>()),
    );
  });

  test('refuses a clip past the length limit', () async {
    final short = FfmpegEncoder(repo.models.voice, maxSeconds: 3);
    await expectLater(
      short.encode(hum(seconds: 5)),
      throwsA(isA<AudioProblem>()),
    );
  });

  test('makes a long paid take fit instead of throwing it away', () async {
    final limit = repo.models.voice.maxClipBytes;
    final clip = await encoder.encode(hum(seconds: 260));
    expect(clip.bytes.length, lessThanOrEqualTo(limit));
    expect(clip.bytes.length, greaterThan(limit * 0.8), reason: 'no waste');
    expect(clip.durationSeconds, 260);
  });

  test('says so plainly when ffmpeg is missing', () async {
    final none = FfmpegEncoder(repo.models.voice, ffmpeg: 'no-such-program');
    await expectLater(
      none.encode(hum(seconds: 1)),
      throwsA(
        isA<AudioProblem>().having((e) => '$e', 'text', contains('ffmpeg')),
      ),
    );
  });

  group('a take must be as long as its words', () {
    final words = List.filled(200, 'word').join(' ');

    test('because a cut-off reading is not a verbatim transcript', () {
      expect(readingFits(words, seconds: 80), isTrue);
      expect(readingFits(words, seconds: 120), isTrue);
      expect(readingFits(words, seconds: 30), isFalse);
      expect(readingFits(words, seconds: 250), isFalse);
    });

    test('and every reset expects a length inside that window', () {
      for (final reset in repo.seed.resets) {
        expect(
          readingFits(reset.transcript, seconds: reset.durationSeconds),
          isTrue,
          reason: '${reset.id} at ${reset.durationSeconds} seconds',
        );
      }
    });
  });
}
