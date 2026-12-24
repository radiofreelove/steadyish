import 'dart:io';

import 'package:steadyish_engine/steadyish_engine.dart';

/// Runs `dart run steadyish_engine <command>`.
Future<void> main(List<String> args) async {
  final world = EngineWorld.real();
  exitCode = await runEngine(args, world);
  if (world.http case final SafeHttpClient http) http.close();
}
