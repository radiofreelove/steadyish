import 'dart:convert';

import 'package:steadyish_core/steadyish_core.dart';

import '../ai/budget_guard.dart';
import '../ai/gemini_voice.dart';
import '../alerts/run_log.dart';
import '../data/d1_client.dart';
import '../data/records.dart';
import '../publish/edition_publisher.dart';
import 'ffmpeg_encoder.dart';

/// Finished clips, and the cap that ended the session early, if any.
typedef Session = ({List<Clip> clips, SpendStop? stop});

/// Records the resets, one careful clip at a time.
final class AudioStudio {
  /// Creates a studio.
  AudioStudio({
    required this._voice,
    required this._speaker,
    required this._encoder,
    required this._log,
  });

  final VoiceRole _voice;
  final GeminiVoice _speaker;
  final FfmpegEncoder _encoder;
  final RunLog _log;

  /// Digest of the words in a transcript.
  static String wordsDigest(String transcript) =>
      AudioDigest.sha256Hex(utf8.encode(transcript));

  /// Resets with no recording of their current words in the current voice.
  List<ResetItem> missing(
    List<ResetItem> resets,
    Iterable<AudioRecord> recorded,
  ) {
    final current = {
      for (final r in recorded)
        if (r.voiceId == _voice.voiceId) r.resetId: r.transcriptSha256,
    };
    return [
      for (final reset in resets)
        if (current[reset.id] != wordsDigest(reset.transcript)) reset,
    ];
  }

  /// What recording [resets] should cost, in micro-dollars. This counts a
  /// calm reading pace. The guard sets aside more before each call.
  static int estimate(List<ResetItem> resets) => resets.fold(0, (sum, reset) {
    final words = TextMetrics.wordCount(reset.transcript);
    final breaks = '\n\n'.allMatches(reset.transcript).length;
    final seconds = (words * 60 / 140 + breaks * 2).ceil();
    return sum +
        TtsCost.microUsd(
          inputTextTokens: words * 2,
          audioOutputTokens: TtsCost.audioTokensForSeconds(seconds),
        );
  });

  /// Records [resets] until the work or the money runs out.
  ///
  /// Finished clips always come back, even when a later one fails.
  Future<Session> record(List<ResetItem> resets) async {
    final clips = <Clip>[];
    SpendStop? stop;
    final breaker = CircuitBreaker();
    for (final reset in resets) {
      try {
        final take = await breaker.run(
          () => _speaker.speak(_voice, transcript: reset.transcript),
        );
        final clip = await _encoder.encode(take);
        final record = AudioRecord(
          resetId: reset.id,
          sha256: clip.sha256,
          bytes: clip.bytes.length,
          durationSeconds: clip.durationSeconds,
          voiceId: _voice.voiceId,
          transcriptSha256: wordsDigest(reset.transcript),
        );
        final findings = AssemblyRules.checkAudio(
          fileName: record.fileName,
          sha256: record.sha256,
          bytes: record.bytes,
          durationSeconds: record.durationSeconds,
          transcript: reset.transcript,
        );
        final fits = readingFits(
          reset.transcript,
          seconds: clip.durationSeconds,
        );
        if (findings.isNotEmpty || !fits) {
          _log.event('take_rejected', {
            'id': reset.id,
            'reason': fits ? RuleId.audioSpecInvalid.name : 'pace',
          });
          continue;
        }
        clips.add((record: record, bytes: clip.bytes));
        _log.event('recorded', {
          'id': reset.id,
          'seconds': record.durationSeconds,
          'bytes': record.bytes,
        });
      } on SpendRefused catch (refused) {
        stop = refused.stop;
        _log.event('recording_stopped', {'reason': refused.stop});
        break;
      } on D1Unavailable {
        _log.event('recording_stopped', {'reason': 'database'});
        break;
      } on StageAborted {
        _log.event('recording_stopped', {'reason': 'repeated_failures'});
        break;
      } on AiProblem {
        _log.event('take_failed', {'id': reset.id});
      } on AudioProblem {
        _log.event('take_rejected', {'id': reset.id, 'reason': 'encoder'});
      }
    }
    return (clips: clips, stop: stop);
  }
}
