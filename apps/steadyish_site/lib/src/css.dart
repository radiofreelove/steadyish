/// Removes unreferenced custom property declarations from token CSS and
/// minifies the combined site stylesheet without external dependencies.
library;

final _varRef = RegExp(r'var\(\s*(--[a-zA-Z0-9_-]+)');
final _customPropName = RegExp(r'--[a-zA-Z0-9_-]+');
final _zoneSelector = RegExp(r'^\.([a-z0-9-]+)(?:\b|,|\s|$)');

/// Returns [tokenCss] with any custom property declarations removed unless they
/// are referenced via `var(--...)` in [consumerStylesheets] or transitively
/// through other kept declarations in [tokenCss].
///
/// When [zones] is provided, paint-zone rule blocks (such as `.house` or
/// `.resets`) whose zone name is not in [zones] are removed.
///
/// Set [includeFontFace] or [includeRootNonCustom] to false to omit
/// `@font-face` blocks or non-custom `:root` declarations (such as
/// `color-scheme`) when generating a secondary stylesheet. Any custom property
/// listed in [excludeRootProps] is omitted from `:root` blocks.
String pruneTokenCss(
  String tokenCss,
  Iterable<String> consumerStylesheets, {
  Set<String>? zones,
  bool includeFontFace = true,
  bool includeRootNonCustom = true,
  Set<String> excludeRootProps = const {},
}) {
  final used = <String>{
    for (final css in consumerStylesheets) ..._referencedVars(css),
  };

  final declarations = _scanCustomPropertyDeclarations(tokenCss);
  if (declarations.isNotEmpty) {
    // Resolve transitive var(--...) dependencies inside tokenCss.
    final deps = <String, Set<String>>{};
    for (final decl in declarations) {
      final refs = _referencedVars(decl.value);
      if (refs.isNotEmpty) {
        deps.putIfAbsent(decl.name, () => <String>{}).addAll(refs);
      }
    }
    final queue = used.toList();
    while (queue.isNotEmpty) {
      final current = queue.removeLast();
      final next = deps[current];
      if (next == null) continue;
      for (final dep in next) {
        if (used.add(dep)) {
          queue.add(dep);
        }
      }
    }
  }

  return _filterTokenBlocks(
    tokenCss,
    used: used,
    zones: zones,
    includeFontFace: includeFontFace,
    includeRootNonCustom: includeRootNonCustom,
    excludeRootProps: excludeRootProps,
  );
}

/// Returns all custom property names declared inside `:root` blocks of [css].
Set<String> rootCustomProperties(String css) {
  final names = <String>{};
  void walk(String block) {
    for (final rule in _parseTopLevelBlocks(block)) {
      final header = rule.header.trim();
      if (header.startsWith('@font-face')) continue;
      if (header.startsWith('@')) {
        walk(rule.body);
      } else if (header == ':root') {
        for (final decl in _scanCustomPropertyDeclarations('{${rule.body}}')) {
          names.add(decl.name);
        }
      }
    }
  }

  walk(css);
  return names;
}

String _filterTokenBlocks(
  String css, {
  required Set<String> used,
  required Set<String>? zones,
  required bool includeFontFace,
  required bool includeRootNonCustom,
  required Set<String> excludeRootProps,
}) {
  final out = StringBuffer();
  for (final block in _parseTopLevelBlocks(css)) {
    final header = block.header.trim();
    if (header.startsWith('@font-face')) {
      if (includeFontFace) {
        out.writeln('${block.header}{${block.body}}');
      }
      continue;
    }
    if (header.startsWith('@')) {
      final inner = _filterTokenBlocks(
        block.body,
        used: used,
        zones: zones,
        includeFontFace: includeFontFace,
        includeRootNonCustom: includeRootNonCustom,
        excludeRootProps: excludeRootProps,
      );
      if (inner.trim().isNotEmpty) {
        out.writeln('${block.header}{\n$inner}');
      }
      continue;
    }
    if (zones != null) {
      final match = _zoneSelector.firstMatch(header);
      if (match != null && !zones.contains(match.group(1))) {
        continue;
      }
    }
    final isRoot = header == ':root';
    final body = _filterRuleDeclarations(
      block.body,
      used: used,
      isRoot: isRoot,
      includeRootNonCustom: includeRootNonCustom,
      excludeRootProps: excludeRootProps,
    );
    if (body.trim().isEmpty) continue;
    out.writeln('${block.header}{$body}');
  }
  return '$out';
}

