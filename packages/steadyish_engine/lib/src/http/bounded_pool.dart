import 'dart:math';

/// Runs [run] over [items] with at most [maxConcurrent] calls in flight.
///
/// Results stay in the same order as [items]. On the first unhandled error,
/// workers stop scheduling new items, wait for in-flight work to finish, and
/// rethrow that first error with its original stack trace.
Future<List<R>> mapBounded<T, R>(
  List<T> items,
  Future<R> Function(T item) run, {
  required int maxConcurrent,
}) async {
  if (maxConcurrent < 1) {
    throw ArgumentError.value(
      maxConcurrent,
      'maxConcurrent',
      'must be at least 1',
    );
  }
  if (items.isEmpty) return const [];

  final results = List<R?>.filled(items.length, null);
  var next = 0;
  Object? firstError;
  StackTrace? firstStack;
  final workerCount = min(maxConcurrent, items.length);

  Future<void> worker() async {
    while (firstError == null && next < items.length) {
      final index = next++;
      try {
        results[index] = await run(items[index]);
      } catch (error, stack) {
        if (firstError == null) {
          firstError = error;
          firstStack = stack;
        }
        return;
      }
    }
  }

  await Future.wait([for (var i = 0; i < workerCount; i++) worker()]);
  if (firstError != null) {
    Error.throwWithStackTrace(firstError!, firstStack!);
  }
  return [for (final result in results) result as R];
}

/// Runs [run] over [items] with at most [maxConcurrent] calls in flight.
///
/// On the first unhandled error, workers stop scheduling new items, wait for
/// in-flight work to finish, and rethrow that first error with its original
/// stack trace.
Future<void> forEachBounded<T>(
  List<T> items,
  Future<void> Function(T item) run, {
  required int maxConcurrent,
}) async {
  await mapBounded<T, void>(items, run, maxConcurrent: maxConcurrent);
}
