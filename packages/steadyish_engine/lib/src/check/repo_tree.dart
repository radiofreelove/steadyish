import 'dart:io';

import '../config/repo_files.dart';
import 'markdown_file.dart';

/// The files a commit would hold, which is what the checks read.
final class RepoTree {
  RepoTree._(this.repo, Iterable<String> paths)
    : paths = List.unmodifiable(paths.toList()..sort());

  /// Asks git for the list. A folder that is not a checkout is walked.
  factory RepoTree.of(RepoFiles repo) {
    final git = Process.runSync('git', const [
      'ls-files',
      '-z',
      '--cached',
      '--others',
      '--exclude-standard',
    ], workingDirectory: repo.root.path);
    return RepoTree._(
      repo,
      git.exitCode == 0
          ? (git.stdout as String)
                .split('\x00')
                .where((p) => p.isNotEmpty && repo.file(p).existsSync())
                .toSet()
          : repo.list(''),
    );
  }

  /// Reads the files.
  final RepoFiles repo;

  /// Every path, relative to the repository root, in order.
  final List<String> paths;

  late final Set<String> _known = {
    ...paths,
    for (final path in paths)
      for (var i = path.indexOf('/'); i > 0; i = path.indexOf('/', i + 1))
        path.substring(0, i),
  };

  /// True when [path] is a file, or a folder that holds one.
  bool has(String path) => _known.contains(path);

  /// Paths inside [folder] that end in [suffix].
  Iterable<String> under(String folder, [String suffix = '']) =>
      paths.where((p) => p.startsWith('$folder/') && p.endsWith(suffix));

  /// Every file that people read as text.
  Iterable<String> get textFiles => paths.where((p) => !_binary.hasMatch(p));

  static final _binary = RegExp(r'\.(?:png|ttf|woff2|ico|jpe?g|webp|gif)$');

  final Map<String, String> _textCache = {};

  /// Contents of a text file, read once.
  String text(String path) =>
      _textCache.putIfAbsent(path, () => repo.text(path));

  /// Every Markdown file, parsed once.
  late final Map<String, MarkdownFile> markdown = {
    for (final path in paths)
      if (path.endsWith('.md')) path: MarkdownFile(text(path)),
  };
}
