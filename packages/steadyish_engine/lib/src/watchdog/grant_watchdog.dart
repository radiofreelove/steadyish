import 'package:steadyish_core/steadyish_core.dart';

import '../alerts/github_issues.dart';
import '../alerts/run_log.dart';
import '../config/repo_files.dart';
import '../data/records.dart';
import '../data/state_store.dart';
import '../http/http_call.dart';
import '../sources/crossref.dart';
import 'page_verdict.dart';
import 'robots.dart';

/// Everything the live check can tell a reader about a program.
enum WatchNote {
  /// The page invites people to apply.
  open('Their page says they are taking requests.'),

  /// A waitlist or a season.
  waitlist('Their page mentions a waitlist or a set season.'),

  /// Closed for now.
  closed('Their page says applications are closed for now.'),

  /// Up, but silent about intake.
  unclear('The page is up but does not say if intake is open. Look first.'),

  /// Many funds, groups or dates on one page.
  manyOffers(
    'This page lists several funds, groups or dates, and each opens on its '
    'own. Look yours up.',
  ),

  /// The site turns machines away.
  blocked('Their site does not let us check it. Open the link to see.'),

  /// Two dead links in a row.
  broken('This link failed twice in a row. We are looking for the new one.'),

  /// No look for more than three weeks.
  stale('We could not check this one for three weeks. Open the link to see.');

  const WatchNote(this.text);

  /// The sentence itself.
  final String text;
}

/// Looks at every program once a week and keeps the field guide honest.
///
/// It never guesses. A program is open only when its page says so, and one
/// bad day never wipes out the last good answer.
final class GrantWatchdog {
  /// Creates a watchdog.
  GrantWatchdog({
    required this._http,
    required this._store,
    required this._issues,
    required this._log,
    required this._plans,
    required this._now,
    Future<void> Function(Duration)? sleep,
  }) : _sleep = sleep ?? Future<void>.delayed;

  final HttpSender _http;
  final StateStore _store;
  final GitHubIssues _issues;
  final RunLog _log;
  final Map<String, WatchPlan> _plans;
  final DateTime Function() _now;
  final Future<void> Function(Duration) _sleep;

  final Map<String, RobotsRules> _robots = {};

  /// How long an old answer may stand without a fresh look.
  static const staleAfter = Duration(days: 21);

  /// Name of the source that reopened programs come from.
  static const sourceId = 'lifelines_intake_probe';

  /// Checks [lifelines] one by one and returns how many had each verdict.
  Future<Map<String, int>> sweep(List<Lifeline> lifelines) async {
    final states = await _store.lifelineStates();
    final counts = <String, int>{};
    for (final lifeline in lifelines) {
      final before =
          states[lifeline.id] ??
          LifelineState(
            status: lifeline.liveStatus,
            note: lifeline.statusNote,
            failures: 0,
            lastCheckedAt: lifeline.lastCheckedAt,
          );
      final plan = _plans[lifeline.id] ?? const WatchPlan();
      final look = await _look(Uri.parse(lifeline.url), plan);
      final after = _next(before, look.verdict);
      await _store.saveLifelineState(lifeline.id, after);
      counts.update(look.verdict.name, (n) => n + 1, ifAbsent: () => 1);
      _log.event('checked', {
        'id': lifeline.id,
        'verdict': look.verdict,
        'status': after.status,
        'failures': after.failures,
      });
      await _report(lifeline, before, after, look);
    }
    return counts;
  }

  Future<PageLook> _look(Uri url, WatchPlan plan) async {
    const PageLook blocked = (
      verdict: PageVerdict.blocked,
      text: '',
      evidence: '',
    );
    try {
      final rules = _robots[url.host] ??= await _readRobots(url);
      if (!rules.allows(url.path.isEmpty ? '/' : url.path)) return blocked;
      await _sleep(const Duration(seconds: 1));
      final reply = await _http.send(HttpCall.get(url));
      return judgePage(asked: url, reply: reply, plan: plan);
    } on HttpProblem catch (problem) {
      return (
        verdict: problem.kind == HttpProblemKind.noSuchHost
            ? PageVerdict.dead
            : PageVerdict.unreachable,
        text: '',
        evidence: '',
      );
    }
  }

  /// Largest `/robots.txt` body accepted (500 KiB per RFC 9309).
  static const _maxRobotsBytes = 500 * 1024;

  Future<RobotsRules> _readRobots(Uri url) async {
    await _sleep(const Duration(seconds: 1));
    final reply = await _http.send(
      HttpCall(
        'GET',
        url.replace(path: '/robots.txt', query: null),
        follow: true,
        maxBytes: _maxRobotsBytes,
      ),
    );
    return RobotsRules.parse(reply.ok ? reply.text : '');
  }

