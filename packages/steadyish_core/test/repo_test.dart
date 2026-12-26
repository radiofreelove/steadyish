import 'dart:io';

import 'package:steadyish_core/repo.dart';
import 'package:test/test.dart';

void main() {
  group('findRepositoryRoot', () {
    final root = findRepositoryRoot();

    test('finds the repository root from the root directory itself', () {
      final found = findRepositoryRoot(root);
      expect(found.path, root.path);
      expect(File('${found.path}/config/site.json').existsSync(), isTrue);
    });

    test('finds the repository root from a nested subdirectory', () {
      final nested = Directory(
        '${root.path}/packages/steadyish_core/lib/src/config',
      );
      expect(nested.existsSync(), isTrue);
      expect(findRepositoryRoot(nested).path, root.path);
    });

    test('throws StateError from a directory outside the repository', () {
      final outside = Directory.systemTemp.createTempSync(
        'steadyish_outside_repo_',
      );
      addTearDown(() => outside.deleteSync(recursive: true));

      expect(() => findRepositoryRoot(outside), throwsA(isA<StateError>()));
    });
  });
}
