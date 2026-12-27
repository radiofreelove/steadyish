/// Minifies serialized HTML by stripping formatting indentation and inter-tag
/// line breaks without external dependencies.
library;

const _rawTextTags = {'script', 'style', 'textarea'};
const _preformattedTags = {'pre', 'code'};

/// Minifies [html] by removing inter-tag whitespace runs containing newlines
/// and collapsing wrapped text-node indentation to a single space.
///
/// Preserves inline inter-tag spaces without newlines, copies tags, comments,
/// and quoted attribute values verbatim, and keeps contents verbatim inside
/// `<pre>`, `<code>`, `<textarea>`, `<script>`, and `<style>` elements.
String minifyHtml(String html) {
  final out = StringBuffer();
  final len = html.length;
  var i = 0;
  var prevWasTag = false;

  while (i < len) {
    final ch = html[i];

    // Tag, comment, or declaration starting with '<'.
    if (ch == '<' && i + 1 < len && _startsTag(html[i + 1])) {
      if (html.startsWith('<!--', i)) {
        final end = _scanCommentEnd(html, i);
        out.write(html.substring(i, end));
        i = end;
        prevWasTag = true;
        continue;
      }

      final tagEnd = _scanTagEnd(html, i);
      final tag = html.substring(i, tagEnd);
      out.write(tag);
      i = tagEnd;
      prevWasTag = true;

      final openTagName = _openingVerbatimTagName(tag);
      if (openTagName != null) {
        final rawEnd = _rawTextTags.contains(openTagName)
            ? _scanRawTextEnd(html, i, openTagName)
            : _scanPreformattedEnd(html, i, openTagName);
        out.write(html.substring(i, rawEnd));
        i = rawEnd;
        prevWasTag = true;
      }
      continue;
    }

    // Whitespace run outside tags and raw-text elements.
    if (_isWhitespace(ch)) {
      final start = i;
      var hasNewline = false;
      while (i < len && _isWhitespace(html[i])) {
        final c = html[i];
        if (c == '\n' || c == '\r') {
          hasNewline = true;
        }
        i++;
      }

      if (!hasNewline) {
        out.write(html.substring(start, i));
        continue;
      }

      final atStart = start == 0;
      final atEnd = i == len;
      final nextIsTag =
          !atEnd && html[i] == '<' && i + 1 < len && _startsTag(html[i + 1]);

      if ((prevWasTag || atStart) && (nextIsTag || atEnd)) {
        continue;
      }

      out.write(' ');
      continue;
    }

    // Non-whitespace text run.
    final start = i;
    i++;
    while (i < len) {
      final c = html[i];
      if (_isWhitespace(c)) break;
      if (c == '<' && i + 1 < len && _startsTag(html[i + 1])) break;
      i++;
    }
    out.write(html.substring(start, i));
    prevWasTag = false;
  }

  return '$out';
}

bool _startsTag(String nextChar) {
  final code = nextChar.codeUnitAt(0);
  return (code >= 0x41 && code <= 0x5A) || // A-Z
      (code >= 0x61 && code <= 0x7A) || // a-z
      nextChar == '/' ||
      nextChar == '!' ||
      nextChar == '?';
}

int _scanCommentEnd(String html, int start) {
  final end = html.indexOf('-->', start + 4);
  return end < 0 ? html.length : end + 3;
}

int _scanTagEnd(String html, int start) {
  final len = html.length;
  var i = start + 1;
  String? quote;
  while (i < len) {
    final ch = html[i];
    if (quote != null) {
      if (ch == quote) quote = null;
    } else if (ch == '"' || ch == "'") {
      quote = ch;
    } else if (ch == '>') {
      return i + 1;
    }
    i++;
  }
  return len;
}

/// If [tag] is a non-self-closing opening tag for a verbatim element
/// (`pre`, `code`, `textarea`, `script`, or `style`), returns its lowercase
/// tag name; otherwise returns `null`.
String? _openingVerbatimTagName(String tag) {
  if (tag.length < 3 || tag[0] != '<') return null;
  final second = tag[1];
  if (second == '/' || second == '!' || second == '?') return null;
  if (_isSelfClosingTag(tag)) return null;

  final name = _extractTagName(tag, 1);
  if (name == null) return null;
  if (_rawTextTags.contains(name) || _preformattedTags.contains(name)) {
    return name;
  }
  return null;
}

bool _isSelfClosingTag(String tag) {
  if (!tag.endsWith('>')) return false;
  var i = tag.length - 2;
  while (i > 0 && _isWhitespace(tag[i])) {
    i--;
  }
  return i > 0 && tag[i] == '/';
}

String? _extractTagName(String tag, int nameStart) {
  var i = nameStart;
  while (i < tag.length && _isAsciiLetter(tag[i])) {
    i++;
  }
  if (i == nameStart) return null;
  if (i < tag.length) {
    final boundary = tag[i];
    if (!_isWhitespace(boundary) && boundary != '>' && boundary != '/') {
      return null;
    }
  }
  return tag.substring(nameStart, i).toLowerCase();
}

/// Scans forward from [start] through a raw-text or RCDATA element
/// (`script`, `style`, `textarea`) until the end of its matching closing tag.
int _scanRawTextEnd(String html, int start, String tagName) {
  final len = html.length;
  var i = start;
  while (i < len) {
    final lt = html.indexOf('</', i);
    if (lt < 0) return len;
    final tagEnd = _scanTagEnd(html, lt);
    final candidate = html.substring(lt, tagEnd);
    if (_isClosingTag(candidate, tagName)) {
      return tagEnd;
    }
    i = lt + 2;
  }
  return len;
}

/// Scans forward from [start] through a preformatted element (`pre`, `code`),
/// tracking nested occurrences of the same [tagName] and respecting quoted
/// attributes on inner tags.
int _scanPreformattedEnd(String html, int start, String tagName) {
  final len = html.length;
  var i = start;
  var depth = 1;
  while (i < len && depth > 0) {
    final lt = html.indexOf('<', i);
    if (lt < 0) return len;
    if (lt + 1 >= len || !_startsTag(html[lt + 1])) {
      i = lt + 1;
      continue;
    }
    if (html.startsWith('<!--', lt)) {
      i = _scanCommentEnd(html, lt);
      continue;
    }
    final tagEnd = _scanTagEnd(html, lt);
    final tag = html.substring(lt, tagEnd);
    if (_isClosingTag(tag, tagName)) {
      depth--;
    } else if (!_isSelfClosingTag(tag) &&
        tag.length > 2 &&
        tag[1] != '/' &&
        tag[1] != '!' &&
        tag[1] != '?' &&
        _extractTagName(tag, 1) == tagName) {
      depth++;
    }
    i = tagEnd;
  }
  return i;
}

bool _isClosingTag(String tag, String tagName) {
  if (tag.length < tagName.length + 3 || !tag.startsWith('</')) return false;
  return _extractTagName(tag, 2) == tagName;
}

bool _isAsciiLetter(String ch) {
  final code = ch.codeUnitAt(0);
  return (code >= 0x41 && code <= 0x5A) || (code >= 0x61 && code <= 0x7A);
}

bool _isWhitespace(String ch) =>
    ch == ' ' || ch == '\n' || ch == '\r' || ch == '\t' || ch == '\f';
