import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart' show sha256;
import 'package:steadyish_core/steadyish_core.dart';
import 'package:yaml/yaml.dart';

import '../cli/codegen_command.dart';
import '../config/repo_files.dart';
import 'markdown_file.dart';
import 'repo_tree.dart';

/// Reads the repository and returns one sentence per problem.
typedef RepoCheck = FutureOr<List<String>> Function(RepoTree tree);

/// The ten checks, in the order they run.
const Map<String, RepoCheck> repoChecks = {
  'docs_index_coverage': _docsIndex,
  'wiki_structure_and_sidebar': _wikiStructure,
  'markdown_link_and_anchor_integrity': _links,
  'wiki_examples_live_test': _wikiExamples,
  'house_style_and_anti_woo_docs': _houseStyle,
  'design_token_and_swift_codegen_parity': _codegenParity,
  'config_and_doc_parity': _configParity,
  'zero_banned_vendors_and_secrets': _bannedThings,
  'workflow_sha_pinning_and_permissions': _workflows,
  'fonts_and_notices_integrity': _fonts,
};

/// Runs all ten and prints the result. Returns the exit code.
Future<int> runRepoChecks(RepoFiles repo, void Function(String) out) async {
  final tree = RepoTree.of(repo);
  var failed = 0;
  for (final MapEntry(key: name, value: check) in repoChecks.entries) {
    final problems = await check(tree);
    out('${problems.isEmpty ? 'ok  ' : 'FAIL'} $name');
    for (final problem in problems) {
      out('     $problem');
    }
    if (problems.isNotEmpty) failed++;
  }
  out(
    failed == 0
        ? 'All ${repoChecks.length} checks passed.'
        : '$failed of ${repoChecks.length} checks failed.',
  );
  return failed == 0 ? 0 : 1;
}

// 1. The written record is complete and findable.

/// Files at the top of the repository.
const requiredFiles = [
  'README.md',
  'CLAUDE.md',
  'AGENTS.md',
  'LICENSE',
  'SECURITY.md',
  'CONTRIBUTING.md',
  'SUPPORT.md',
  'CODE_OF_CONDUCT.md',
  'CHANGELOG.md',
  'THIRD_PARTY_NOTICES.md',
  'pubspec.yaml',
  'analysis_options.yaml',
];

/// The reference pages and the decisions the project starts with.
const requiredDocs = [
  'docs/README.md',
  'docs/overview.md',
  'docs/faq.md',
  'docs/roadmap.md',
  'docs/verify-an-edition.md',
  'docs/editorial-rules.md',
  'docs/ai-use.md',
  'docs/spending-caps.md',
  'docs/privacy-and-security.md',
  'docs/costs.md',
  'docs/architecture.md',
  'docs/edition-format.md',
  'docs/lifelines-and-watchdog.md',
  'docs/audio-and-haptics.md',
  'docs/human-exceptions.md',
  'docs/design-system.md',
  'docs/design-token-pipeline.md',
  'docs/accessibility.md',
  'docs/reader-app.md',
  'docs/website.md',
  'docs/app-store.md',
  'docs/development.md',
  'docs/agent-handoff.md',
  'docs/operations.md',
  'docs/setup/accounts.md',
  'docs/setup/meta-muse-checklist.md',
  'docs/setup/going-public.md',
  'docs/decisions/0000-template.md',
  'docs/decisions/0001-dart-pub-workspace.md',
  'docs/decisions/0002-static-signed-edition-and-hashed-audio.md',
  'docs/decisions/0003-native-swiftui-plus-flutter-harness.md',
  'docs/decisions/0004-cloudflare-free-edge-and-d1.md',
  'docs/decisions/0005-gemini-helium-tts-with-cross-family-audit.md',
  'docs/decisions/0006-modern-2027-design-system.md',
  'docs/decisions/0007-coordinated-two-app-spend-caps.md',
  'docs/decisions/0008-anti-woo-and-non-therapy-safety.md',
  'docs/decisions/0009-dual-modality-haptics-and-dry-audio.md',
  'docs/decisions/0010-equal-triad-product-architecture.md',
  'docs/decisions/0011-jaspr-zero-js-site-and-direct-upload.md',
  'docs/decisions/0012-claude-to-antigravity-handoff.md',
  'docs/decisions/0013-where-the-build-differs-from-the-plan.md',
];

/// Runbooks for the agent that maintains the project.
const requiredSkills = [
  'steadyish-maintainer',
  'steadyish-rule-tuning',
  'steadyish-design-sync',
];

