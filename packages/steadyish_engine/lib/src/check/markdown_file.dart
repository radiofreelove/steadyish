/// Something on one line of a file.
typedef Located = ({int line, String text});

/// One Markdown file, read just closely enough to check it.
///
/// Fenced blocks, comments and code spans are not prose and hold no links.
final class MarkdownFile {
  /// Parses [source].
  MarkdownFile(String source) {
    final visible = source.replaceAllMapped(
      RegExp(r'<!--[\s\S]*?-->'),
      (m) => '\n' * '\n'.allMatches(m[0]!).length,
    );
    final seen = <String, int>{};
    final open = StringBuffer();
    var openedAt = 0;
    void close() {
      if (open.isNotEmpty) blocks.add((line: openedAt, text: '$open'));
      open.clear();
    }

    String? fence;
    for (final (index, raw) in visible.split('\n').indexed) {
      final line = index + 1;
      final mark = _fence.firstMatch(raw)?[1];
      if (fence != null) {
        if (mark != null && mark.startsWith(fence)) fence = null;
        continue;
      }
      if (mark != null) {
        close();
        fence = mark;
        continue;
      }
      if (_heading.firstMatch(raw)?[1] case final title?) {
        final slug = _slug(title);
        final count = seen.update(slug, (n) => n + 1, ifAbsent: () => 0);
        anchors.add(count == 0 ? slug : '$slug-$count');
        if (raw.startsWith('# ')) hasTitle = true;
      }
      final text = raw.replaceAll(_code, 'code');
      for (final match in _link.allMatches(text)) {
        links.add((line: line, text: match[1] ?? match[2] ?? match[3]!));
      }
      if (_startsBlock.hasMatch(text)) close();
      final prose = text
          .replaceAllMapped(_shownLink, (m) => m[1]!)
          .replaceAll(_markup, '')
          .trim();
      if (prose.isEmpty) continue;
      if (open.isEmpty) openedAt = line;
      open.write(open.isEmpty ? prose : ' $prose');
    }
    close();
  }

  /// Where each link points.
  final links = <Located>[];

  /// Names that `#fragment` links may use, the way GitHub makes them.
  final anchors = <String>{};

  /// Paragraphs, list items, headings and table rows, without markup.
  final blocks = <Located>[];

  /// True when the file has a first-level heading.
  bool hasTitle = false;

  /// Returns [source] with every link target passed through [change].
  static String rewriteLinks(
    String source,
    String Function(String target, bool isImage) change,
  ) {
    String? fence;
    return source
        .split('\n')
        .map((line) {
          final mark = _fence.firstMatch(line)?[1];
          if (fence != null) {
            if (mark != null && mark.startsWith(fence!)) fence = null;
            return line;
          }
          if (mark != null) {
            fence = mark;
            return line;
          }
          // Code spans are hidden while the links change, then put back.
          final spans = <String>[];
          final hidden = line.replaceAllMapped(_code, (m) {
            spans.add(m[0]!);
            return '\x00';
          });
          var next = 0;
          return hidden
              .replaceAllMapped(
                _target,
                (m) => '${m[1]}${change(m[3]!, m[2] == '!')})',
              )
              .replaceAllMapped('\x00', (_) => spans[next++]);
        })
        .join('\n');
  }

  static final _target = RegExp(r'((!?)\[[^\]]*\]\()([^)\s]+)\)');
  static final _fence = RegExp(r'^\s*(`{3,}|~{3,})');
  static final _heading = RegExp(r'^#{1,6}\s+(.*?)\s*#*$');
  static final _code = RegExp(r'(`+)(?!`).*?(?<!`)\1(?!`)');
  static final _startsBlock = RegExp(r'^\s*(?:$|[-*+]\s|\d+\.\s|#|\||>)');
  static final _link = RegExp(
    r'\]\(<?([^)\s>]+)>?(?:\s+"[^"]*")?\)'
    r'|(?:href|src)="([^"]+)"'
    r'|<(https?://[^>]+)>',
  );
  static final _shownLink = RegExp(r'!?\[([^\]]*)\]\([^)]*\)');
  static final _markup = RegExp(
    r'\[![A-Z]+\]|<[^>]+>|\*\*|^\s*(?:[-*+]|\d+\.)\s+(?:\[[ x]\]\s)?|^\s*[#>]+',
  );

  static String _slug(String title) => title
      .replaceAllMapped(_shownLink, (m) => m[1]!)
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{N}\s_-]', unicode: true), '')
      .replaceAll(' ', '-');
}