String _filterRuleDeclarations(
  String body, {
  required Set<String> used,
  required bool isRoot,
  required bool includeRootNonCustom,
  required Set<String> excludeRootProps,
}) {
  // Wrap in braces so _scanCustomPropertyDeclarations recognizes the first
  // declaration inside the rule body.
  final wrapped = '{$body}';
  final declarations = _scanCustomPropertyDeclarations(wrapped);
  final out = StringBuffer();
  var cursor = 1;
  for (final decl in declarations) {
    final before = wrapped.substring(cursor, decl.start);
    if (!isRoot || includeRootNonCustom) {
      out.write(before);
    }
    final keep =
        used.contains(decl.name) &&
        (!isRoot || !excludeRootProps.contains(decl.name));
    if (keep) {
      out.write(wrapped.substring(decl.start, decl.end));
    }
    cursor = decl.end;
  }
  final tail = wrapped.substring(cursor, wrapped.length - 1);
  if (!isRoot || includeRootNonCustom) {
    out.write(tail);
  }
  return _stripComments('$out');
}

final class _CssBlock {
  const _CssBlock(this.header, this.body);
  final String header;
  final String body;
}

List<_CssBlock> _parseTopLevelBlocks(String css) {
  final blocks = <_CssBlock>[];
  final len = css.length;
  var i = 0;
  var headerStart = 0;

  while (i < len) {
    final ch = css[i];
    if (ch == '/' && i + 1 < len && css[i + 1] == '*') {
      final end = css.indexOf('*/', i + 2);
      i = end < 0 ? len : end + 2;
      continue;
    }
    if (ch == '"' || ch == "'") {
      i = _scanStringEnd(css, i);
      continue;
    }
    if (ch == '{') {
      final header = _stripComments(css.substring(headerStart, i)).trim();
      final bodyStart = i + 1;
      var depth = 1;
      i = bodyStart;
      while (i < len && depth > 0) {
        final c = css[i];
        if (c == '/' && i + 1 < len && css[i + 1] == '*') {
          final end = css.indexOf('*/', i + 2);
          i = end < 0 ? len : end + 2;
          continue;
        }
        if (c == '"' || c == "'") {
          i = _scanStringEnd(css, i);
          continue;
        }
        if (c == '{') {
          depth++;
        } else if (c == '}') {
          depth--;
        }
        i++;
      }
      final bodyEnd = depth == 0 ? i - 1 : len;
      blocks.add(_CssBlock(header, css.substring(bodyStart, bodyEnd)));
      headerStart = i;
      continue;
    }
    i++;
  }
  return blocks;
}

/// Minifies [css] by removing comment blocks and redundant whitespace while
/// preserving string literals, `url(...)`, `calc(...)` and math operator
/// spacing, `@supports`, `@media`, and descendant selectors.
String minifyCss(String css) {
  final out = StringBuffer();
  final len = css.length;
  var i = 0;
  var parenDepth = 0;
  var inDeclarationValue = false;
  var pendingSpace = false;
  var lastEmitted = '';

  void emit(String text) {
    if (text.isEmpty) return;
    out.write(text);
    lastEmitted = text[text.length - 1];
  }

  void flushSpaceIfNeeded(String nextChar) {
    if (!pendingSpace) return;
    pendingSpace = false;
    if (lastEmitted.isEmpty) return;
    if (_omitSpaceBetween(
      lastEmitted,
      nextChar,
      inDeclarationValue: inDeclarationValue,
      parenDepth: parenDepth,
    )) {
      return;
    }
    emit(' ');
  }

  while (i < len) {
    final ch = css[i];

    // Comment block: /* ... */
    if (ch == '/' && i + 1 < len && css[i + 1] == '*') {
      final end = css.indexOf('*/', i + 2);
      i = end < 0 ? len : end + 2;
      if (lastEmitted.isNotEmpty &&
          i < len &&
          _isIdentOrNumberChar(lastEmitted) &&
          _isIdentOrNumberChar(css[i])) {
        pendingSpace = true;
      }
      continue;
    }

    // Whitespace run.
    if (_isWhitespace(ch)) {
      while (i < len && _isWhitespace(css[i])) {
        i++;
      }
      pendingSpace = true;
      continue;
    }

    // String literal: "..." or '...'
    if (ch == '"' || ch == "'") {
      flushSpaceIfNeeded(ch);
      final end = _scanStringEnd(css, i);
      emit(css.substring(i, end));
      i = end;
      continue;
    }

    // url(...): preserve its argument verbatim, trimming outer whitespace.
    if ((ch == 'u' || ch == 'U') && _startsWithUrl(css, i)) {
      flushSpaceIfNeeded(ch);
      final end = _scanUrlEnd(css, i + 4);
      final inner = css.substring(i + 4, end - 1).trim();
      emit('url($inner)');
      i = end;
      continue;
    }

    // Drop redundant trailing semicolon before '}'.
    if (ch == ';') {
      final nextNonWs = _nextSignificantChar(css, i + 1);
      if (nextNonWs == '}') {
        pendingSpace = false;
        inDeclarationValue = false;
        i++;
        continue;
      }
    }

    // Punctuation and structural characters.
    if (ch == '{') {
      pendingSpace = false;
      inDeclarationValue = false;
      emit('{');
      i++;
      continue;
    }
    if (ch == '}') {
      pendingSpace = false;
      inDeclarationValue = false;
      emit('}');
      i++;
      continue;
    }
    if (ch == ';') {
      pendingSpace = false;
      inDeclarationValue = false;
      emit(';');
      i++;
      continue;
    }
    if (ch == ',') {
      pendingSpace = false;
      emit(',');
      i++;
      continue;
    }
    if (ch == '(') {
      flushSpaceIfNeeded('(');
      parenDepth++;
      emit('(');
      i++;
      continue;
    }
    if (ch == ')') {
      pendingSpace = false;
      if (parenDepth > 0) parenDepth--;
      emit(')');
      i++;
      continue;
    }
    if (ch == ':') {
      // Preserve space before ':' (protects descendant pseudo-classes like
      // `tbody :is(th, td)` and `.ask-keys :checked`).
      flushSpaceIfNeeded(':');
      if (parenDepth == 0 && !inDeclarationValue) {
        inDeclarationValue = _isDeclarationColon(css, i + 1);
      }
      emit(':');
      i++;
      continue;
    }
    if (!inDeclarationValue &&
        parenDepth == 0 &&
        (ch == '>' || ch == '+' || ch == '~')) {
      pendingSpace = false;
      emit(ch);
      i++;
      continue;
    }

    flushSpaceIfNeeded(ch);
    emit(ch);
    i++;
  }

  return '$out';
}

