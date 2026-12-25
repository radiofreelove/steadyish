import 'package:jaspr/dom.dart';
import 'package:jaspr/server.dart';

import '../markup.dart';

/// A text to send. The blanks stand out, and one click selects all of it.
final class Message extends StatelessComponent {
  /// Creates a message.
  const Message(this.body);

  /// What it says, with blanks such as `[Name]`.
  final String body;

  static final _blank = RegExp(r'\[\w+\]');

  @override
  Component build(BuildContext context) {
    final parts = <Component>[];
    var at = 0;
    for (final match in _blank.allMatches(body)) {
      parts
        ..add(t(body.substring(at, match.start)))
        ..add(span([t(match[0]!)], classes: 'blank'));
      at = match.end;
    }
    // The span keeps line breaks of the source out of what somebody copies.
    return p(
      [
        span([...parts, t(body.substring(at))], classes: 'message'),
      ],
      attributes: const {'data-quoted': ''},
    );
  }
}
