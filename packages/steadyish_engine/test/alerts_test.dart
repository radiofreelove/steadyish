import 'package:steadyish_core/steadyish_core.dart';
import 'package:steadyish_engine/steadyish_engine.dart';
import 'package:test/test.dart';

import 'support/fake_cloud.dart';
import 'support/fake_github.dart';

void main() {
  group('RunLog', () {
    late List<String> lines;
    late RunLog log;

    setUp(() {
      lines = [];
      log = RunLog(lines.add, secrets: ['hunter2hunter2']);
    });

    test('prints an event and its facts on one line', () {
      log.event('triage', {
        'kept': 2,
        'live': true,
        'rule': RuleId.freshnessStale,
        'source': 'pubmed_psycho_oncology',
      });
      expect(lines, [
        'triage kept=2 live=true rule=freshnessStale '
            'source=pubmed_psycho_oncology',
      ]);
    });

    test('has no way to print a sentence', () {
      log.event('draft', {
        'headline': 'They slept 32 minutes more.',
        'line': 'a\nb',
      });
      expect(lines, ['draft headline=(withheld) line=(withheld)']);
    });

    test('hides secrets even when they look harmless', () {
      log.event('call', {'token': 'x-hunter2hunter2-x'});
      expect(lines.single, isNot(contains('hunter2')));
    });
  });

  group('GitHubIssues', () {
    late FakeCloud cloud;
    late FakeGitHub github;
    late List<String> lines;

    setUp(() async {
      cloud = await FakeCloud.start(migrated: false);
      github = FakeGitHub(cloud);
      lines = [];
    });

    GitHubIssues issues({String? token = 'gh-secret'}) => GitHubIssues(
      cloud,
      RunLog(lines.add),
      repository: 'radiofreelove/steadyish',
      token: token,
    );

    test('opens one issue per problem, however often it comes back', () async {
      for (var i = 0; i < 2; i++) {
        await issues().open(
          IssueLabel.brokenLifeline,
          title: 'Broken link: Dollar For',
          body: 'Twice in a row.',
        );
      }
      expect(github.titled('broken-lifeline'), ['Broken link: Dollar For']);
      expect(github.issues.single.body, 'Twice in a row.');
    });

    test('GitHub being down never stops a run', () async {
      github.down = true;
      await issues().open(IssueLabel.spendWarning, title: 'x', body: 'y');
      expect(lines, ['issue_failed label=spend-warning']);
    });

    test('without a token it only leaves a line in the log', () async {
      await issues(token: null)
          .open(IssueLabel.spendWarning, title: 'x', body: 'y');
      expect(cloud.calls, isEmpty);
      expect(lines, ['issue_skipped label=spend-warning']);
    });

    test('quotes from a page cannot ping people or break out', () {
      final quote = quoteForIssue('Hi @someone ``` <b>${'x' * 400}</b>');
      expect(quote, startsWith('```text\n'));
      expect(quote, endsWith('\n```'));
      expect('```'.allMatches(quote), hasLength(2));
      expect(quote.length, lessThan(320));
    });
  });
}