/// Public issue forms.
const requiredIssueForms = [
  'bug_report',
  'closed_grant_or_broken_link',
  'tone_or_woo_flag',
  'accessibility_barrier',
  'task',
];

/// First line of every issue form.
const issueFormWarning =
    'Please leave out personal or health information. Public issues are '
    'visible to everyone.';

List<String> _docsIndex(RepoTree tree) {
  final problems = [
    for (final path in [
      ...requiredFiles,
      ...requiredDocs,
      for (final name in requiredSkills) '.agents/skills/$name/SKILL.md',
      for (final name in requiredIssueForms) '.github/ISSUE_TEMPLATE/$name.yml',
    ])
      if (!tree.has(path)) '$path is missing.',
  ];
  final indexed = {
    for (final link in tree.markdown['docs/README.md']?.links ?? <Located>[])
      _resolve('docs', link.text.split('#').first),
  };
  for (final path in tree.under('docs', '.md')) {
    if (path != 'docs/README.md' && !indexed.contains(path)) {
      problems.add('docs/README.md does not link to $path.');
    }
  }
  var expected = 0;
  for (final path in tree.under('docs/decisions', '.md')) {
    final number = int.tryParse(path.split('/').last.split('-').first) ?? -1;
    if (number != expected) {
      problems.add('$path breaks the numbering. Expected $expected.');
    }
    expected = number + 1;
    if (number == 0) continue;
    final text = tree.text(path);
    for (final part in [
      'Status: ',
      'Date: ',
      '## Context',
      '## Decision',
      '## Consequences',
    ]) {
      if (!text.contains('\n$part')) {
        problems.add('$path has no "${part.trim()}".');
      }
    }
  }
  for (final name in requiredSkills) {
    final path = '.agents/skills/$name/SKILL.md';
    if (!tree.has(path)) continue;
    final text = tree.text(path);
    if (!text.startsWith('---\nname: $name\ndescription: ')) {
      problems.add('$path does not start with its name and description.');
    }
  }
  for (final name in requiredIssueForms) {
    final path = '.github/ISSUE_TEMPLATE/$name.yml';
    if (!tree.has(path)) continue;
    final body = _yaml(tree, path)?['body'];
    final first = body is YamlList && body.isNotEmpty ? '${body.first}' : '';
    if (!first.contains(issueFormWarning)) {
      problems.add('$path does not open with the privacy warning.');
    }
  }
  return problems;
}

// 2. The wiki.

/// Pages of the GitHub wiki.
const wikiPages = [
  '_Sidebar',
  '_Footer',
  'Home',
  'How-Steadyish-works',
  'Underground-lifelines',
  'Fidgety-skeptic-resets',
  'Bandwidth-shield',
  'Autonomous-verification',
  'Rules-explained',
  'AI-and-audio-use',
  'Spending-caps-and-costs',
  'Verify-an-edition',
  'Why-no-analytics',
  'Accessibility',
  'Maintainer-handoff',
  'FAQ',
];

List<String> _wikiStructure(RepoTree tree) {
  final wanted = {for (final name in wikiPages) 'wiki/$name.md'};
  final found = tree.under('wiki').toSet();
  final sidebar = {
    for (final link in tree.markdown['wiki/_Sidebar.md']?.links ?? <Located>[])
      _resolve('wiki', link.text.split('#').first),
  };
  return [
    for (final path in wanted.difference(found)) '$path is missing.',
    for (final path in found.difference(wanted))
      '$path is not one of the sixteen pages.',
    for (final path in wanted.intersection(found)) ...[
      if (!path.startsWith('wiki/_') && !sidebar.contains(path))
        'wiki/_Sidebar.md does not link to $path.',
      if (tree.markdown[path]!.hasTitle)
        '$path starts with a title. GitHub already shows the page name.',
    ],
  ];
}

// 3. Links.

/// Addresses the website and the edition feed answer.
const publicPaths = [
  '/',
  '/field-guide',
  '/methodology',
  '/about',
  '/corrections',
  '/accessibility',
  '/privacy',
  '/support',
  '/edition/v1/latest.json',
  '/.well-known/security.txt',
];

final _codeLink = RegExp(
  r'(?:radiofreelove/steadyish|repositoryUrl\})/(?:blob|tree)/main/'
  r'([\w./#-]*[\w/#-])',
);

