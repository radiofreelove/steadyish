import 'package:steadyish_core/codegen.dart';

/// A complete, valid payload. Tests copy it and change one thing at a time.
Map<String, Object?> sampleEditionJson() => samplePayload();

/// The first map inside the list stored at [key].
Map<String, Object?> firstOf(Map<String, Object?> json, String key) =>
    (json[key]! as List<Object?>).first! as Map<String, Object?>;
