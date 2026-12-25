/// Writes the files that CSS, Flutter, Swift and the shared tests consume.
///
/// Only `steadyish_engine codegen` and the tests need this library. Apps
/// import `steadyish_core.dart`.
library;

export 'src/codegen/codegen.dart';
export 'src/codegen/icon_art.dart';
export 'src/codegen/sample_payload.dart';
export 'src/codegen/swift_contract.dart' show swiftString;
export 'src/codegen/wire_models.dart';
