import 'dart:convert';
import 'dart:typed_data';

import 'package:steadyish_engine/steadyish_engine.dart';
import 'package:test/test.dart';

import 'fake_cloud.dart';

/// One deployed Worker.
typedef Deployment = ({
  Map<String, Uint8List> files,
  Map<String, Object?> metadata,
});

/// Cloudflare's three upload steps, played by the book.
///
/// It checks hashes and tokens the way the real service does, so a wrong
/// step fails here instead of on launch day.
final class FakeWorkers {
  /// Answers for Cloudflare on the given cloud.
  FakeWorkers(this._cloud) {
    _cloud.routes.insert(0, _answer);
  }

  final FakeCloud _cloud;

  /// Workers by name.
  final Map<String, Deployment> live = {};

  /// Parts uploaded so far.
  int uploadedParts = 0;

  /// How many of the next uploads fail.
  int failUploads = 0;

  /// Whether every call is refused.
  bool refuse = false;

  final Map<String, Uint8List> _stored = {};
  final Map<String, Map<String, Object?>> _sessions = {};
  final Map<String, Set<String>> _missing = {};
  int _count = 0;

  /// Forgets every stored file.
  void forget() => _stored.clear();

  HttpReply _ok(Object? result, {int status = 200}) =>
      jsonReply({'success': true, 'result': result}, status: status);

  HttpReply? _answer(HttpCall call) {
    final path = call.url.path;
    if (!path.contains('/workers/')) return null;
    if (refuse) return jsonReply({'success': false}, status: 403);
    if (path.endsWith('/assets-upload-session')) return _startSession(call);
    if (path.endsWith('/workers/assets/upload')) return _upload(call);
    if (call.method == 'PUT') return _deploy(call);
    return null;
  }

  HttpReply _startSession(HttpCall call) {
    expect(call.headers['authorization'], 'Bearer cf-secret');
    final body = jsonDecode(utf8.decode(call.body!)) as Map<String, Object?>;
    final manifest = body['manifest']! as Map<String, Object?>;
    final hashes = {
      for (final entry in manifest.values)
        (entry! as Map<String, Object?>)['hash']! as String,
    };
    final id = 'session-${_count++}';
    _sessions[id] = manifest;
    final wanted = hashes.difference(_stored.keys.toSet());
    _missing[id] = {...wanted};
    final list = wanted.toList();
    return _ok({
      'jwt': id,
      'buckets': [
        for (var i = 0; i < list.length; i += 1) [list[i]],
      ],
    });
  }

  HttpReply _upload(HttpCall call) {
    expect(call.url.queryParameters['base64'], 'true');
    if (failUploads > 0) {
      failUploads--;
      return jsonReply({'success': false}, status: 503);
    }
    final session = call.headers['authorization']!.substring('Bearer '.length);
    final missing = _missing[session]!;
    for (final part in readMultipart(call)) {
      final bytes = base64Decode(ascii.decode(part.body));
      expect(part.name, part.fileName);
      expect(missing, contains(part.name));
      expect(part.contentType, isNotEmpty);
      _stored[part.name] = bytes;
      missing.remove(part.name);
      uploadedParts++;
    }
    return missing.isEmpty
        ? _ok({'jwt': 'done-$session'}, status: 201)
        : _ok(null, status: 202);
  }

  HttpReply _deploy(HttpCall call) {
    expect(call.headers['authorization'], 'Bearer cf-secret');
    final part = readMultipart(call).single;
    expect(part.name, 'metadata');
    final metadata = jsonDecode(utf8.decode(part.body)) as Map<String, Object?>;
    final assets = metadata['assets']! as Map<String, Object?>;
    final jwt = (assets['jwt']! as String).replaceFirst('done-', '');
    expect(_missing[jwt], isEmpty, reason: 'every file must be uploaded');
    live[call.url.pathSegments.last] = (
      metadata: metadata,
      files: {
        for (final MapEntry(:key, :value) in _sessions[jwt]!.entries)
          key: _stored[(value! as Map<String, Object?>)['hash']]!,
      },
    );
    return _ok({'id': call.url.pathSegments.last});
  }

  /// Serves deployed files on [host], with the headers from their headers
  /// file, the way the live site does.
  void serve(String host, List<String> workers) => _cloud.on(host, (call) {
    for (final name in workers) {
      final worker = live[name];
      if (worker == null) continue;
      final config =
          (worker.metadata['assets']! as Map<String, Object?>)['config']!
              as Map<String, Object?>;
      final bytes =
          worker.files[call.url.path] ??
          worker.files['${call.url.path}.html'] ??
          (call.url.path == '/' ? worker.files['/index.html'] : null);
      if (bytes == null) continue;
      return HttpReply(
        200,
        body: bytes,
        url: call.url,
        headers: HeadersFile.parse(config['_headers']! as String)
            .expectedFor(call.url),
      );
    }
    for (final name in workers) {
      final worker = live[name];
      if (worker == null) continue;
      final config =
          (worker.metadata['assets']! as Map<String, Object?>)['config']!
              as Map<String, Object?>;
      if (config['not_found_handling'] != '404-page') continue;
      return HttpReply(
        404,
        body: worker.files['/404.html']!,
        url: call.url,
        headers: HeadersFile.parse(config['_headers']! as String)
            .expectedFor(call.url),
      );
    }
    return HttpReply(404, url: call.url);
  });
}

/// One part of a form.
typedef FormPart = ({
  String name,
  String? fileName,
  String? contentType,
  Uint8List body,
});

/// Reads a multipart form body.
List<FormPart> readMultipart(HttpCall call) {
  final type = call.headers['content-type']!;
  expect(type, startsWith('multipart/form-data; boundary='));
  final boundary = '--${type.split('boundary=').last}';
  final text = latin1.decode(call.body!);
  final chunks = text.split(boundary);
  expect(chunks.last.trim(), '--', reason: 'the form must be closed');
  return [
    for (final chunk in chunks.sublist(1, chunks.length - 1))
      () {
        final split = chunk.indexOf('\r\n\r\n');
        final head = chunk.substring(0, split);
        final body = chunk.substring(split + 4, chunk.length - 2);
        return (
          name: RegExp('; name="([^"]+)"').firstMatch(head)![1]!,
          fileName: RegExp('filename="([^"]+)"').firstMatch(head)?[1],
          contentType: RegExp(r'Content-Type: (\S+)').firstMatch(head)?[1],
          body: Uint8List.fromList(latin1.encode(body)),
        );
      }(),
  ];
}
