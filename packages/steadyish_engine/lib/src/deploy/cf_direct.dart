import 'dart:convert';
import 'dart:typed_data';

import 'package:hashlib/hashlib.dart';
import 'package:steadyish_core/steadyish_core.dart';

import '../http/bounded_pool.dart';
import '../http/http_call.dart';

/// A deployment that did not finish. The old version keeps serving.
final class DeployProblem implements Exception {
  /// Creates the error.
  const DeployProblem(this.step, this.reason);

  /// Step that failed.
  final String step;

  /// Short reason that is safe to print.
  final String reason;

  @override
  String toString() => 'Deploy stopped at $step: $reason';
}

/// One file to serve.
final class AssetFile {
  /// Creates a file served at [path], which starts with a slash.
  AssetFile(this.path, this.bytes);

  /// Address on the site.
  final String path;

  /// Contents.
  final Uint8List bytes;

  static const _types = {
    'css': 'text/css; charset=utf-8',
    'html': 'text/html; charset=utf-8',
    'ico': 'image/x-icon',
    'json': 'application/json; charset=utf-8',
    'm4a': 'audio/mp4',
    'png': 'image/png',
    'svg': 'image/svg+xml',
    'txt': 'text/plain; charset=utf-8',
    'webmanifest': 'application/manifest+json',
    'woff2': 'font/woff2',
    'xml': 'application/xml; charset=utf-8',
  };

  String get _extension => path.split('/').last.split('.').last;

  /// Type to serve it as.
  String get contentType =>
      _types[_extension] ??
      (throw ArgumentError.value(path, 'path', 'unknown file type'));

  /// Base64-encoded contents, computed once and reused for hashing and upload.
  late final String base64Text = base64Encode(bytes);

  /// The name Cloudflare gives these contents: BLAKE3 over the base64 text
  /// and the extension, cut to 32 digits.
  late final String hash = blake3
      .string('$base64Text$_extension')
      .hex()
      .substring(0, 32);
}

/// What the Worker does with an unknown address.
enum NotFoundHandling {
  /// Shows `/404.html`.
  page('404-page'),

  /// Sends an empty 404.
  none('none');

  const NotFoundHandling(this.wire);

  /// Name in the API.
  final String wire;
}

/// Puts files on Cloudflare with plain HTTPS calls: no Node.js, no Wrangler.
///
/// It sends the list of files, uploads the ones Cloudflare lacks, then swaps
/// the Worker to the new list in one step. Until that last step succeeds, the
/// old version keeps serving.
final class CloudflareDeployer {
  /// Creates a deployer.
  ///
  /// [maxConcurrentUploads] bounds how many asset buckets upload at once.
  CloudflareDeployer(
    this._http,
    this._cloudflare, {
    required this._token,
    Future<void> Function(Duration)? sleep,
    int maxConcurrentUploads = defaultMaxConcurrentUploads,
  }) : _sleep = sleep ?? Future<void>.delayed,
       _maxConcurrentUploads = maxConcurrentUploads {
    if (maxConcurrentUploads < 1) {
      throw ArgumentError.value(
        maxConcurrentUploads,
        'maxConcurrentUploads',
        'must be at least 1',
      );
    }
  }

  final HttpSender _http;
  final CloudflareConfig _cloudflare;
  final String _token;
  final Future<void> Function(Duration) _sleep;
  final int _maxConcurrentUploads;

  /// Default cap on asset bucket uploads in flight at once.
  static const defaultMaxConcurrentUploads = 3;

  static const _tries = 3;

  Uri _api(String path, [Map<String, String>? query]) => Uri.https(
    'api.cloudflare.com',
    '/client/v4/accounts/${_cloudflare.accountId}/workers/$path',
    query,
  );