List<String> _links(RepoTree tree) {
  final SiteConfig(
    :repositoryUrl,
    :canonicalOrigin,
    :editorialContact,
    :securityContact,
    :privacyContact,
  ) = tree.repo.site;

  String? inRepo(String path, String? anchor) {
    if (!tree.has(path)) return 'does not exist';
    if (anchor == null || anchor.isEmpty) return null;
    final page = tree.markdown[path];
    return page == null || page.anchors.contains(anchor)
        ? null
        : 'has no such heading';
  }

  String? problemWith(String target, String from) {
    final [address, ...rest] = target.split('#');
    final anchor = rest.firstOrNull;
    if (address.isEmpty) return inRepo(from, anchor);
    if (address.startsWith('mailto:')) {
      final mailbox = address.substring(7).split('?').first;
      return {
            editorialContact,
            securityContact,
            privacyContact,
          }.contains(mailbox)
          ? null
          : 'is not one of our mailboxes';
    }
    if (address.startsWith(RegExp('(?:tel|sms):'))) return null;
    if (address.startsWith('http://')) return 'has to be https';
    for (final kind in ['blob', 'tree']) {
      if (address.startsWith('$repositoryUrl/$kind/main/')) {
        return inRepo(
          address.substring('$repositoryUrl/$kind/main/'.length),
          anchor,
        );
      }
    }
    if (address.startsWith('$repositoryUrl/wiki/')) {
      return inRepo(
        'wiki/${address.substring('$repositoryUrl/wiki/'.length)}.md',
        anchor,
      );
    }
    if (address == canonicalOrigin || address.startsWith('$canonicalOrigin/')) {
      final path = address.substring(canonicalOrigin.length);
      return publicPaths.contains(path.isEmpty ? '/' : path)
          ? null
          : 'is not a page of the website';
    }
    if (address.startsWith('https://')) return null;
    final folder = from.contains('/')
        ? from.substring(0, from.lastIndexOf('/'))
        : '';
    final path = _resolve(folder, address);
    return path == null ? 'leaves the repository' : inRepo(path, anchor);
  }

  return [
    for (final MapEntry(key: path, value: page) in tree.markdown.entries)
      for (final link in page.links)
        if (problemWith(link.text, path) case final problem?)
          '$path:${link.line} ${link.text} $problem.',
    for (final path in tree.textFiles)
      if (!path.endsWith('.md') && !_isTest(path))
        for (final (index, line) in tree.text(path).split('\n').indexed)
          for (final match in _codeLink.allMatches(line))
            if (inRepo(
                  match[1]!.split('#').first,
                  match[1]!.contains('#') ? match[1]!.split('#').last : null,
                )
                case final problem?)
              '$path:${index + 1} ${match[1]} $problem.',
  ];
}

/// Joins [address] to [folder] and tidies the dots. Null when it climbs out.
String? _resolve(String folder, String address) {
  final parts = address.startsWith('/') || folder.isEmpty
      ? <String>[]
      : folder.split('/');
  for (final part in address.split('/')) {
    if (part.isEmpty || part == '.') continue;
    if (part != '..') {
      parts.add(part);
    } else if (parts.isEmpty) {
      return null;
    } else {
      parts.removeLast();
    }
  }
  return parts.join('/');
}

bool _isTest(String path) =>
    path.contains('/test/') || path.startsWith('ios/SteadyishTests/');

// 4. Examples that run.

/// What the rules say about [sentence], in the words the wiki uses.
String verdictInWords(String sentence) {
  final numbers = {
    for (final finding in RuleEngine.checkSentence(sentence))
      finding.rule.number,
  }.toList()..sort();
  return switch (numbers) {
    [] => 'Passes',
    [final only] => 'Stopped by rule $only',
    [...final first, final last] =>
      'Stopped by rules ${first.join(', ')} and $last',
  };
}

final _exampleRow = RegExp(
  r'^\| (.+) \| (Passes|Stopped by rules? [\d, and]+) \|$',
);

List<String> _wikiExamples(RepoTree tree) {
  const path = 'wiki/Rules-explained.md';
  if (!tree.has(path)) return ['$path is missing.'];
  final problems = <String>[];
  final shown = <int>{};
  for (final (index, line) in tree.text(path).split('\n').indexed) {
    final row = _exampleRow.firstMatch(line);
    if (row == null) continue;
    final truth = verdictInWords(row[1]!);
    if (truth != row[2]) {
      problems.add('$path:${index + 1} says "${row[2]}". It is "$truth".');
    }
    shown.addAll(RegExp(r'\d+').allMatches(truth).map((m) => int.parse(m[0]!)));
  }
  final silent = [
    for (final rule in RuleId.values)
      if (rule.group == RuleGroup.tone && !shown.contains(rule.number))
        rule.number,
  ];
  if (silent.isNotEmpty) {
    problems.add('$path: No example for rules ${silent.join(', ')}.');
  }
  return problems;
}

// 5. Words.

