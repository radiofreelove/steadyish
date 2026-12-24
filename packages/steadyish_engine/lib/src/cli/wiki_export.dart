import 'dart:io';

import '../check/markdown_file.dart';
import '../config/repo_files.dart';
import '../config/setting_problem.dart';

/// Copies `wiki/` into [out] and rewrites its links.
///
/// In the repository a page links to `FAQ.md` and `../docs/costs.md`, so the
/// links work on GitHub and in an editor. The wiki needs `FAQ` and a full
/// address.
int runWikiExport(RepoFiles repo, Directory out, void Function(String) say) {
  final pages = repo.list('wiki', suffix: '.md', deep: false);
  if (pages.isEmpty) {
    say('There are no pages in wiki/.');
    return 1;
  }
  final present = out.existsSync()
      ? out.listSync().map((e) => e.path.split('/').last).toList()
      : <String>[];
  if (present.any((name) => name != '.git' && !name.endsWith('.md'))) {
    throw SettingProblem(
      '${out.path} holds something else. Pick an empty folder or a clone of '
      'the wiki.',
    );
  }
  out.createSync(recursive: true);
  for (final name in present.where((name) => name.endsWith('.md'))) {
    File('${out.path}/$name').deleteSync();
  }
  final home = repo.site.repositoryUrl;
  for (final path in pages) {
    File('${out.path}/${path.split('/').last}').writeAsStringSync(
      MarkdownFile.rewriteLinks(repo.text(path), (target, isImage) {
        final [address, ...rest] = target.split('#');
        if (address.isEmpty || Uri.parse(address).hasScheme) return target;
        final anchor = rest.isEmpty ? '' : '#${rest.first}';
        final found = Uri.parse('wiki/').resolve(address).path;
        if (found.startsWith('wiki/') && found.endsWith('.md')) {
          return '${found.substring(5, found.length - 3)}$anchor';
        }
        final view = isImage
            ? 'raw'
            : repo.folder(found).existsSync()
            ? 'tree'
            : 'blob';
        return '$home/$view/main/$found$anchor';
      }),
    );
  }
  say('Wrote ${pages.length} pages to ${out.path}.');
  return 0;
}