  /// Replaces everything [worker] serves with [files].
  ///
  /// Invocation logs stay off on every deployment, because the site promises
  /// that it tracks nothing.
  Future<void> deploy({
    required String worker,
    required List<AssetFile> files,
    required String headers,
    NotFoundHandling notFound = NotFoundHandling.none,
  }) async {
    if (files.isEmpty) {
      throw ArgumentError.value(files, 'files', 'nothing to deploy');
    }
    final completion = await _upload(worker, files);
    final form = _Form()
      ..add(
        'metadata',
        contentType: 'application/json',
        body: utf8.encode(
          jsonEncode({
            'assets': {
              'jwt': completion,
              'config': {
                '_headers': headers,
                'html_handling': 'auto-trailing-slash',
                'not_found_handling': notFound.wire,
              },
            },
            'compatibility_date': _cloudflare.compatibilityDate,
            'observability': {'enabled': false},
          }),
        ),
      );
    await _send(
      'publish',
      () => form.call('PUT', _api('scripts/$worker'), _token),
    );
  }

  Future<String> _upload(String worker, List<AssetFile> files) async {
    final session = await _send(
      'file list',
      () => HttpCall(
        'POST',
        _api('scripts/$worker/assets-upload-session'),
        headers: {
          'authorization': 'Bearer $_token',
          'content-type': 'application/json',
        },
        body: utf8.encode(
          jsonEncode({
            'manifest': {
              for (final f in files)
                f.path: {'hash': f.hash, 'size': f.bytes.length},
            },
          }),
        ),
      ),
    );
    final byHash = {for (final f in files) f.hash: f};
    if (session case {
      'jwt': final String jwt,
      'buckets': final List<Object?> buckets,
    }) {
      if (buckets.isEmpty) return jwt;
      final completions = await mapBounded<List<Object?>, String?>(
        buckets.cast<List<Object?>>(),
        (bucket) async {
          final form = _Form();
          for (final hash in bucket.cast<String>()) {
            final file = byHash[hash];
            if (file == null) {
              throw const DeployProblem(
                'upload',
                'an unknown file was requested',
              );
            }
            form.add(
              hash,
              fileName: hash,
              contentType: file.contentType,
              body: ascii.encode(file.base64Text),
            );
          }
          final reply = await _send(
            'upload',
            () => form.call(
              'POST',
              _api('assets/upload', {'base64': 'true'}),
              jwt,
            ),
          );
          return switch (reply) {
            {'jwt': final String done} => done,
            _ => null,
          };
        },
        maxConcurrent: _maxConcurrentUploads,
      );
      for (final completion in completions) {
        if (completion != null) return completion;
      }
    }
    throw const DeployProblem('upload', 'no completion token came back');
  }

  /// Sends a call, trying again after a hiccup. Every step can safely repeat.
  Future<Object?> _send(String step, HttpCall Function() call) async {
    for (var attempt = 1; ; attempt++) {
      String reason;
      var worthRetrying = true;
      try {
        final reply = await _http.send(call());
        if (reply.ok) {
          if (reply.json case {'success': true, 'result': final result}) {
            return result;
          }
          throw DeployProblem(step, 'unreadable reply');
        }
        reason = 'status ${reply.status}';
        worthRetrying = reply.status >= 500 || reply.status == 429;
      } on HttpProblem catch (problem) {
        reason = problem.kind.name;
      } on FormatException {
        reason = 'unreadable reply';
      }
      if (!worthRetrying || attempt == _tries) {
        throw DeployProblem(step, reason);
      }
      await _sleep(Duration(seconds: 2 * attempt));
    }
  }
}

/// A multipart form.
final class _Form {
  static const _boundary = 'steadyish-7f3a9c1e5b2d4860';

  final BytesBuilder _body = BytesBuilder(copy: false);

  void add(
    String name, {
    required String contentType,
    required List<int> body,
    String? fileName,
  }) {
    final file = fileName == null ? '' : '; filename="$fileName"';
    _body
      ..add(
        ascii.encode(
          '--$_boundary\r\n'
          'Content-Disposition: form-data; name="$name"$file\r\n'
          'Content-Type: $contentType\r\n\r\n',
        ),
      )
      ..add(body)
      ..add(ascii.encode('\r\n'));
  }

  HttpCall call(String method, Uri url, String token) => HttpCall(
    method,
    url,
    headers: {
      'authorization': 'Bearer $token',
      'content-type': 'multipart/form-data; boundary=$_boundary',
    },
    body: [..._body.toBytes(), ...ascii.encode('--$_boundary--\r\n')],
    timeout: const Duration(minutes: 3),
  );
}