/// Rules that documentation may break, because it has to say what the app
/// refuses to do.
const _notForDocs = {
  RuleId.geriatricFramingMismatch,
  RuleId.unsolicitedMedicalAdvice,
  RuleId.therapyOrDiagnosisClaim,
  RuleId.crisisBypassUnsafe,
  RuleId.formStreakOrGuiltCopy,
};

const _typography = {
  RuleId.formLongDash,
  RuleId.formCurlyQuote,
  RuleId.formEmojiBanned,
};

final _summaries = {for (final rule in RuleId.values) rule.summary};

/// A table row without the cells that quote a rule's own summary. "No miracle
/// cures" would otherwise break the rule it describes.
String _withoutSummaries(String block) => block.startsWith('|')
    ? block
          .split('|')
          .where((cell) => !_summaries.contains(cell.trim()))
          .join('|')
    : block;

List<String> _houseStyle(RepoTree tree) {
  bool isProse(String path) =>
      path.endsWith('.md') && !path.startsWith('prompts/');
  bool isListedElsewhere(String path) =>
      path.startsWith('prompts/') ||
      path.endsWith('OFL.txt') ||
      path == 'LICENSE' ||
      path.startsWith('test_vectors/') ||
      _isTest(path);
  return [
    for (final MapEntry(key: path, value: page) in tree.markdown.entries)
      if (isProse(path))
        for (final block in page.blocks)
          // The example table is meant to break the rules.
          if (path != 'wiki/Rules-explained.md' || !block.text.startsWith('|'))
            for (final finding in RuleEngine.checkSentence(
              _withoutSummaries(block.text),
            ))
              if (!_notForDocs.contains(finding.rule))
                '$path:${block.line} rule ${finding.rule.number}, '
                    '${finding.rule.summary} ${finding.detail}',
    for (final path in tree.textFiles)
      if (!path.endsWith('.md') && !isListedElsewhere(path))
        for (final (index, line) in tree.text(path).split('\n').indexed)
          for (final finding in RuleEngine.checkSentence(line))
            if (_typography.contains(finding.rule))
              '$path:${index + 1} ${finding.rule.summary} ${finding.detail}',
  ];
}

// 6. One source for every platform.

const _sharedCopy = ['dedicationHeader', 'dedicationBody', 'companionNod'];

Future<List<String>> _codegenParity(RepoTree tree) async => [
  for (final path in await staleFiles(tree.repo))
    '$path is out of date. Run: dart run steadyish_engine codegen',
  for (final (folder, suffix) in [
    ('apps/steadyish_site/lib', '.dart'),
    ('apps/steadyish_flutter/lib', '.dart'),
    ('ios/Steadyish/Views', '.swift'),
  ])
    for (final name in _sharedCopy)
      if (!tree
          .under(folder, suffix)
          .any((path) => tree.text(path).contains('AppCopy.$name')))
        '$folder does not show AppCopy.$name.',
  if (!tree.has('README.md') ||
      !tree.text('README.md').contains('readchairside.com'))
    'README.md does not say "readchairside.com".',
];

// 7. Numbers in the docs match the config.

/// App Store Connect limits, in characters unless the name says bytes.
const _listingLimits = {
  'name': 30,
  'subtitle': 30,
  'promotional_text': 170,
  'keywords': 100,
  'description': 4000,
  'whats_new': 4000,
  'review_notes': 4000,
};