  LifelineState _next(LifelineState before, PageVerdict verdict) {
    final now = _now();
    LifelineState seen(LiveStatus status, WatchNote note) => LifelineState(
      status: status,
      note: note.text,
      failures: 0,
      lastCheckedAt: now,
    );
    LifelineState unseen(LiveStatus status, String note, int failures) =>
        LifelineState(
          status: status,
          note: note,
          failures: failures,
          lastCheckedAt: before.lastCheckedAt,
        );
    switch (verdict) {
      case PageVerdict.open:
        return seen(LiveStatus.open, WatchNote.open);
      case PageVerdict.waitlist:
        return seen(LiveStatus.waitlistOrSeasonal, WatchNote.waitlist);
      case PageVerdict.closed:
        return seen(LiveStatus.paused, WatchNote.closed);
      case PageVerdict.unclear:
        return seen(LiveStatus.verifyOnSite, WatchNote.unclear);
      case PageVerdict.manyOffers:
        return seen(LiveStatus.verifyOnSite, WatchNote.manyOffers);
      case PageVerdict.blocked:
        return unseen(LiveStatus.verifyOnSite, WatchNote.blocked.text, 0);
      case PageVerdict.dead || PageVerdict.unreachable:
        final failures = verdict == PageVerdict.dead
            ? before.failures + 1
            : before.failures;
        if (failures >= 2) {
          return unseen(
            LiveStatus.verifyOnSite,
            WatchNote.broken.text,
            failures,
          );
        }
        return now.difference(before.lastCheckedAt) > staleAfter
            ? unseen(LiveStatus.verifyOnSite, WatchNote.stale.text, failures)
            : unseen(before.status, before.note, failures);
    }
  }

  Future<void> _report(
    Lifeline lifeline,
    LifelineState before,
    LifelineState after,
    PageLook look,
  ) async {
    if (look.verdict == PageVerdict.dead && after.failures == 2) {
      await _issues.open(
        IssueLabel.brokenLifeline,
        title: 'Broken link: ${lifeline.name}',
        body:
            'The link for ${lifeline.name} failed two Mondays in a row, or it '
            'now leads to a different site.\n\n'
            'Link: ${lifeline.url}\n\n'
            'Find the new address, then change `url` for `${lifeline.id}` in '
            '`config/lifelines_seed.json` with a pull request. Until then the '
            'card tells readers to check the site.',
      );
    }
    const known = {LiveStatus.waitlistOrSeasonal, LiveStatus.paused};
    final changed = before.status != after.status;
    final reopened =
        after.status == LiveStatus.open && known.contains(before.status);
    if (changed && (known.contains(after.status) || reopened)) {
      await _issues.open(
        IssueLabel.grantStatusChange,
        title:
            '${lifeline.name} went from ${before.status.label} to '
            '${after.status.label}',
        body:
            'The weekly check changed the status by itself. Nothing to do if '
            'this looks right.\n\n'
            'Link: ${lifeline.url}\n\n'
            'What the page says:\n\n${quoteForIssue(look.evidence)}\n\n'
            'If it looks wrong, run the "Editorial override" workflow with '
            'action `status` and id `${lifeline.id}`.',
      );
    }
    if (reopened) await _store.queue(_story(lifeline, look.text));
  }

  static const _months = [
    'January', 'February', 'March', 'April', 'May', 'June', 'July', //
    'August', 'September', 'October', 'November', 'December',
  ];

  SourceCandidate _story(Lifeline lifeline, String text) {
    final now = _now();
    return SourceCandidate(
      sourceId: sourceId,
      url: lifeline.url,
      // The month makes each reopening a story of its own.
      title:
          '${lifeline.name} is taking requests again, '
          '${_months[now.month - 1]} ${now.year}',
      text: text,
      publisher: lifeline.name,
      publishedOn: DateTime.utc(now.year, now.month, now.day),
      kind: SourceKind.grant,
      licenseTier: 'status_only',
    );
  }
}

/// Takes cards down when the study behind them is retracted.
final class CitationWatch {
  /// Creates a watch.
  CitationWatch({
    required this._crossref,
    required this._store,
    required this._issues,
  });

  final CrossrefCheck _crossref;
  final StateStore _store;
  final GitHubIssues _issues;

  /// Checks every study that is on show and returns how many fell.
  ///
  /// A card comes down by itself. A reset stays up, because its words were
  /// checked by a person, but a person has to replace the citation.
  Future<int> check({
    required List<ResetItem> resets,
    required String cardsSince,
  }) async {
    final verdicts = <String, Integrity>{};
    Future<bool> fell(String url) async {
      final doi = doiIn(url);
      if (doi == null) return false;
      return (verdicts[doi] ??= await _crossref.check(doi)) ==
          Integrity.retracted;
    }

    var count = 0;
    for (final card in await _store.activeCards(since: cardsSince)) {
      final id = card['id']! as String;
      final source = card['primary_source']! as Map<String, Object?>;
      final url = source['url']! as String;
      if (!await fell(url)) continue;
      count++;
      await _store.retire(id);
      await _issues.open(
        IssueLabel.retraction,
        title: 'Retracted study: card $id came down',
        body:
            'Crossref lists a retraction or an expression of concern for '
            '$url.\n\nThe card is already out of the next edition. Add a line '
            'to `config/corrections.json` so the corrections page says so.',
      );
    }
    for (final reset in resets) {
      if (!await fell(reset.citationUrl)) continue;
      count++;
      await _issues.open(
        IssueLabel.retraction,
        title: 'Retracted study: reset ${reset.id} needs a new citation',
        body:
            'Crossref lists a retraction or an expression of concern for '
            '${reset.citationUrl}.\n\nReplace the citation and the skeptic '
            'note for `${reset.id}` in `config/resets_seed.json`, or retire '
            'the reset with the "Editorial override" workflow.',
      );
    }
    return count;
  }
}
