import 'dart:convert';
import 'dart:io';

import '../alerts/run_log.dart';
import '../config/repo_files.dart';
import '../http/http_call.dart';
import 'cf_direct.dart';
import 'headers_file.dart';
import 'live_check.dart';

/// Puts the built website online and reads it back.
final class SiteDeployer {
  /// Creates a deployer.
  SiteDeployer({
    required HttpSender http,
    required this._deployer,
    required this._repo,
    required this._log,
    Future<void> Function(Duration)? sleep,
  }) : _live = LiveCheck(http, sleep: sleep);

  final CloudflareDeployer _deployer;
  final RepoFiles _repo;
  final RunLog _log;
  final LiveCheck _live;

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
    for (final (origin, shown) in [
      (_repo.site.canonicalOrigin, files),
      (_repo.site.previewOrigin, pages),
    ]) {
      for (final file in shown) {
        final missing = file.path == _notFoundPage;
        await _live.expect(
          Uri.parse('$origin${missing ? '/no-such-page' : _address(file)}'),
          file.bytes,
          headers: expected,
          status: missing ? 404 : 200,
        );
      }
    }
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
