import 'package:steadyish_core/steadyish_core.dart';

import '../config/repo_files.dart';
import '../http/http_call.dart';
import '../sources/page_text.dart';
import '../sources/source_reader.dart';

/// What one look at a program's page told us.
enum PageVerdict {
  /// The page invites people to apply.
  open,

  /// A waitlist, or a season that opens and closes.
  waitlist,

  /// The page says it is closed.
  closed,

  /// The page is up but says nothing about intake.
  unclear,

  /// One page lists many funds, groups or dates.
  manyOffers,

  /// The site does not let machines look. Nothing is wrong with it.
  blocked,

  /// The page is gone, or the address belongs to someone else now.
  dead,

  /// The site did not answer this time.
  unreachable,
}

/// A verdict and what it rests on.
typedef PageLook = ({PageVerdict verdict, String text, String evidence});

/// Words that invite someone to apply. "Open" always needs one of these.
final RegExp intakeOpen = RegExp(
  r'\b(?:apply\s+(?:now|online|today|here|for\s+(?:help|assistance|support|a\s+grant|services))'
  r'|applications?\s+(?:are|is)\s+(?:now\s+|currently\s+)?(?:open|being\s+accepted)'
  r'|(?:now|currently)\s+accepting\s+(?:new\s+)?(?:applications|requests|patients|families)'
  r'|(?:start|begin|complete|submit)\s+(?:your|an|the|our|a)\s+(?:online\s+)?(?:application|request|registration)'
  r'|request\s+(?:help|assistance|services|support|a\s+(?:cleaning|flight|ride|match|consultation))'
  r'|(?:register|sign\s?up|enroll)\s+(?:now|online|today|here|for\s+(?:free|services|help))'
  r'|fill\s+out\s+(?:our|the|this|an)\s+(?:online\s+)?(?:application|form|request)'
  r'|registration\s+is\s+(?:now\s+)?open)\b',
  caseSensitive: false,
);

final RegExp _notForPatients = RegExp(
  r'\b(?:volunteer\w*|jobs?|careers?|intern\w*|hiring|donat\w*|sponsor\w*|vendors?)\b',
  caseSensitive: false,
);

final RegExp _challenge = RegExp(
  r'just\s+a\s+moment|attention\s+required|verify\s+(?:that\s+)?you\s+are\s+(?:a\s+)?human'
  r'|checking\s+your\s+browser|enable\s+javascript\s+and\s+cookies|access\s+denied|captcha',
  caseSensitive: false,
);

/// A page with less text than this showed us nothing.
const _emptyPage = 200;

/// Reads a reply the way a careful person would: closed beats open, and
/// silence is never taken for a yes.
PageLook judgePage({
  required Uri asked,
  required HttpReply reply,
  required WatchPlan plan,
}) {
  PageLook just(PageVerdict verdict) =>
      (verdict: verdict, text: '', evidence: '');
  if (const {404, 410}.contains(reply.status)) return just(PageVerdict.dead);
  if (reply.status >= 500) return just(PageVerdict.unreachable);
  if (!reply.ok) return just(PageVerdict.blocked);
  if (siteOf(asked.host) != siteOf(reply.url.host)) {
    return just(PageVerdict.dead);
  }

  final text = pageText(reply.text);
  if (text.length < _emptyPage ||
      (text.length < 1500 && _challenge.hasMatch(text))) {
    return just(PageVerdict.blocked);
  }
  PageLook found(PageVerdict verdict, [RegExpMatch? match]) => (
    verdict: verdict,
    text: text,
    evidence: match == null ? '' : _around(text, match),
  );
  if (plan.manyOffers) return found(PageVerdict.manyOffers);
  if (plan.closedPattern.firstMatch(text) case final match?) {
    return found(PageVerdict.closed, match);
  }
  if (GrantPatterns.waitlist.firstMatch(text) case final match?) {
    return found(PageVerdict.waitlist, match);
  }
  for (final match in intakeOpen.allMatches(text)) {
    if (!_notForPatients.hasMatch(_around(text, match, reach: 40))) {
      return found(PageVerdict.open, match);
    }
  }
  return found(PageVerdict.unclear);
}

/// The words around a match, for a person to judge.
String _around(String text, RegExpMatch match, {int reach = 80}) {
  final from = (match.start - reach).clamp(0, text.length);
  final to = (match.end + reach).clamp(0, text.length);
  return text.substring(from, to);
}
