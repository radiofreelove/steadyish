import 'dart:async';
import 'dart:math';

import 'package:steadyish_engine/steadyish_engine.dart';
import 'package:test/test.dart';

void main() {
  group('mapBounded', () {
    test('preserves input order while bounding concurrency', () async {
      var inFlight = 0;
      var maxInFlight = 0;
      final items = List.generate(10, (i) => i);

      final results = await mapBounded<int, int>(items, (item) async {
        inFlight++;
        maxInFlight = max(maxInFlight, inFlight);
        // Finish later items faster to verify output order matches input.
        await Future<void>.delayed(Duration(milliseconds: (10 - item) * 5));
        inFlight--;
        return item * 10;
      }, maxConcurrent: 3);

      expect(results, [0, 10, 20, 30, 40, 50, 60, 70, 80, 90]);
      expect(maxInFlight, 3);
    });

    test('handles empty input and validates maxConcurrent', () async {
      expect(
        await mapBounded<int, int>(const [], (x) async => x, maxConcurrent: 4),
        isEmpty,
      );
      await expectLater(
        mapBounded<int, int>([1], (x) async => x, maxConcurrent: 0),
        throwsArgumentError,
      );
    });

    test('stops scheduling new items on the first unhandled error', () async {
      final started = <int>[];

      await expectLater(
        mapBounded<int, int>([0, 1, 2, 3, 4, 5], (item) async {
          started.add(item);
          if (item == 0) {
            await Future<void>.delayed(const Duration(milliseconds: 30));
            return item;
          }
          if (item == 1) {
            throw StateError('boom-$item');
          }
          return item;
        }, maxConcurrent: 2),
        throwsA(
          isA<StateError>().having((e) => e.message, 'message', 'boom-1'),
        ),
      );

      expect(started, [0, 1]);
    });
  });

  group('forEachBounded', () {
    test('runs all items up to cap and propagates first error', () async {
      final visited = <int>{};
      await forEachBounded<int>([1, 2, 3, 4, 5], (item) async {
        await Future<void>.delayed(const Duration(milliseconds: 5));
        visited.add(item);
      }, maxConcurrent: 2);
      expect(visited, {1, 2, 3, 4, 5});

      await expectLater(
        forEachBounded<int>([1, 2, 3], (item) async {
          if (item == 2) throw const FormatException('bad');
        }, maxConcurrent: 2),
        throwsFormatException,
      );
    });
  });
}
