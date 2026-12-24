import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:steadyish_core/steadyish_core.dart';

/// A take that cannot be used.
final class AudioProblem implements Exception {
  /// Creates the error.
  const AudioProblem(this.reason);

  /// Short reason that is safe to print.
  final String reason;

  @override
  String toString() => 'Audio problem: $reason';
}

/// A finished clip.
final class EncodedClip {
  /// Creates a clip.
  const EncodedClip({
    required this.bytes,
    required this.sha256,
    required this.durationSeconds,
  });

  /// The whole `.m4a` file.
  final Uint8List bytes;

  /// Its digest.
  final String sha256;

  /// Its length, rounded to whole seconds.
  final int durationSeconds;
}

/// Turns a raw take into a small, even, fast-starting `.m4a` file.
final class FfmpegEncoder {
  /// Creates an encoder with the limits in [voice].
  FfmpegEncoder(
    VoiceRole voice, {
    int? maxSeconds,
    this.ffmpeg = 'ffmpeg',
    this.ffprobe = 'ffprobe',
  }) : _maxSeconds = maxSeconds ?? voice.maxClipSeconds,
       _maxBytes = voice.maxClipBytes;

  /// Name or path of ffmpeg.
  final String ffmpeg;

  /// Name or path of ffprobe.
  final String ffprobe;

  final int _maxSeconds;
  final int _maxBytes;

  /// Usual bit rate.
  static const kilobits = 64;

  /// Settings from the plan: -16 LUFS, mono, 48 kHz, 64 kbit/s AAC, index
  /// first. Tags are dropped, so the same take always gives the same file.
  static List<String> settings({int kilobits = kilobits}) => [
    '-af', 'loudnorm=I=-16:TP=-1.5:LRA=11', //
    '-ac', '1', '-ar', '48000', '-c:a', 'aac', '-b:a', '${kilobits}k',
    '-map_metadata', '-1', '-fflags', '+bitexact', '-flags:a', '+bitexact',
    '-movflags', '+faststart',
  ];

  /// Encodes [wav] and checks the result.
  ///
  /// At 64 kbit/s the size limit comes after about three minutes. A longer
  /// take has already been paid for, so it gets a slightly lower rate instead
  /// of a trip to the bin.
  Future<EncodedClip> encode(Uint8List wav) async {
    final dir = await Directory.systemTemp.createTemp('steadyish_audio');
    try {
      final raw = File('${dir.path}/raw.wav');
      final out = File('${dir.path}/out.m4a');
      await raw.writeAsBytes(wav);
      Future<void> encodeAt(int kilobits) => _run(ffmpeg, [
        '-nostdin', '-hide_banner', '-loglevel', 'error', '-y', //
        '-i', raw.path, ...settings(kilobits: kilobits), out.path,
      ]);
      await encodeAt(kilobits);
      final seconds = await _seconds(out.path);
      if (seconds > _maxSeconds) throw AudioProblem('$seconds seconds long');
      if (await out.length() > _maxBytes) {
        await encodeAt(_maxBytes * 8 * 95 ~/ (seconds * 100 * 1000));
      }
      final bytes = await out.readAsBytes();
      if (bytes.length > _maxBytes) {
        throw AudioProblem('${bytes.length} bytes');
      }
      return EncodedClip(
        bytes: bytes,
        sha256: AudioDigest.sha256Hex(bytes),
        durationSeconds: seconds,
      );
    } finally {
      await dir.delete(recursive: true);
    }
  }

  Future<int> _seconds(String path) async {
    final json = jsonDecode(
      await _run(ffprobe, [
        '-v', 'error', '-of', 'json', path, //
        '-show_entries', 'format=duration:stream=codec_name,sample_rate',
      ]),
    );
    if (json case {
      'streams': [{'codec_name': 'aac', 'sample_rate': '48000'}],
      'format': {'duration': final String duration},
    }) {
      return double.parse(duration).round();
    }
    throw const AudioProblem('the file is not what we asked for');
  }

  Future<String> _run(String program, List<String> arguments) async {
    final ProcessResult result;
    try {
      result = await Process.run(program, arguments);
    } on ProcessException {
      throw AudioProblem('could not start $program. Install ffmpeg first.');
    }
    if (result.exitCode != 0) {
      throw AudioProblem('$program stopped with code ${result.exitCode}');
    }
    return result.stdout as String;
  }
}

/// Whether a take of [seconds] can hold every word of [transcript].
///
/// A calm voice speaks 100 to 200 words a minute and rests up to four seconds
/// between paragraphs. A take outside that range was cut off or padded, so
/// its transcript would lie.
bool readingFits(String transcript, {required int seconds}) {
  final words = TextMetrics.wordCount(transcript);
  final breaks = '\n\n'.allMatches(transcript.trim()).length;
  return seconds >= words * 60 / 200 &&
      seconds <= words * 60 / 100 + breaks * 4;
}