Future<List<String>> _configParity(RepoTree tree) async {
  final repo = tree.repo;
  final problems = <String>[];
  void attempt(String path, void Function() read) {
    try {
      read();
    } on WireFormatException catch (e) {
      problems.add('$path: ${e.path} ${e.message}');
    }
  }

  attempt('config/ai_models.json', () {
    if (repo.models.caps.monthlyHardStopMicroUsd > 10000000) {
      problems.add(
        'config/ai_models.json: the month may cost ten dollars at most.',
      );
    }
  });
  attempt('config/lifelines_seed.json', () => repo.seed);
  attempt('config/edition_keys.json', () => repo.keyring);
  attempt('config/sources.json', () => repo.sources);
  if (problems.isNotEmpty) return problems;

  const listingPath = 'config/app_store_listing.json';
  if (!tree.has(listingPath)) {
    problems.add('$listingPath is missing.');
  } else {
    final listing = JsonReader(repo.json(listingPath), r'$');
    attempt(listingPath, () {
      for (final MapEntry(key: name, value: limit) in _listingLimits.entries) {
        final value = listing.string(name, maxLength: 100000);
        final length = name == 'keywords' || name == 'review_notes'
            ? utf8.encode(value).length
            : value.length;
        if (length > limit) {
          problems.add('$listingPath: $name is $length long. Limit $limit.');
        }
      }
      for (final name in [
        'support_url',
        'marketing_url',
        'privacy_policy_url',
      ]) {
        final path = listing
            .httpsUrl(name)
            .replaceFirst(repo.site.canonicalOrigin, '');
        if (!publicPaths.contains(path)) {
          problems.add('$listingPath: $name is not a page of the website.');
        }
      }
      if (listing.string('name', maxLength: 100) != repo.site.appStoreName ||
          listing.string('subtitle', maxLength: 100) !=
              repo.site.appStoreSubtitle) {
        problems.add('$listingPath: the name differs from config/site.json.');
      }
    });
  }

  final requiredChecks = <String>[];
  const branchProtectionPath = 'config/branch_protection.json';
  if (!tree.has(branchProtectionPath)) {
    problems.add('$branchProtectionPath is missing.');
  } else {
    attempt(branchProtectionPath, () {
      final policy = JsonReader(repo.json(branchProtectionPath), r'$');
      final repository = policy.string('repository', maxLength: 120);
      if ('https://github.com/$repository' != repo.site.repositoryUrl) {
        problems.add(
          '$branchProtectionPath: repository differs from config/site.json.',
        );
      }
      policy.integer('ruleset_id', min: 1, max: 1 << 50);
      final ruleset = policy.object('ruleset');
      ruleset.string('name', maxLength: 100);
      ruleset.constant('target', 'branch');
      ruleset.constant('enforcement', 'active');
      final includes = ruleset
          .object('conditions')
          .object('ref_name')
          .strings('include', min: 1, max: 20);
      if (!includes.contains('refs/heads/main')) {
        problems.add('$branchProtectionPath: must target refs/heads/main.');
      }
      var hasAdminPrBypass = false;
      for (final actor in ruleset.objects('bypass_actors', min: 1, max: 20)) {
        final actorId = actor.integer('actor_id', min: 1, max: 1 << 50);
        final actorType = actor.string('actor_type', maxLength: 40);
        final bypassMode = actor.string('bypass_mode', maxLength: 40);
        if (actorType == 'RepositoryRole' &&
            actorId == 5 &&
            bypassMode == 'pull_request') {
          hasAdminPrBypass = true;
        }
      }
      if (!hasAdminPrBypass) {
        problems.add(
          '$branchProtectionPath: must include a Repository Admin '
          'pull_request bypass actor.',
        );
      }
      var hasPullRequest = false;
      var hasStatusChecks = false;
      for (final rule in ruleset.objects('rules', min: 1, max: 20)) {
        final type = rule.string('type', maxLength: 60);
        if (type == 'pull_request') {
          hasPullRequest = true;
          final params = rule.object('parameters');
          if (params.integer(
                'required_approving_review_count',
                min: 0,
                max: 10,
              ) <
              1) {
            problems.add(
              '$branchProtectionPath: required_approving_review_count '
              'must be at least 1.',
            );
          }
          if (!params.boolean('require_code_owner_review')) {
            problems.add(
              '$branchProtectionPath: require_code_owner_review must be true.',
            );
          }
          if (!params.boolean('dismiss_stale_reviews_on_push')) {
            problems.add(
              '$branchProtectionPath: dismiss_stale_reviews_on_push '
              'must be true.',
            );
          }
        } else if (type == 'required_status_checks') {
          hasStatusChecks = true;
          final params = rule.object('parameters');
          if (!params.boolean('strict_required_status_checks_policy')) {
            problems.add(
              '$branchProtectionPath: strict_required_status_checks_policy '
              'must be true.',
            );
          }
          for (final check in params.objects(
            'required_status_checks',
            min: 1,
            max: 20,
          )) {
            requiredChecks.add(check.string('context', maxLength: 120));
            check.integer('integration_id', min: 1, max: 1 << 50);
          }
        }
      }
      if (!hasPullRequest) {
        problems.add('$branchProtectionPath: missing pull_request rule.');
      }
      if (!hasStatusChecks) {
        problems.add(
          '$branchProtectionPath: missing required_status_checks rule.',
        );
      }
    });
  }

  const checkWorkflows = [
    '.github/workflows/ci.yml',
    '.github/workflows/ios-ci-release.yml',
  ];
  if (requiredChecks.isNotEmpty && checkWorkflows.any(tree.has)) {
    final jobNames = _workflowJobNames(tree, checkWorkflows);
    for (final context in requiredChecks) {
      if (!jobNames.contains(context)) {
        problems.add(
          '$branchProtectionPath: required check "$context" does not match '
          'any job name in ${checkWorkflows.join(' or ')}.',
        );
      }
    }
  }

  for (final MapEntry(key: path, value: facts) in _docFacts(
    tree,
    requiredChecks,
  ).entries) {
    if (!tree.has(path)) continue;
    final text = tree.text(path);
    for (final fact in facts) {
      if (!text.contains(fact)) problems.add('$path does not mention $fact.');
    }
  }
  return problems;
}

