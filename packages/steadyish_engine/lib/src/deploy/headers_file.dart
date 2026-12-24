import '../http/http_call.dart';

/// Reads a Cloudflare `_headers` file and says what each address should send.
///
/// Rules match in alphabetical order, and repeated headers join with a comma,
/// as Cloudflare documents it.
final class HeadersFile {
  HeadersFile._(this._rules);

  /// Parses [text].
  factory HeadersFile.parse(String text) {
    final rules = <String, Map<String, String>>{};
    Map<String, String>? current;
    for (final line in text.split('\n')) {
      if (line.trim().isEmpty || line.startsWith('#')) continue;
      if (!line.startsWith(RegExp(r'\s'))) {
        current = rules.putIfAbsent(line.trim(), () => {});
        continue;
      }
      final split = line.indexOf(':');
      if (current == null || split < 0) {
        throw FormatException('unreadable headers line: ${line.trim()}');
      }
      current[line.substring(0, split).trim().toLowerCase()] = line
          .substring(split + 1)
          .trim();
    }
    return HeadersFile._({
      for (final key in rules.keys.toList()..sort()) key: rules[key]!,
    });
  }

  final Map<String, Map<String, String>> _rules;

  /// Headers that [url] should carry, with lower-case names.
  Map<String, String> expectedFor(Uri url) {
    final out = <String, String>{};
    for (final MapEntry(key: pattern, value: headers) in _rules.entries) {
      final subject = pattern.startsWith('/')
          ? url.path
          : 'https://${url.host}${url.path}';
      final match = RegExp(
        '^${pattern.split('*').map(RegExp.escape).join('.*')}\$',
      );
      if (!match.hasMatch(subject)) continue;
      headers.forEach((name, value) {
        out[name] = out.containsKey(name) ? '${out[name]}, $value' : value;
      });
    }
    return out;
  }

  /// Everything wrong with the headers of a live [reply].
  List<String> problems(HttpReply reply) => [
    for (final MapEntry(:key, :value) in expectedFor(reply.url).entries)
      if (reply.headers[key] != value)
        '${reply.url.path} should send $key: $value',
    if (reply.headers.containsKey('set-cookie'))
      '${reply.url.path} sets a cookie',
  ];
}
