import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steadyish_flutter/src/generated/design_tokens.g.dart';

import 'support/eye_comparator.dart';
import 'support/repo.dart';

/// Loads the real typefaces before any test runs. Without them Flutter measures
/// every word with a square for each letter, and no layout test means anything.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final (face, path) in [
    (TypeFaces.display, 'display/Besley-Display.ttf'),
    (TypeFaces.body, 'body/AtkinsonHyperlegibleNext.ttf'),
    (TypeFaces.mono, 'mono/AtkinsonHyperlegibleMono.ttf'),
  ]) {
    final bytes = File('${repoRoot.path}/assets/fonts/$path').readAsBytesSync();
    final loader = FontLoader(face.family)
      ..addFont(Future.value(ByteData.sublistView(bytes)));
    await loader.load();
  }
  final files = goldenFileComparator as LocalFileComparator;
  goldenFileComparator = EyeComparator(files.basedir.resolve('any_test.dart'));
  await testMain();
}