bool _omitSpaceBetween(
  String prev,
  String next, {
  required bool inDeclarationValue,
  required int parenDepth,
}) {
  // Never keep space right after opening/separator tokens.
  if (prev == '{' ||
      prev == '}' ||
      prev == ';' ||
      prev == ',' ||
      prev == ':' ||
      prev == '(') {
    return true;
  }
  // Never keep space right before closing/separator tokens.
  if (next == '{' || next == '}' || next == ';' || next == ',' || next == ')') {
    return true;
  }
  // In selectors outside parentheses, combinators need no surrounding space.
  if (!inDeclarationValue && parenDepth == 0) {
    if (prev == '>' || prev == '+' || prev == '~') return true;
    if (next == '>' || next == '+' || next == '~') return true;
  }
  return false;
}

Set<String> _referencedVars(String css) {
  final stripped = _stripComments(css);
  return {for (final match in _varRef.allMatches(stripped)) match.group(1)!};
}

String _stripComments(String css) {
  if (!css.contains('/*')) return css;
  final out = StringBuffer();
  final len = css.length;
  var i = 0;
  while (i < len) {
    final ch = css[i];
    if (ch == '"' || ch == "'") {
      final end = _scanStringEnd(css, i);
      out.write(css.substring(i, end));
      i = end;
      continue;
    }
    if (ch == '/' && i + 1 < len && css[i + 1] == '*') {
      final end = css.indexOf('*/', i + 2);
      i = end < 0 ? len : end + 2;
      continue;
    }
    out.write(ch);
    i++;
  }
  return '$out';
}

final class _CustomPropDecl {
  const _CustomPropDecl({
    required this.name,
    required this.value,
    required this.start,
    required this.end,
  });

  final String name;
  final String value;
  final int start;
  final int end;
}