Set<String> _workflowJobNames(RepoTree tree, List<String> paths) {
  final names = <String>{};
  for (final path in paths) {
    if (!tree.has(path)) continue;
    final jobs = _yaml(tree, path)?['jobs'];
    if (jobs is! YamlMap) continue;
    for (final MapEntry(key: id, value: job) in jobs.entries) {
      if (job is! YamlMap) continue;
      final name = job['name'];
      if (name is String) {
        if (!name.contains(r'${{')) {
          names.add(name);
        } else {
          for (final match in RegExp(r"'([^']+)'").allMatches(name)) {
            names.add(match[1]!);
          }
        }
      } else {
        names.add('$id');
      }
    }
  }
  return names;
}

/// What each page has to say, read from the config.
Map<String, Iterable<String>> _docFacts(
  RepoTree tree,
  List<String> requiredChecks,
) {
  final repo = tree.repo;
  final AiModels(
    :caps,
    :triage,
    :draft,
    :voice,
    :auditQuotes,
    :auditSkepticSafety,
  ) = repo.models;
  final money = {
    for (final amount in [
      caps.perCallHeliumMicroUsd,
      caps.perCallTtsMicroUsd,
      caps.dailyHardStopMicroUsd,
      caps.bootstrapDayHardStopMicroUsd,
      caps.monthlyWarnMicroUsd,
      caps.monthlyHardStopMicroUsd,
    ])
      formatMicroUsd(amount),
  };
  final models = {
    triage.modelId,
    draft.modelId,
    voice.modelId,
    for (final auditor in [auditQuotes, auditSkepticSafety]) ...[
      auditor.primary.modelId,
      auditor.fallback.modelId,
    ],
  };
  final programs = repo.seed.lifelines.map((p) => p.name);
  final SiteConfig(:cloudflare) = repo.site;
  return {
    'AGENTS.md': [
      repo.site.canonicalOrigin,
      repo.site.previewOrigin,
      repo.site.iosBundleId,
      repo.site.gcpProjectId,
      cloudflare.accountId,
      cloudflare.siteWorker,
      cloudflare.editionWorker,
      cloudflare.d1DatabaseName,
      cloudflare.d1DatabaseId,
      for (final id in repo.keyring.keys.keys) '`$id`',
      formatMicroUsd(caps.monthlyHardStopMicroUsd),
    ],
    'docs/spending-caps.md': money,
    'wiki/Spending-caps-and-costs.md': money,
    'docs/ai-use.md': models,
    'wiki/AI-and-audio-use.md': models,
    'docs/editorial-rules.md': [
      for (final rule in RuleId.values)
        '| ${rule.number} | `${rule.name}` | ${rule.summary} |',
    ],
    'wiki/Rules-explained.md': [
      for (final rule in RuleId.values) '| ${rule.number} | ${rule.summary} |',
    ],
    'docs/lifelines-and-watchdog.md': programs,
    'wiki/Underground-lifelines.md': programs,
    'wiki/Fidgety-skeptic-resets.md': repo.seed.resets.map((r) => r.title),
    'docs/website.md': publicPaths.map((path) => '`$path`'),
    'docs/setup/accounts.md': [
      for (final context in requiredChecks) '`$context`',
      'up-to-date',
      'CODEOWNERS',
      'approving review',
      'stale reviews dismissed',
    ],
    'docs/operations.md': [
      'tool/branch_protection.sh --check',
      for (final path in tree.under('.github/workflows', '.yml')) ...[
        path.split('/').last,
        for (final match in RegExp(
          "cron: ['\"]([^'\"]+)['\"]",
        ).allMatches(tree.text(path)))
          '`${match[1]}`',
      ],
    ],
  };
}

// 8. Things that never belong here.

final _secrets = {
  'a private key': RegExp(
    r'-----BEGIN [A-Z ]*PRIVATE KEY-----(?:\s|\\n)*[A-Za-z0-9+/=]{20,}',
  ),
  'a Google API key': RegExp(r'\bAIza[0-9A-Za-z_-]{35}'),
  'a GitHub token': RegExp(r'\b(?:gh[pousr]_|github_pat_)[0-9A-Za-z_]{30,}'),
  'an AWS key': RegExp(r'\bAKIA[0-9A-Z]{16}\b'),
};

