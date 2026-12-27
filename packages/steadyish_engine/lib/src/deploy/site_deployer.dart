import 'dart:convert';
import 'dart:io';

import '../alerts/run_log.dart';
import '../config/repo_files.dart';
import '../http/bounded_pool.dart';
import '../http/http_call.dart';
import 'cf_direct.dart';
import 'headers_file.dart';
import 'live_check.dart';

/// Puts the built website online and reads it back.
final class SiteDeployer {
  /// Creates a deployer.
  ///
  /// [maxConcurrency] bounds how many live read-back checks run at once.
  SiteDeployer({
    required HttpSender http,
    required this._deployer,
    required this._repo,
    required this._log,
    Future<void> Function(Duration)? sleep,
    int maxConcurrency = defaultMaxConcurrency,
  }) : _live = LiveCheck(http, sleep: sleep),
       _maxConcurrency = maxConcurrency {
    if (maxConcurrency < 1) {
      throw ArgumentError.value(
        maxConcurrency,
        'maxConcurrency',
        'must be at least 1',
      );
    }
  }

  final CloudflareDeployer _deployer;
  final RepoFiles _repo;
  final RunLog _log;
  final LiveCheck _live;
  final int _maxConcurrency;

  /// Default cap on concurrent read-back checks, matching
  /// `SafeHttpClient.maxConnectionsPerHost`.
  static const defaultMaxConcurrency = 4;

  static const _notFoundPage = '/404.html';

  /// Uploads everything in [folder], then checks every file on the real
  /// address and every page on the preview address.
  Future<void> deploy(Directory folder) async {
    final files = _read(folder);
    final paths = {for (final file in files) file.path};
    for (final page in const ['/index.html', _notFoundPage]) {
      if (!paths.contains(page)) {
        throw DeployProblem(
          'folder',
          '$page is missing. Build the site first.',
        );
      }
    }
    final pages = [
      for (final file in files)
        if (file.path.endsWith('.html')) file,
    ];
    for (final page in pages) {
      final html = utf8.decode(page.bytes).toLowerCase();
      if (html.contains('<script')) {
        throw DeployProblem('folder', '${page.path} holds a script');
      }
    }

    final headers = _repo.text('edge/site_headers');
    await _deployer.deploy(
      worker: _repo.site.cloudflare.siteWorker,
      files: files,
      headers: headers,
      notFound: NotFoundHandling.page,
    );

    final expected = HeadersFile.parse(headers);
    final checks = [
      for (final (origin, shown) in [
        (_repo.site.canonicalOrigin, files),
        (_repo.site.previewOrigin, pages),
      ])
        for (final file in shown)
          (
            url: Uri.parse(
              '$origin${file.path == _notFoundPage ? '/no-such-page' : _address(file)}',
            ),
            bytes: file.bytes,
            status: file.path == _notFoundPage ? 404 : 200,
          ),
    ];
    await forEachBounded(
      checks,
      (check) => _live.expect(
        check.url,
        check.bytes,
        headers: expected,
        status: check.status,
      ),
      maxConcurrent: _maxConcurrency,
    );
    _log.event('site_live', {'files': files.length, 'pages': pages.length});
  }

  static String _address(AssetFile file) => file.path == '/index.html'
      ? '/'
      : file.path.endsWith('.html')
      ? file.path.substring(0, file.path.length - '.html'.length)
      : file.path;

  static List<AssetFile> _read(Directory folder) {
    if (!folder.existsSync()) {
      throw const DeployProblem('folder', 'nothing is built yet');
    }
    final files = [
      for (final entity in folder.listSync(recursive: true))
        if (entity is File)
          AssetFile(
            entity.path.substring(folder.path.length),
            entity.readAsBytesSync(),
          ),
    ];
    return files..sort((a, b) => a.path.compareTo(b.path));
  }
}
