import 'dart:math' as math;

import 'package:jaspr/dom.dart';
import 'package:jaspr/server.dart';

import '../markup.dart';

/// A text to send. Focus or click it to select and copy all of it.
final class Message extends StatelessComponent {
  /// Creates a message, optionally labelled by the heading with [labelledBy].
  const Message(this.body, {this.labelledBy});

  /// What it says, with blanks such as `[Name]`.
  final String body;

  /// The `id` of the heading that names this message for assistive tech.
  final String? labelledBy;

  static int _rows(String text) => math.max(2, (text.length / 30).ceil());

  @override
  Component build(BuildContext context) => p(
    [
      Component.element(
        tag: 'textarea',
        classes: 'message',
        attributes: {
          'readonly': '',
          'rows': '${_rows(body)}',
          'aria-labelledby': ?labelledBy,
        },
        children: [t(body)],
      ),
    ],
    attributes: const {'data-quoted': ''},
  );
}