final _bannedCode = {
  'a key in an address': RegExp(r'[?&]key='),
  'a model call that lets Google keep the text': RegExp(
    r'''["']store["']\s*:\s*true''',
  ),
};

final _bannedVendors = RegExp(
  r'firebase|crashlytics|google-?analytics|googletagmanager|\bgtag\('
  r'|mixpanel|amplitude[_.-](?:flutter|swift|com)|appsflyer|segment\.io'
  r'|sentry[_.-](?:flutter|io|cocoa)|fonts\.g(?:oogleapis|static)\.com',
  caseSensitive: false,
);

final _bannedFiles = RegExp(
  r'\.(?:m4a|wav|aac|mp3|pem|p8|p12|key|mobileprovision|keystore|jks)$'
  r'|(?:^|/)(?:android|Package\.swift|Podfile|Cartfile|package\.json)(?:/|$)'
  // Flutter writes these when its tests start from the top folder.
  r'|(?:^|/)ios/(?:Flutter|Runner)/',
);

const _selfPath = 'packages/steadyish_engine/lib/src/check/repo_checks.dart';

List<String> _bannedThings(RepoTree tree) => [
  for (final path in tree.paths) ...[
    if (_bannedFiles.hasMatch(path)) '$path does not belong in git.',
    if (tree.repo.file(path).lengthSync() > 1500000)
      '$path is larger than 1.5 MB.',
  ],
  for (final path in tree.textFiles)
    if (path != _selfPath)
      for (final MapEntry(key: what, value: pattern) in {
        ..._secrets,
        if (!path.endsWith('.md') && !_isTest(path)) ...{
          ..._bannedCode,
          'a vendor we do not use': _bannedVendors,
        },
      }.entries)
        for (final match in pattern.allMatches(tree.text(path)))
          '$path:${'\n'.allMatches(tree.text(path).substring(0, match.start)).length + 1} '
              'holds $what.',
  if (tree.has('ios/project.yml') &&
      _yaml(tree, 'ios/project.yml')?['packages'] != null)
    'ios/project.yml adds a Swift package.',
];

// 9. Workflows.

/// Every workflow, and no other.
const requiredWorkflows = [
  'ci.yml',
  'wiki-sync.yml',
  'bootstrap-audio.yml',
  'daily-drop.yml',
  'grant-watchdog.yml',
  'spend-watchdog.yml',
  'editorial-override.yml',
  'site-deploy.yml',
  'ios-ci-release.yml',
];

const _paidLane = 'steadyish-gemini-spend';

final _pinned = RegExp(r'^[\w.-]+/[\w./-]+@[0-9a-f]{40}$');

List<String> _workflows(RepoTree tree) {
  final problems = <String>[
    for (final name in requiredWorkflows)
      if (!tree.has('.github/workflows/$name')) '$name is missing.',
    for (final path in tree.under('.github/workflows'))
      if (!requiredWorkflows.contains(path.split('/').last))
        '$path is not one of the nine workflows.',
    if (tree.has('.github/trial')) '.github/trial has to go.',
  ];
  for (final path in tree.under('.github', '.yml')) {
    final text = tree.text(path);
    if (text.contains('macos-26-intel')) {
      problems.add('$path uses macos-26-intel, which is many times slower.');
    }
    for (final (index, line) in text.split('\n').indexed) {
      final at = '$path:${index + 1}';
      if (RegExp(r'\bcut\b.*\|\s*head\b').hasMatch(line)) {
        problems.add('$at pipes cut into head, which fails under pipefail.');
      }
      final use = RegExp(r'^\s*(?:-\s+)?uses:\s+(\S+)(?:\s+#\s*(\S+))?')
          .firstMatch(line);
      if (use == null || use[1]!.startsWith('./')) continue;
      if (!_pinned.hasMatch(use[1]!)) {
        problems.add('$at ${use[1]} is not pinned to a full commit.');
      } else if (!(use[2] ?? '').startsWith('v')) {
        problems.add('$at does not say which version the commit is.');
      }
    }
  }
  for (final path in tree.under('.github/workflows', '.yml')) {
    if (_yaml(tree, path) case final flow?) {
      problems.addAll(_oneWorkflow(path, flow));
    } else {
      problems.add('$path is not a YAML map.');
    }
  }
  for (final path in tree.under('.github/actions', '.yml')) {
    final runs = _yaml(tree, path)?['runs'];
    if (runs is YamlMap) problems.addAll(_steps(path, runs['steps']));
  }
  return problems;
}

