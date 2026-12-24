import 'package:jaspr/dom.dart';
import 'package:jaspr/server.dart';
import 'package:steadyish_core/steadyish_core.dart';

import '../markup.dart';

/// The small spirit level beside the name.
final class LevelMark extends StatelessComponent {
  /// Creates the mark.
  const LevelMark();

  @override
  Component build(BuildContext context) => const RawText(
    '<svg class="mark" aria-hidden="true" viewBox="0 0 44 24">'
    '<rect class="mark-vial" x="1.5" y="1.5" width="41" height="21" rx="4"/>'
    '<path class="mark-lines" d="M15 2v20M29 2v20"/>'
    '<rect class="mark-bubble" x="18" y="5" width="13" height="9" rx="4.5"/>'
    '</svg>',
  );
}

/// Where a program stands, as an icon and words.
final class StatusPill extends StatelessComponent {
  /// Creates a pill for [status].
  const StatusPill(this.status);

  /// The status.
  final LiveStatus status;

  static const _shapes = {
    LiveStatus.open: '<path d="M3 8.5l3.4 3.4L13 4.6"/>',
    LiveStatus.waitlistOrSeasonal:
        '<circle cx="8" cy="8" r="5.6"/><path d="M8 4.8V8l2.3 1.6"/>',
    LiveStatus.paused: '<path d="M5.6 3.4v9.2M10.4 3.4v9.2"/>',
    LiveStatus.verifyOnSite:
        '<circle cx="7" cy="7" r="4.4"/><path d="M10.4 10.4l3.2 3.2"/>',
  };

  @override
  Component build(BuildContext context) => span([
    RawText(
      '<svg class="status-icon" aria-hidden="true" viewBox="0 0 16 16">'
      '${_shapes[status]}</svg>',
    ),
    t(status.label),
  ], classes: 'status status-${status.wire.split('_').first}');
}
