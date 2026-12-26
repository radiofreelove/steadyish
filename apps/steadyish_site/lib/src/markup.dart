import 'package:jaspr/dom.dart';
import 'package:jaspr/server.dart';

/// Plain text.
Component t(String text) => Component.text(text);

final _link = RegExp(r'\[([^\]]+)\]\(([^)\s]+)\)');

/// Text in which `[label](address)` becomes a link.
List<Component> rich(String text) {
  final out = <Component>[];
  var at = 0;
  for (final match in _link.allMatches(text)) {
    if (match.start > at) out.add(t(text.substring(at, match.start)));
    out.add(a([t(match[1]!)], href: match[2]!));
    at = match.end;
  }
  if (at < text.length) out.add(t(text.substring(at)));
  return out;
}

/// One paragraph, links included.
Component para(String text, {String? classes}) =>
    p(rich(text), classes: classes);

/// The inside of a plain page.
List<Component> wall(List<Component> children) => [
  div(children, classes: 'wall sheet'),
];

/// One part of a plain page: the heading on the left, the rest beside it.
Component part(
  String heading,
  List<Component> children, {
  String? id,
  String classes = '',
}) => section(
  [
    h2([t(heading)]),
    div(children, classes: 'part-body'),
  ],
  id: id,
  classes: 'part $classes'.trimRight(),
);

/// A list of plain lines, links included.
Component lines(List<String> items, {String classes = 'lines'}) =>
    ul([for (final item in items) li(rich(item))], classes: classes);

/// A radio button and its label. Only the label shows.
List<Component> choice(
  String group,
  String id, {
  required List<Component> words,
  bool isChosen = false,
  String classes = '',
  String? describedBy,
  Map<String, String> attributes = const {},
}) => [
  Component.element(
    tag: 'input',
    id: id,
    classes: 'unseen $classes'.trimRight(),
    attributes: {
      'type': 'radio',
      'name': group,
      if (isChosen) 'checked': '',
      'aria-describedby': ?describedBy,
      ...attributes,
    },
  ),
  label(words, htmlFor: id),
];

/// A radio group with a `<legend>` and a visually hidden note explaining what
/// changes when an option is chosen.
Component choiceGroup({
  required List<Component> label,
  required String noteId,
  required String note,
  required List<Component> children,
  String classes = 'choices',
  bool hideLegend = true,
}) => fieldset(
  [
    legend(label, classes: hideLegend ? 'unseen' : null),
    p([t(note)], id: noteId, classes: 'unseen'),
    ...children,
  ],
  classes: classes,
  attributes: {'aria-describedby': noteId},
);

/// A hidden machine-readable value.
Component property(String name, String content) => Component.element(
  tag: 'meta',
  attributes: {'itemprop': name, 'content': content},
);

/// Marks a scope as a schema.org [type].
Map<String, String> scope(String type, {String? property}) => {
  'itemscope': '',
  'itemtype': 'https://schema.org/$type',
  'itemprop': ?property,
};

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];

/// `January 20, 2027`.
String longDate(DateTime day) {
  final utc = day.toUtc();
  return '${_months[utc.month - 1]} ${utc.day}, ${utc.year}';
}

/// A `time` element for [day].
Component timeOf(DateTime day) => Component.element(
  tag: 'time',
  attributes: {'datetime': day.toUtc().toIso8601String().substring(0, 10)},
  children: [t(longDate(day))],
);
