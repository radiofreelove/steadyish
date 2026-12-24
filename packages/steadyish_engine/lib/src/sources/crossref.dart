import '../http/http_call.dart';

/// Whether a study still stands.
enum Integrity {
  /// Nothing against it.
  sound,

  /// Retracted, withdrawn, or under an expression of concern.
  retracted,

  /// Crossref did not answer, so we do not know. Try again later.
  unknown,
}

/// The DOI inside a `doi.org` link, or null.
String? doiIn(String url) {
  final uri = Uri.tryParse(url);
  return uri != null && uri.host == 'doi.org' && uri.path.startsWith('/10.')
      ? Uri.decodeComponent(uri.path.substring(1))
      : null;
}

/// Asks Crossref, which includes the Retraction Watch database.
final class CrossrefCheck {
  /// Creates a check.
  CrossrefCheck(this._http, {Future<void> Function(Duration)? sleep})
    : _sleep = sleep ?? Future<void>.delayed;

  final HttpSender _http;
  final Future<void> Function(Duration) _sleep;

  // Everyone on a shared build machine draws from one allowance, so a busy
  // answer is normal and a short wait usually clears it.
  static const _waits = [2, 6, 15];

  static const _fatal = {
    'retraction',
    'partial_retraction',
    'withdrawal',
    'removal',
    'expression_of_concern',
  };

  /// Looks [doi] up. A DOI that Crossref does not know has nothing against it.
  Future<Integrity> check(String doi) async {
    final call = HttpCall.get(Uri.https('api.crossref.org', '/works/$doi'));
    try {
      var reply = await _http.send(call);
      for (final seconds in _waits) {
        if (reply.status != 429) break;
        await _sleep(Duration(seconds: seconds));
        reply = await _http.send(call);
      }
      if (reply.status == 404) return Integrity.sound;
      if (!reply.ok) return Integrity.unknown;
      if (reply.json case {'message': final Map<String, Object?> work}) {
        final updates = work['updated-by'];
        final fatal =
            updates is List<Object?> &&
            updates.any(
              (u) => u is Map<String, Object?> && _fatal.contains(u['type']),
            );
        return fatal ? Integrity.retracted : Integrity.sound;
      }
      return Integrity.unknown;
    } on HttpProblem {
      return Integrity.unknown;
    } on FormatException {
      return Integrity.unknown;
    }
  }
}