List<_CustomPropDecl> _scanCustomPropertyDeclarations(String css) {
  final result = <_CustomPropDecl>[];
  final len = css.length;
  var i = 0;
  var atDeclarationStart = false;

  while (i < len) {
    final ch = css[i];
    if (ch == '/' && i + 1 < len && css[i + 1] == '*') {
      final end = css.indexOf('*/', i + 2);
      i = end < 0 ? len : end + 2;
      continue;
    }
    if (ch == '"' || ch == "'") {
      i = _scanStringEnd(css, i);
      atDeclarationStart = false;
      continue;
    }
    if (_isWhitespace(ch)) {
      i++;
      continue;
    }
    if (ch == '{' || ch == ';') {
      atDeclarationStart = true;
      i++;
      continue;
    }
    if (ch == '}') {
      atDeclarationStart = false;
      i++;
      continue;
    }

    if (atDeclarationStart && ch == '-' && i + 1 < len && css[i + 1] == '-') {
      final declStart = i;
      final nameMatch = _customPropName.matchAsPrefix(css, i);
      if (nameMatch != null) {
        final name = nameMatch.group(0)!;
        var j = nameMatch.end;
        while (j < len && _isWhitespace(css[j])) {
          j++;
        }
        if (j < len && css[j] == ':') {
          final valueStart = j + 1;
          j = valueStart;
          var parenDepth = 0;
          while (j < len) {
            final c = css[j];
            if (c == '/' && j + 1 < len && css[j + 1] == '*') {
              final end = css.indexOf('*/', j + 2);
              j = end < 0 ? len : end + 2;
              continue;
            }
            if (c == '"' || c == "'") {
              j = _scanStringEnd(css, j);
              continue;
            }
            if (c == '(') {
              parenDepth++;
              j++;
              continue;
            }
            if (c == ')') {
              if (parenDepth > 0) parenDepth--;
              j++;
              continue;
            }
            if (parenDepth == 0 && (c == ';' || c == '}')) {
              break;
            }
            j++;
          }
          final value = css.substring(valueStart, j);
          final declEnd = (j < len && css[j] == ';') ? j + 1 : j;
          result.add(
            _CustomPropDecl(
              name: name,
              value: value,
              start: declStart,
              end: declEnd,
            ),
          );
          i = declEnd;
          atDeclarationStart = j < len && css[j] == ';';
          continue;
        }
      }
    }

    atDeclarationStart = false;
    i++;
  }

  return result;
}

/// Returns whether the `:` immediately before [start] begins a declaration
/// value (rather than a selector pseudo-class/pseudo-element).
bool _isDeclarationColon(String css, int start) {
  final len = css.length;
  var i = start;
  var parenDepth = 0;
  while (i < len) {
    final ch = css[i];
    if (ch == '/' && i + 1 < len && css[i + 1] == '*') {
      final end = css.indexOf('*/', i + 2);
      i = end < 0 ? len : end + 2;
      continue;
    }
    if (ch == '"' || ch == "'") {
      i = _scanStringEnd(css, i);
      continue;
    }
    if (ch == '(') {
      parenDepth++;
      i++;
      continue;
    }
    if (ch == ')') {
      if (parenDepth > 0) parenDepth--;
      i++;
      continue;
    }
    if (parenDepth == 0) {
      if (ch == '{') return false;
      if (ch == ';' || ch == '}') return true;
    }
    i++;
  }
  return true;
}

String _nextSignificantChar(String css, int start) {
  final len = css.length;
  var i = start;
  while (i < len) {
    final ch = css[i];
    if (_isWhitespace(ch)) {
      i++;
      continue;
    }
    if (ch == '/' && i + 1 < len && css[i + 1] == '*') {
      final end = css.indexOf('*/', i + 2);
      i = end < 0 ? len : end + 2;
      continue;
    }
    return ch;
  }
  return '';
}

int _scanStringEnd(String css, int start) {
  final quote = css[start];
  final len = css.length;
  var i = start + 1;
  while (i < len) {
    final ch = css[i];
    if (ch == r'\' && i + 1 < len) {
      i += 2;
      continue;
    }
    if (ch == quote) return i + 1;
    i++;
  }
  return len;
}

bool _startsWithUrl(String css, int start) {
  if (start + 4 > css.length) return false;
  if (start > 0 && _isIdentOrNumberChar(css[start - 1])) return false;
  return css.substring(start, start + 4).toLowerCase() == 'url(';
}

int _scanUrlEnd(String css, int start) {
  final len = css.length;
  var i = start;
  while (i < len && _isWhitespace(css[i])) {
    i++;
  }
  if (i < len && (css[i] == '"' || css[i] == "'")) {
    i = _scanStringEnd(css, i);
    while (i < len && css[i] != ')') {
      i++;
    }
    return i < len ? i + 1 : len;
  }
  while (i < len) {
    final ch = css[i];
    if (ch == r'\' && i + 1 < len) {
      i += 2;
      continue;
    }
    if (ch == ')') return i + 1;
    i++;
  }
  return len;
}

bool _isWhitespace(String ch) =>
    ch == ' ' || ch == '\n' || ch == '\r' || ch == '\t' || ch == '\f';

bool _isIdentOrNumberChar(String ch) {
  final code = ch.codeUnitAt(0);
  return (code >= 0x30 && code <= 0x39) || // 0-9
      (code >= 0x41 && code <= 0x5A) || // A-Z
      (code >= 0x61 && code <= 0x7A) || // a-z
      code == 0x2D || // -
      code == 0x5F || // _
      code == 0x25; // %
}
