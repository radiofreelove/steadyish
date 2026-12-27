import 'dart:convert';

import 'package:steadyish_core/steadyish_core.dart';
import 'package:steadyish_engine/steadyish_engine.dart';
import 'package:test/test.dart';

import 'support/fake_cloud.dart';
import 'support/small_repo.dart';

/// Each check gets a small repository that passes and then loses one thing.
void main() {
  Future<List<String>> run(String name, RepoTree tree) async =>
      repoChecks[name]!(tree);

  test('there are ten checks, in the agreed order', () {
    expect(repoChecks.keys, [
      'docs_index_coverage',
      'wiki_structure_and_sidebar',
      'markdown_link_and_anchor_integrity',
      'wiki_examples_live_test',
      'house_style_and_anti_woo_docs',
      'design_token_and_swift_codegen_parity',
      'config_and_doc_parity',
      'zero_banned_vendors_and_secrets',
      'workflow_sha_pinning_and_permissions',
      'fonts_and_notices_integrity',
    ]);
  });

  group('docs_index_coverage', () {
    Map<String, String> complete() => {
      for (final path in requiredFiles) path: 'text\n',
      for (final path in requiredDocs)
        if (path != 'docs/README.md') path: '# Title\n\nWords.\n',
      for (final path in requiredDocs)
        if (path.startsWith('docs/decisions/')) path: _decision,
      for (final name in requiredSkills)
        '.agents/skills/$name/SKILL.md':
            '---\nname: $name\ndescription: What it does.\n---\n\n# Title\n',
      for (final name in requiredIssueForms)
        '.github/ISSUE_TEMPLATE/$name.yml':
            'name: A form\nbody:\n  - type: markdown\n    attributes:\n'
            '      value: |\n        $issueFormWarning\n',
      'docs/README.md': [
        for (final path in requiredDocs)
          if (path != 'docs/README.md') '- [Page](${path.substring(5)})',
      ].join('\n'),
    };

    Future<String> problems(Map<String, String> files) async =>
        (await run('docs_index_coverage', smallRepo(files))).join('\n');

    test('passes when everything exists and is listed', () async {
      expect(await problems(complete()), isEmpty);
    });

    test('names a page the index forgot', () async {
      final files = complete()..['docs/extra.md'] = '# Extra\n';
      expect(await problems(files), contains('docs/extra.md'));
    });

    test('names a file that is missing', () async {
      final files = complete()..remove('SECURITY.md');
      expect(await problems(files), contains('SECURITY.md'));
    });

    test('a decision needs its date, status and three sections', () async {
      final files = complete()
        ..['docs/decisions/0001-dart-pub-workspace.md'] =
            '# 1. Title\n\nStatus: accepted\n\n## Context\n\n## Decision\n';
      final found = await problems(files);
      expect(found, contains('Date'));
      expect(found, contains('Consequences'));
    });

    test('decision numbers have no gaps', () async {
      final files = complete()
        ..['docs/decisions/0020-later.md'] = _decision
        ..update('docs/README.md', (s) => '$s\n- [x](decisions/0020-later.md)');
      expect(await problems(files), contains('0020'));
    });

    test('an issue form opens with the privacy warning', () async {
      final files = complete()
        ..['.github/ISSUE_TEMPLATE/bug_report.yml'] = 'name: Bug\nbody: []\n';
      expect(await problems(files), contains('bug_report.yml'));
    });

    test('a skill says its own name', () async {
      final name = requiredSkills.first;
      final files = complete()
        ..['.agents/skills/$name/SKILL.md'] =
            '---\nname: other\ndescription: x\n---\n';
      expect(await problems(files), contains(name));
    });
  });

  group('wiki_structure_and_sidebar', () {
    Map<String, String> complete() => {
      for (final name in wikiPages) 'wiki/$name.md': 'Words.\n',
      'wiki/_Sidebar.md': [
        for (final name in wikiPages)
          if (!name.startsWith('_')) '- [Page]($name.md)',
      ].join('\n'),
    };
    Future<String> problems(Map<String, String> files) async =>
        (await run('wiki_structure_and_sidebar', smallRepo(files))).join('\n');

    test('passes with the sixteen pages', () async {
      expect(wikiPages, hasLength(16));
      expect(await problems(complete()), isEmpty);
    });

    test('finds missing, extra and nested pages', () async {
      final files = complete()
        ..remove('wiki/FAQ.md')
        ..['wiki/Surprise.md'] = 'x'
        ..['wiki/more/Deep.md'] = 'x';
      final found = await problems(files);
      expect(found, contains('FAQ'));
      expect(found, contains('Surprise'));
      expect(found, contains('Deep'));
    });

    test('finds a page the sidebar forgot', () async {
      final files = complete()..['wiki/_Sidebar.md'] = '- [Home](Home.md)\n';
      expect(await problems(files), contains('Accessibility'));
    });

    test('a page has no title of its own, GitHub adds one', () async {
      final files = complete()..['wiki/FAQ.md'] = '# FAQ\n\nWords.\n';
      expect(await problems(files), contains('FAQ'));
    });
  });

  group('markdown_link_and_anchor_integrity', () {
    Future<List<String>> problems(Map<String, String> files) => run(
      'markdown_link_and_anchor_integrity',
      smallRepo({'config/site.json': repo.text('config/site.json'), ...files}),
    );

    test('passes for links that lead somewhere', () async {
      expect(
        await problems({
          'README.md':
              '# Read me\n\n## The odd one, out\n\n'
              '[a](docs/a.md) [b](docs/a.md#two-words) [c](#the-odd-one-out) '
              '[folder](docs) [site](https://readsteadyish.com/methodology) '
              '[file](https://github.com/radiofreelove/steadyish/blob/main/docs/a.md#two-words) '
              '[wiki](https://github.com/radiofreelove/steadyish/wiki/Home) '
              '[mail](mailto:editorial@readsteadyish.com) '
              '[web](https://example.org/page) `[not](a-link.md)`\n\n'
              '```\n[nor](this.md)\n```\n',
          'docs/a.md':
              '# A\n\n## Two words\n\n## Two words\n\n'
              '[up](../README.md) [second](#two-words-1)\n',
          'wiki/Home.md': '[a](../docs/a.md)\n',
        }),
        isEmpty,
      );
    });

    for (final (what, link) in [
      ('a missing file', 'docs/gone.md'),
      ('a missing heading', '#nowhere'),
      ('a missing heading in another file', 'docs/a.md#nowhere'),
      ('a plain http address', 'http://example.org/'),
      ('a page the website does not have', 'https://readsteadyish.com/shop'),
      (
        'a file that is not in the repository',
        'https://github.com/radiofreelove/steadyish/blob/main/nope.md',
      ),
      (
        'a wiki page that does not exist',
        'https://github.com/radiofreelove/steadyish/wiki/Nope',
      ),
      ('a stranger\'s mailbox', 'mailto:someone@example.org'),
      ('a way out of the repository', '../../etc/passwd'),
    ]) {
      test('finds $what', () async {
        final found = await problems({
          'README.md': '# Read me\n\nSee [this]($link).\n',
          'docs/a.md': '# A\n',
        });
        expect(found.single, startsWith('README.md:3'));
      });
    }

    test('follows links in code comments too', () async {
      final found = await problems({
        'lib/a.dart':
            '// https://github.com/radiofreelove/steadyish/blob/main/gone.md\n',
      });
      expect(found.single, startsWith('lib/a.dart:1'));
    });

    test(
      'checks code links across clean and matching files with line numbers',
      () async {
        final found = await problems({
          'docs/ok.md': '# Ok\n\n## Real heading\n',
          'lib/clean.dart': 'const note = "no repo links here";\n',
          'lib/direct.dart':
              '// line 1\n'
              '// https://github.com/radiofreelove/steadyish/blob/main/docs/ok.md#real-heading\n'
              '// https://github.com/radiofreelove/steadyish/blob/main/docs/ok.md#missing\n',
          'lib/template.dart':
              'const a = 1;\n'
              'const b = r"\${repositoryUrl}/tree/main/missing/folder";\n',
        });
        expect(found, [
          'lib/direct.dart:3 docs/ok.md#missing has no such heading.',
          'lib/template.dart:2 missing/folder does not exist.',
        ]);
      },
    );
  });

  group('wiki_examples_live_test', () {
    Future<List<String>> problems(String table) => run(
      'wiki_examples_live_test',
      smallRepo({'wiki/Rules-explained.md': table}),
    );
    const head = '| Sentence | What happens |\n| --- | --- |\n';

    test('compares each example with the real rules', () async {
      final found = await problems(
        '$head'
        '| The form took me ten minutes. | Passes |\n'
        '| Stay strong, warrior. | Stopped by rules 25 and 26 |\n',
      );
      // Both rows are right, so the only complaint is about missing rules.
      expect(found.single, contains('No example for rules'));
    });

    test('names an example that is wrong', () async {
      final found = await problems(
        '$head'
        '| Stay strong, warrior. | Passes |\n'
        '| The form took me ten minutes. | Stopped by rule 23 |\n',
      );
      expect(found.first, contains('Stopped by rules 25 and 26'));
      expect(found[1], contains('Passes'));
    });

    test('notices when the table is gone', () async {
      expect(await problems('Words.\n'), isNotEmpty);
    });
  });

  group('house_style_and_anti_woo_docs', () {
    Future<List<String>> problems(String text, {String path = 'README.md'}) =>
        run('house_style_and_anti_woo_docs', smallRepo({path: text}));

    test('passes plain writing, and banned words shown as code', () async {
      expect(
        await problems(
          'The card says `stay strong!` and the rule says no.\n\n'
          '```sh\n! grep x "a" && echo done\n```\n\n'
          '![Banner](docs/a.png)\n\n<!-- a note! -->\n',
        ),
        isEmpty,
      );
    });

    for (final (what, text) in [
      ('an exclamation mark', 'Welcome to the project!'),
      ('a long dash', 'It works \u2014 mostly.'),
      ('a curly quote', 'It\u2019s fine.'),
      ('an emoji', 'Shipped \u{1F389}'),
      ('a placeholder', 'TODO: write this.'),
      ('pep talk', 'Stay strong, everyone.'),
      ('woo split over two lines', 'Trust the\nuniverse on this one.'),
      ('hype', 'A revolutionary way to breathe.'),
    ]) {
      test('finds $what', () async {
        expect(await problems('Fine.\n\n$text\n'), isNotEmpty);
      });
    }

    test('says which line', () async {
      final found = await problems('Fine.\n\nStay strong, everyone.\n');
      expect(found.single, startsWith('README.md:3'));
    });

    test(
      'a table may say what a rule stops, in the words of the rule',
      () async {
        const head = '| Rule | What it does |\n| --- | --- |\n';
        expect(await problems('$head| 23 | No miracle cures. |\n'), isEmpty);
        expect(
          await problems('$head| 23 | Our miracle cures work. |\n'),
          hasLength(1),
        );
        expect(await problems('No miracle cures.\n'), hasLength(1));
      },
    );

    test(
      'skips documentation-excluded rules while keeping other prose rules',
      () async {
        final found = await problems(
          'If you want to kill yourself, this cures anxiety for elderly '
          'caregivers. Skip tonight\'s dose and keep your streak.\n\n'
          'Stay strong, everyone.\n',
        );
        expect(found, [
          'README.md:3 rule ${RuleId.toxicPositivityReason.number}, '
              '${RuleId.toxicPositivityReason.summary} "Stay strong"',
        ]);
      },
    );

    test('leaves the prompts alone, because they list banned words', () async {
      expect(
        await problems('Never write stay strong.\n', path: 'prompts/a.v1.md'),
        isEmpty,
      );
    });

    test('checks code for dashes and curly quotes, not for tone', () async {
      expect(await problems('// Ends here!\n', path: 'lib/a.dart'), isEmpty);
      expect(
        await problems('// Ends \u2013 here\n', path: 'lib/a.dart'),
        hasLength(1),
      );
      expect(
        await problems('// Say \u201Cno\u201D\n', path: 'lib/a.dart'),
        hasLength(1),
      );
      expect(
        await problems('// Sparkle \u{1F600}\n', path: 'lib/a.dart'),
        hasLength(1),
      );
    });

    test(
      'reports multi-line numbers and multiple findings on one code line',
      () async {
        final found = await problems(
          '// Clean line\n'
          '// Both \u2014 and \u201Cquote\u201D and \u{1F600}\n'
          '// Another clean line\n'
          '// Line four \u2013 dash\n',
          path: 'lib/a.dart',
        );
        expect(found, [
          'lib/a.dart:2 ${RuleId.formLongDash.summary} "\u2014"',
          'lib/a.dart:2 ${RuleId.formCurlyQuote.summary} "\u201C"',
          'lib/a.dart:2 ${RuleId.formEmojiBanned.summary} "\u{1F600}"',
          'lib/a.dart:4 ${RuleId.formLongDash.summary} "\u2013"',
        ]);
      },
    );
  });

  group('design_token_and_swift_codegen_parity', () {
    const generated = [
      'config',
      'test_vectors',
      'apps/steadyish_flutter/lib/src/generated',
      'apps/steadyish_site/web/icon.svg',
      'apps/steadyish_site/web/styles/tokens.g.css',
      'assets/brand',
      'ios/Steadyish/Generated',
      'ios/Steadyish/Resources/seed_edition.json',
    ];
    const said =
        'AppCopy.dedicationHeader AppCopy.dedicationBody AppCopy.companionNod';
    const surfaces = {
      'README.md': 'readchairside.com\n',
      'apps/steadyish_site/lib/about.dart': '// $said',
      'apps/steadyish_flutter/lib/about.dart': '// $said',
      'ios/Steadyish/Views/AboutSheet.swift': '// $said',
    };
    Future<String> problems(Map<String, String> files) async => (await run(
      'design_token_and_swift_codegen_parity',
      smallRepo(files, copied: generated),
    )).join('\n');

    test('passes when nothing is stale', () async {
      expect(await problems(surfaces), isEmpty);
    });

    test('finds a generated file somebody edited', () async {
      expect(
        await problems({
          ...surfaces,
          'ios/Steadyish/Generated/SteadyishContract.swift': '// mine now\n',
        }),
        contains('SteadyishContract.swift'),
      );
    });

    test('finds a screen that lost the dedication or the nod', () async {
      expect(
        await problems({
          ...surfaces,
          'ios/Steadyish/Views/AboutSheet.swift': '// AppCopy.companionNod',
          'README.md': 'Nothing.\n',
        }),
        allOf(contains('dedicationBody'), contains('README.md')),
      );
    });
  });

  group('config_and_doc_parity', () {
    Future<String> problems(Map<String, String> files) async => (await run(
      'config_and_doc_parity',
      smallRepo(files, copied: ['config']),
    )).join('\n');

    test('docs have to carry the numbers in the config', () async {
      final found = await problems({
        'docs/spending-caps.md': 'A day may cost \$0.60.\n',
      });
      expect(found, contains(r'docs/spending-caps.md does not mention $0.05'));
      expect(
        found,
        isNot(contains(r'spending-caps.md does not mention $0.60')),
      );
    });

    test('the names in AGENTS.md have to match the config', () async {
      final found = await problems({'AGENTS.md': 'Worker `steadyish-site`.\n'});
      expect(
        found,
        contains('AGENTS.md does not mention com.readsteadyish.app'),
      );
      expect(found, contains('AGENTS.md does not mention `2027-02`'));
      expect(
        found,
        isNot(contains('AGENTS.md does not mention steadyish-site')),
      );
    });

    test('the store listing has to fit', () async {
      final listing = {
        'name': 'Steadyish: Caregiver Reset',
        'subtitle': 'Lifelines & calm for skeptics',
        'keywords': 'x' * 101,
        'promotional_text': 'p' * 171,
        'description': 'd',
        'whats_new': 'w',
        'support_url': 'https://readsteadyish.com/support',
        'marketing_url': 'https://readsteadyish.com/',
        'privacy_policy_url': 'https://readsteadyish.com/privacy',
        'review_notes': 'r' * 4001,
      };
      final found = await problems({
        'config/app_store_listing.json': jsonEncode(listing),
      });
      expect(found, contains('keywords'));
      expect(found, contains('promotional_text'));
      expect(found, contains('review_notes'));
    });

    test('the monthly stop may not pass ten dollars', () async {
      final models = jsonDecode(
        repo.text('config/ai_models.json'),
      ) as Map<String, Object?>;
      (models['gemini_spend_caps_micro_usd']!
              as Map<String, Object?>)['monthly_hard_stop_micro_usd'] =
          10000001;
      expect(
        await problems({'config/ai_models.json': jsonEncode(models)}),
        contains('ai_models.json'),
      );
    });

    test('a program needs a plain https address', () async {
      final seed = jsonDecode(
        repo.text('config/lifelines_seed.json'),
      ) as Map<String, Object?>;
      ((seed['lifelines']! as List).first as Map)['url'] =
          'http://example.org/';
      expect(
        await problems({'config/lifelines_seed.json': jsonEncode(seed)}),
        contains('lifelines'),
      );
    });
  });

  group('zero_banned_vendors_and_secrets', () {
    Future<List<String>> problems(Map<String, String> files) =>
        run('zero_banned_vendors_and_secrets', smallRepo(files));

    test('passes ordinary code, and docs that name what is banned', () async {
      expect(
        await problems({
          'lib/a.dart': 'const key = String.fromEnvironment("X");\n',
          'lib/pem.dart': "const header = '$_pem';\n",
          'SECURITY.md': 'We never use `?key=` or Firebase.\n',
          'ios/project.yml': 'name: Steadyish\n',
        }),
        isEmpty,
      );
    });

    for (final (what, path, text) in [
      ('a private key', 'a.txt', '$_pem\n${'MC4CAQAw' * 4}\n'),
      ('a Google key', 'lib/a.dart', "'AIza${'a' * 35}'"),
      ('a GitHub token', 'a.sh', 'ghp_${'a' * 36}'),
      ('a key in an address', 'lib/a.dart', r"'$base?key=$secret'"),
      ('stored model calls', 'lib/a.dart', '{"store": true}'),
      ('stored model calls in Dart', 'lib/a.dart', "{'store': true}"),
      ('an analytics package', 'pubspec.yaml', '  firebase_analytics: any'),
      (
        'a font service',
        'web/a.css',
        '@import url(https://fonts.googleapis.com/x)',
      ),
      ('a Swift package', 'ios/project.yml', 'packages:\n  Thing:\n'),
      ('a Swift package file', 'ios/Package.swift', '// swift'),
      ('an Android app', 'apps/x/android/build.gradle', 'x'),
      ('files that Flutter leaves in ios/', 'ios/Flutter/a.xcconfig', 'x'),
      ('a Flutter app for iOS', 'ios/Runner/GeneratedPluginRegistrant.m', 'x'),
      ('a recording', 'assets/a.m4a', 'x'),
      ('a signing key file', 'keys/a.pem', 'x'),
    ]) {
      test('finds $what', () async {
        expect(await problems({path: text}), isNotEmpty);
      });
    }

    test('never prints the secret it found', () async {
      final found = await problems({'lib/a.dart': "'AIza${'q' * 35}'"});
      expect(found.join(), isNot(contains('qqqq')));
    });

    test('a very large file needs a reason', () async {
      expect(await problems({'data.txt': 'x' * 2000000}), isNotEmpty);
    });

    test(
      'enforces 1.5 MB byte limit for multi-byte text and preserves ordering',
      () async {
        final found = await problems({
          // 600,000 ASCII chars = 600 KB (allowed, > 500,000 code units).
          'ascii.txt': 'a' * 600000,
          // 500,001 3-byte UTF-8 chars = 1,500,003 bytes (> 1.5 MB).
          'big.txt': '\u2014' * 500001,
          'lib/multi.dart':
              '// FIREBASE_TOKEN\n'
              'const s = {"store": true};\n'
              'const u = "https://x?key=1";\n'
              'const k = "AKIA${'1' * 16}";\n'
              'const g = "AIza${'a' * 35}";\n',
        });
        expect(found, [
          'big.txt is larger than 1.5 MB.',
          'lib/multi.dart:5 holds a Google API key.',
          'lib/multi.dart:4 holds an AWS key.',
          'lib/multi.dart:3 holds a key in an address.',
          'lib/multi.dart:2 holds a model call that lets Google keep the text.',
          'lib/multi.dart:1 holds a vendor we do not use.',
        ]);
      },
    );
  });

  group('workflow_sha_pinning_and_permissions', () {
    final sha = 'a' * 40;
    String flow({
      String on = 'push:',
      String uses = '',
      String permissions = 'permissions:\n  contents: read\n',
      String job = '',
      String step = 'echo hi',
    }) =>
        'name: X\non:\n  $on\n$permissions'
        'jobs:\n  one:\n    runs-on: ubuntu-24.04\n    timeout-minutes: 10\n'
        '$job'
        '    steps:\n'
        '      - uses: ${uses.isEmpty ? 'actions/checkout@$sha # v7.0.1' : uses}\n'
        '        with:\n          persist-credentials: false\n'
        '      - run: $step\n';

    Future<String> problems(
      String text, {
      Map<String, String> more = const {},
    }) async => (await run(
      'workflow_sha_pinning_and_permissions',
      smallRepo({
        for (final name in requiredWorkflows) '.github/workflows/$name': flow(),
        '.github/workflows/ci.yml': text,
        ...more,
      }),
    )).join('\n');

    test('passes a pinned, read-only workflow', () async {
      expect(requiredWorkflows, hasLength(9));
      expect(await problems(flow()), isEmpty);
    });

    for (final (what, text, word) in [
      ('a floating tag', flow(uses: 'actions/checkout@v7'), 'pinned'),
      (
        'a pin without its version',
        flow(uses: 'actions/checkout@${'a' * 40}'),
        'version',
      ),
      ('missing permissions', flow(permissions: ''), 'permissions'),
      (
        'write access for all',
        flow(permissions: 'permissions: write-all\n'),
        'permissions',
      ),
      (
        'write access at the top',
        flow(permissions: 'permissions:\n  contents: write\n'),
        'permissions',
      ),
      (
        'a permission nobody agreed to',
        flow(job: '    permissions:\n      packages: write\n'),
        'packages',
      ),
      (
        'a dangerous trigger',
        flow(on: 'pull_request_target:'),
        'pull_request_target',
      ),
      (
        'text from a pull request inside a script',
        flow(step: r'echo "${{ github.event.pull_request.title }}"'),
        'script',
      ),
      (
        'an input inside a script',
        flow(step: r'echo "${{ inputs.note }}"'),
        'script',
      ),
      (
        'a secret without an environment',
        flow(step: r'X=${{ secrets.GEMINI_API_KEY }} true'),
        'environment',
      ),
      (
        'Intel Macs',
        flow().replaceAll('ubuntu-24.04', 'macos-26-intel'),
        'macos-26-intel',
      ),
    ]) {
      test('finds $what', () async {
        expect(await problems(text), contains(word));
      });
    }

    test('finds a job that could hang for hours', () async {
      expect(
        await problems(flow().replaceAll('    timeout-minutes: 10\n', '')),
        contains('timeout'),
      );
    });

    test('finds a checkout that leaves its token behind', () async {
      expect(
        await problems(
          flow().replaceAll('persist-credentials: false', 'fetch-depth: 1'),
        ),
        contains('persist-credentials'),
      );
    });

    test('finds trial leftovers and missing workflows', () async {
      expect(
        await problems(flow(), more: {'.github/trial/a.txt': 'x'}),
        contains('.github/trial'),
      );
      expect(
        await problems(
          flow(),
          more: {'.github/workflows/ios-trial.yml': flow()},
        ),
        contains('ios-trial.yml'),
      );
      expect(
        (await run(
          'workflow_sha_pinning_and_permissions',
          smallRepo({'.github/workflows/ci.yml': flow()}),
        )).join(),
        contains('daily-drop.yml'),
      );
    });

    test(
      'jobs that spend money share one lane and stop after 12 minutes',
      () async {
        const paid =
            '    environment: publish\n    env:\n'
            r'      GEMINI_API_KEY: ${{ secrets.GEMINI_API_KEY }}'
            '\n';
        final found = await problems(flow(job: paid));
        expect(found, contains('steadyish-gemini-spend'));
        expect(
          await problems(
            flow(
              job:
                  '$paid    concurrency:\n      group: steadyish-gemini-spend\n'
                  '      cancel-in-progress: false\n',
            ),
          ),
          isEmpty,
        );
      },
    );

    test('allows attestation permissions only on release jobs', () async {
      const attest =
          '    permissions:\n'
          '      contents: read\n'
          '      id-token: write\n'
          '      attestations: write\n';

      String namedFlow(String jobName) =>
          flow(job: attest).replaceFirst('  one:\n', '  $jobName:\n');

      expect(
        await problems(
          flow(),
          more: {
            '.github/workflows/ios-ci-release.yml': namedFlow('testflight'),
            '.github/workflows/site-deploy.yml': namedFlow('deploy'),
          },
        ),
        isEmpty,
      );

      final ciProblems = await problems(flow(job: attest));
      expect(ciProblems, contains('id-token: write'));
      expect(ciProblems, contains('attestations: write'));

      final iosOtherJob = await problems(
        flow(),
        more: {'.github/workflows/ios-ci-release.yml': namedFlow('parity')},
      );
      expect(iosOtherJob, contains('id-token: write'));
      expect(iosOtherJob, contains('attestations: write'));

      final siteOtherJob = await problems(
        flow(),
        more: {'.github/workflows/site-deploy.yml': namedFlow('build')},
      );
      expect(siteOtherJob, contains('id-token: write'));
      expect(siteOtherJob, contains('attestations: write'));
    });

    test('requires cache opt-out for secret and write jobs', () async {
      const secretJob =
          '    environment: publish\n'
          '    env:\n'
          r'      CLOUDFLARE_API_TOKEN: ${{ secrets.CLOUDFLARE_API_TOKEN }}'
          '\n';
      const writeJob = '    permissions:\n      issues: write\n';

      String withSetup(String jobConfig, String action, {String cache = ''}) =>
          '${flow(job: jobConfig)}'
          '      - uses: $action\n'
          '${cache.isEmpty ? '' : '        with:\n          cache: $cache\n'}';

      for (final action in [
        './.github/actions/setup-dart',
        './.github/actions/setup-ios',
        './.github/actions/setup-ruff',
      ]) {
        final missingCache = await problems(withSetup(secretJob, action));
        expect(missingCache, contains('cache: "false"'));
        expect(missingCache, contains(action));

        final enabledCache = await problems(
          withSetup(secretJob, action, cache: '"true"'),
        );
        expect(enabledCache, contains('cache: "false"'));
        expect(enabledCache, contains(action));

        expect(
          await problems(withSetup(secretJob, action, cache: '"false"')),
          isEmpty,
        );
        expect(
          await problems(withSetup(secretJob, action, cache: 'false')),
          isEmpty,
        );

        final writeMissingCache = await problems(withSetup(writeJob, action));
        expect(writeMissingCache, contains('cache: "false"'));
        expect(writeMissingCache, contains(action));

        expect(
          await problems(withSetup(writeJob, action, cache: '"false"')),
          isEmpty,
        );

        expect(await problems(withSetup('', action)), isEmpty);
      }
    });

    test('rejects unpinned Python installs in workflows and actions', () async {
      for (final script in [
        'pipx install ruff',
        'pip install ruff',
        'pip3 install ruff>=0.17.0',
        'python3 -m pip install ruff',
        'pip install -r requirements.txt',
      ]) {
        expect(
          await problems(flow(step: script)),
          contains('version pin or hash check'),
          reason: script,
        );
      }

      const badAction =
          'name: Bad\n'
          'runs:\n'
          '  using: composite\n'
          '  steps:\n'
          '    - shell: bash\n'
          '      run: pipx install ruff\n';
      expect(
        await problems(
          flow(),
          more: {'.github/actions/setup-ruff/action.yml': badAction},
        ),
        contains('version pin or hash check'),
      );

      expect(await problems(flow(step: 'pipx install ruff==0.17.8')), isEmpty);
      expect(
        await problems(
          flow(step: 'pip install --require-hashes -r requirements.txt'),
        ),
        isEmpty,
      );
    });

    test('passes the pinned setup-ruff composite action', () async {
      const setupRuff =
          'name: Set up Ruff\n'
          'description: Installs the pinned Ruff linter binary.\n'
          'inputs:\n'
          '  cache:\n'
          '    description: Keep Ruff between runs.\n'
          '    default: "true"\n'
          'runs:\n'
          '  using: composite\n'
          '  steps:\n'
          '    - name: Look for a kept Ruff\n'
          '      id: kept\n'
          "      if: inputs.cache == 'true'\n"
          '      uses: actions/cache@55cc8345863c7cc4c66a329aec7e433d2d1c52a9 # v6.1.0\n'
          '      with:\n'
          '        path: ~/ruff\n'
          '        key: ruff-0.17.8-\${{ runner.os }}-eb8f0373b712c82e328f85665d1db98ca3442c7e3a7bf6ba64bc9cbaaf94d5d5\n'
          '    - name: Download Ruff and check its digest\n'
          "      if: steps.kept.outputs.cache-hit != 'true'\n"
          '      shell: bash\n'
          '      env:\n'
          '        VERSION: "0.17.8"\n'
          '        ARCHIVE: ruff-x86_64-unknown-linux-gnu.tar.gz\n'
          '        SHA256: eb8f0373b712c82e328f85665d1db98ca3442c7e3a7bf6ba64bc9cbaaf94d5d5\n'
          '      run: |\n'
          '        set -euo pipefail\n'
          r'        curl --fail --silent --show-error --location --retry 3 --output "$RUNNER_TEMP/$ARCHIVE" "https://github.com/astral-sh/ruff/releases/download/$VERSION/$ARCHIVE"'
          '\n'
          r'        echo "$SHA256  $RUNNER_TEMP/$ARCHIVE" | sha256sum --check'
          '\n'
          r'        rm -rf "$HOME/ruff" && mkdir -p "$HOME/ruff"'
          '\n'
          r'        tar --extract --gzip --strip-components=1 --file "$RUNNER_TEMP/$ARCHIVE" --directory "$HOME/ruff"'
          '\n'
          '    - name: Add Ruff to PATH\n'
          '      shell: bash\n'
          '      run: echo "\$HOME/ruff" >> "\$GITHUB_PATH"\n';

      final ciWithComposite = flow().replaceFirst(
        '      - run: echo hi\n',
        '      - uses: ./.github/actions/setup-ruff\n'
            '      - run: ruff check --select E,F --ignore E501 tool/*.py\n',
      );

      expect(
        await problems(
          ciWithComposite,
          more: {'.github/actions/setup-ruff/action.yml': setupRuff},
        ),
        isEmpty,
      );
    });
  });

  group('fonts_and_notices_integrity', () {
    String notices() => [
      for (final font in _fonts) ...[
        font['family']! as String,
        font['copyright']! as String,
        for (final file in font['files']! as List) (file as Map)['sha256'],
      ],
      'zero third-party Swift packages',
    ].join('\n');

    Future<String> problems(Map<String, String> files) async => (await run(
      'fonts_and_notices_integrity',
      smallRepo(
        {'THIRD_PARTY_NOTICES.md': notices(), ...files},
        copied: ['assets/fonts'],
      ),
    )).join('\n');

    test('passes when files, digests and notices agree', () async {
      expect(await problems({}), isEmpty);
    });

    test('finds a font that changed', () async {
      expect(
        await problems({'assets/fonts/body/RadioCanada.ttf': 'x'}),
        contains('RadioCanada.ttf'),
      );
    });

    test('finds a font nobody listed', () async {
      expect(
        await problems({'assets/fonts/body/Other.ttf': 'x'}),
        contains('Other.ttf'),
      );
    });

    test('finds a missing notice', () async {
      expect(
        await problems({'THIRD_PARTY_NOTICES.md': 'Nothing.\n'}),
        allOf(contains('Anybody'), contains('Swift packages')),
      );
    });

    test('finds a package with no licence line', () async {
      expect(
        await problems({
          'pubspec.yaml': 'name: a\ndependencies:\n  left_pad: ^1.0.0\n',
        }),
        contains('left_pad'),
      );
    });
  });

  test('the engine knows which rules an example should show', () {
    expect(
      RuleEngine.checkSentence('Stay strong, warrior.')
          .map((f) => f.rule.number),
      [25, 26],
    );
  });

  test('RepoTree.text caches reads per snapshot', () {
    final tree = smallRepo({'note.txt': 'first\n'});
    expect(tree.text('note.txt'), 'first\n');

    tree.repo.file('note.txt').writeAsStringSync('second\n');
    expect(tree.text('note.txt'), 'first\n');
    expect(tree.repo.text('note.txt'), 'second\n');
    expect(RepoTree.of(tree.repo).text('note.txt'), 'second\n');
  });
}

const _pem =
    '-----BEGIN '
    'PRIVATE KEY-----';

const _decision =
    '# 1. Title\n\nStatus: accepted\nDate: 2026-12-24\n\n'
    '## Context\n\n## Decision\n\n## Consequences\n';

final _fonts = [
  for (final font
      in (jsonDecode(repo.text('assets/fonts/fonts.json')) as Map)['fonts']
          as List)
    (font as Map).cast<String, Object?>(),
];
