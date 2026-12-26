typedef _Rule = ({
  bool allow,
  int length,
  bool anchored,
  List<String> segments,
});

/// What a site's `robots.txt` lets us open.
final class RobotsRules {
  const RobotsRules._(this._rules);

  /// Reads a `robots.txt` file. Rules written for us replace the general ones.
  factory RobotsRules.parse(String text) {
    final groups = <String, List<_Rule>>{};
    var agents = <String>{};
    var readingRules = false;
    for (final raw in text.split('\n')) {
      final comment = raw.indexOf('#');
      final line = (comment < 0 ? raw : raw.substring(0, comment)).trim();
      final split = line.indexOf(':');
      if (split < 0) continue;
      final key = line.substring(0, split).trim().toLowerCase();
      final value = line.substring(split + 1).trim();
      if (key == 'user-agent') {
        if (readingRules) agents = <String>{};
        readingRules = false;
        final agent = value.toLowerCase();
        if (agent == ourName || agent == '*') {
          agents.add(agent);
          groups.putIfAbsent(agent, () => []);
        }
      } else if (key == 'allow' || key == 'disallow') {
        readingRules = true;
        if (value.isEmpty || value.length > maxRuleLength || agents.isEmpty) {
          continue;
        }
        final rule = _parseRule(allow: key == 'allow', raw: value);
        for (final agent in agents) {
          final rules = groups[agent]!;
          if (rules.length < maxRules) {
            rules.add(rule);
          }
        }
      }
    }
    return RobotsRules._(groups[ourName] ?? groups['*'] ?? const []);
  }

  /// The name site owners can use to address us.
  static const ourName = 'steadyishwatch';

  /// Largest number of rules kept for a matching user-agent group.
  static const maxRules = 1000;

  /// Longest single rule path accepted; longer rules are ignored.
  static const maxRuleLength = 2048;

  final List<_Rule> _rules;

  /// Whether [path] may be opened. The longest matching rule decides, and
  /// "allow" wins a tie.
  bool allows(String path) {
    var allowed = true;
    var longest = -1;
    for (final rule in _rules) {
      final length = rule.length;
      if (length < longest || (length == longest && !rule.allow)) continue;
      if (_matches(path, rule)) {
        allowed = rule.allow;
        longest = length;
      }
    }
    return allowed;
  }

  static _Rule _parseRule({required bool allow, required String raw}) {
    final anchored = raw.endsWith(r'$');
    final body = anchored ? raw.substring(0, raw.length - 1) : raw;
    return (
      allow: allow,
      length: raw.length,
      anchored: anchored,
      segments: _splitWildcards(body),
    );
  }

  static List<String> _splitWildcards(String body) {
    final segments = <String>[];
    var start = 0;
    var i = 0;
    while (i < body.length) {
      if (body.codeUnitAt(i) == 0x2A /* '*' */ ) {
        segments.add(body.substring(start, i));
        while (i < body.length && body.codeUnitAt(i) == 0x2A) {
          i++;
        }
        start = i;
      } else {
        i++;
      }
    }
    segments.add(body.substring(start));
    return segments;
  }

  static bool _matches(String path, _Rule rule) {
    final segments = rule.segments;
    final first = segments.first;
    if (!path.startsWith(first)) return false;
    var pos = first.length;
    if (segments.length == 1) {
      return !rule.anchored || path.length == pos;
    }
    final lastIndex = segments.length - 1;
    final middleEnd = rule.anchored ? lastIndex : segments.length;
    for (var i = 1; i < middleEnd; i++) {
      final segment = segments[i];
      if (segment.isEmpty) continue;
      final found = _indexOf(path, segment, pos);
      if (found < 0) return false;
      pos = found + segment.length;
    }
    if (rule.anchored) {
      final last = segments[lastIndex];
      return path.length - pos >= last.length && path.endsWith(last);
    }
    return true;
  }

  static int _indexOf(String text, String pattern, int start) {
    final m = pattern.length;
    if (m == 0) return start;
    if (m > text.length - start) return -1;
    if (m == 1) return text.indexOf(pattern, start);

    final lps = List<int>.filled(m, 0);
    var len = 0;
    for (var i = 1; i < m;) {
      if (pattern.codeUnitAt(i) == pattern.codeUnitAt(len)) {
        lps[i++] = ++len;
      } else if (len > 0) {
        len = lps[len - 1];
      } else {
        i++;
      }
    }

    var ti = start;
    var pi = 0;
    while (ti < text.length) {
      if (text.codeUnitAt(ti) == pattern.codeUnitAt(pi)) {
        ti++;
        pi++;
        if (pi == m) return ti - m;
      } else if (pi > 0) {
        pi = lps[pi - 1];
      } else {
        ti++;
      }
    }
    return -1;
  }
}
