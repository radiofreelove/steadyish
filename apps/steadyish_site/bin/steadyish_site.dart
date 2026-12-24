import 'dart:io';

import 'package:steadyish_site/steadyish_site.dart';

/// `dart run steadyish_site [--edition PATH] [--out build/site]`
Future<void> main(List<String> arguments) async {
  exitCode = await runSiteCommand(
    arguments,
    out: stdout.writeln,
    err: stderr.writeln,
  );
}
