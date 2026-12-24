/// What a site's `robots.txt` lets us open.
final class RobotsRules {
  const RobotsRules._(this._rules);

  /// Reads a `robots.txt` file. Rules written for us replace the general ones.
  factory RobotsRules.parse(String text) {
    final groups = <String, List<(bool allow, String path)>>{};
    var agents = <String>[];
    var readingRules = false;
    for (final raw in text.split('\n')) {
      final line = raw.split('#').first.trim();
      final split = line.indexOf(':');
      if (split < 0) continue;
      final key = line.substring(0, split).trim().toLowerCase();
      final value = line.substring(split + 1).trim();
      if (key == 'user-agent') {
        if (readingRules) agents = [];
        readingRules = false;
        agents.add(value.toLowerCase());
        groups.putIfAbsent(value.toLowerCase(), () => []);
      } else if (key == 'allow' || key == 'disallow') {
        readingRules = true;
        if (value.isEmpty) continue;
        for (final agent in agents) {
          groups[agent]!.add((key == 'allow', value));
        }
      }
    }
    return RobotsRules._(groups[ourName] ?? groups['*'] ?? const []);
  }

  /// The name site owners can use to address us.
  static const ourName = 'steadyishwatch';

  final List<(bool allow, String path)> _rules;

  /// Whether [path] may be opened. The longest matching rule decides, and
  /// "allow" wins a tie.
  bool allows(String path) {
    var allowed = true;
    var longest = -1;
    for (final (allow, rule) in _rules) {
      final length = rule.length;
      if (length < longest || (length == longest && !allow)) continue;
      final anchored = rule.endsWith(r'$');
      final body = anchored ? rule.substring(0, length - 1) : rule;
      final pattern = RegExp(
        '^${body.split('*').map(RegExp.escape).join('.*')}'
        '${anchored ? r'$' : ''}',
      );
      if (pattern.hasMatch(path)) {
        allowed = allow;
        longest = length;
      }
    }
    return allowed;
  }
}
