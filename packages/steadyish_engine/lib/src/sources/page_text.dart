import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

const _blocks = {
  'address', 'article', 'aside', 'blockquote', 'br', 'button', 'dd', 'div', //
  'dl', 'dt', 'fieldset', 'figcaption', 'figure', 'footer', 'form', 'h1',
  'h2', 'h3', 'h4', 'h5', 'h6', 'header', 'hr', 'li', 'main', 'nav', 'ol',
  'option', 'p', 'pre', 'section', 'table', 'td', 'th', 'tr', 'ul',
};
const _unseen = {'script', 'style', 'noscript', 'template', 'svg', 'head'};
const _furniture = {'nav', 'footer', 'aside', 'form', 'header'};

/// Text from a feed or an abstract, without markup or odd characters.
///
/// Quotes, dashes and spaces come out plain, so an auditor's quote can match
/// the source letter for letter.
String cleanText(String markup) => _plain(_textOf(html.parseFragment(markup)));

/// Everything a visitor could read on a page.
String pageText(String markup) => _plain(_textOf(html.parse(markup)));

/// The story on a page, without menus and footers.
String articleText(String markup) {
  final page = html.parse(markup);
  final story =
      page.querySelector('article') ??
      page.querySelector('main') ??
      page.querySelector('[role=main]') ??
      page.body;
  return story == null ? '' : _plain(_textOf(story, skip: _furniture));
}

String _textOf(Node root, {Set<String> skip = const {}}) {
  final out = StringBuffer();
  final stack = <Object>[for (final node in root.nodes.reversed) node];
  while (stack.isNotEmpty) {
    final item = stack.removeLast();
    if (item is String) {
      out.write(item);
    } else if (item is Text) {
      out.write(item.text);
    } else if (item is Element) {
      final name = item.localName;
      if (_unseen.contains(name) || skip.contains(name) || _hidden(item)) {
        continue;
      }
      final block = _blocks.contains(name);
      if (block) stack.add(' ');
      for (var i = item.nodes.length - 1; i >= 0; i--) {
        stack.add(item.nodes[i]);
      }
      if (block) out.write(' ');
    } else if (item is Node) {
      for (var i = item.nodes.length - 1; i >= 0; i--) {
        stack.add(item.nodes[i]);
      }
    }
  }
  return out.toString();
}

bool _hidden(Element e) =>
    e.attributes.containsKey('hidden') ||
    e.attributes['aria-hidden'] == 'true' ||
    RegExp(r'display\s*:\s*none').hasMatch(e.attributes['style'] ?? '');

String _plain(String text) => text
    .replaceAll(RegExp('[\u201c\u201d\u201e\u201f\u2033]'), '"')
    .replaceAll(RegExp('[\u2018\u2019\u201a\u201b\u2032]'), "'")
    .replaceAll(RegExp('[\u2010-\u2015\u2212]'), '-')
    .replaceAll('\u2026', '...')
    .replaceAll(RegExp('[\u200b-\u200f\u2060\ufeff\u00ad]'), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();