Iterable<String> _oneWorkflow(String path, YamlMap flow) sync* {
  if (jsonEncode(flow['permissions']) != '{"contents":"read"}') {
    yield '$path needs top-level permissions of contents: read and no more.';
  }
  if ('${flow['on']}'.contains('pull_request_target')) {
    yield '$path runs on pull_request_target, which hands out secrets.';
  }
  final jobs = flow['jobs'];
  if (jobs is! YamlMap) return;
  for (final MapEntry(key: name, value: job) in jobs.entries) {
    if (job is! YamlMap) continue;
    final at = '$path, job $name';
    if (job['permissions'] case final YamlMap extra) {
      for (final MapEntry(:key, :value) in extra.entries) {
        final fine = switch ((key, value)) {
          (_, 'read') || ('issues', 'write') => true,
          ('contents', 'write') => path.endsWith('/wiki-sync.yml'),
          _ => false,
        };
        if (!fine) yield '$at asks for $key: $value.';
      }
    }
    final minutes = job['timeout-minutes'];
    if (minutes is! int) yield '$at has no timeout-minutes.';
    final text = jsonEncode(job);
    if (text.contains('secrets.') && job['environment'] == null) {
      yield '$at uses a secret outside an environment.';
    }
    if (text.contains('secrets.GEMINI_API_KEY')) {
      final lane = job['concurrency'] ?? flow['concurrency'];
      if (lane is! YamlMap ||
          lane['group'] != _paidLane ||
          lane['cancel-in-progress'] != false) {
        yield '$at spends money outside the $_paidLane lane.';
      }
      if (minutes is! int || minutes > 12) {
        yield '$at spends money and may run past 12 minutes.';
      }
    }
    yield* _steps(at, job['steps']);
  }
}

Iterable<String> _steps(String at, Object? steps) sync* {
  if (steps is! YamlList) return;
  for (final step in steps.whereType<YamlMap>()) {
    if ('${step['run'] ?? ''}'.contains(r'${{')) {
      yield '$at puts an expression inside a script. Pass it through env.';
    }
    if ('${step['uses'] ?? ''}'.startsWith('actions/checkout@')) {
      final options = step['with'];
      if (options is! YamlMap || options['persist-credentials'] != false) {
        yield '$at checks out without persist-credentials: false.';
      }
    }
  }
}

YamlMap? _yaml(RepoTree tree, String path) {
  try {
    final value = loadYaml(tree.text(path));
    return value is YamlMap ? value : null;
  } on YamlException {
    return null;
  }
}

// 10. Fonts and notices.

List<String> _fonts(RepoTree tree) {
  const folder = 'assets/fonts';
  final notices = tree.has('THIRD_PARTY_NOTICES.md')
      ? tree.text('THIRD_PARTY_NOTICES.md')
      : '';
  final problems = <String>[];
  void inNotices(String words) {
    if (!notices.contains(words)) {
      problems.add('THIRD_PARTY_NOTICES.md does not mention $words.');
    }
  }

  final listed = <String>{};
  for (final font in JsonReader(
    tree.repo.json('$folder/fonts.json'),
    'fonts.json',
  ).objects('fonts', min: 1, max: 10)) {
    inNotices(font.string('family', maxLength: 80));
    inNotices(font.string('copyright', maxLength: 300));
    final license = font.string('license_file', maxLength: 80);
    if (!tree.has('$folder/$license')) {
      problems.add('$folder/$license is missing.');
    }
    for (final file in font.objects('files', min: 1, max: 4)) {
      final path = '$folder/${file.string('path', maxLength: 120)}';
      final digest = file.string('sha256', maxLength: 64);
      listed.add(path);
      inNotices(digest);
      if (!tree.has(path)) {
        problems.add('$path is missing.');
      } else if ('${sha256.convert(tree.repo.file(path).readAsBytesSync())}' !=
          digest) {
        problems.add('$path does not match its digest in fonts.json.');
      }
    }
  }
  for (final path in tree.paths) {
    if (RegExp(r'\.(?:ttf|otf|woff2?)$').hasMatch(path) &&
        !listed.contains(path)) {
      problems.add('$path is not listed in fonts.json.');
    }
  }
  inNotices('zero third-party Swift packages');
  final packages = <String>{
    for (final path in tree.paths)
      if (path.endsWith('pubspec.yaml'))
        for (final group in ['dependencies', 'dev_dependencies'])
          if (_yaml(tree, path)?[group] case final YamlMap wanted)
            for (final MapEntry(:key, :value) in wanted.entries)
              if (value is! YamlMap && !'$key'.startsWith('steadyish_')) '$key',
  };
  packages.map((name) => '`$name`').forEach(inNotices);
  return problems;
}
