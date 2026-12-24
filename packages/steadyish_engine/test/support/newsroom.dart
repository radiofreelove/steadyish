import 'dart:convert';

import 'package:steadyish_engine/steadyish_engine.dart';

import 'fake_cloud.dart';
import 'feeds.dart';
import 'model_replies.dart';

/// A sentence that must never reach a log.
const secretSentence = 'Distress scores fell from 14 to 9 points';

/// A made-up abstract that a good card can stand on.
const studyText =
    'We randomly assigned 240 family caregivers of adults with cancer to six '
    'weekly phone sessions or usual care. $secretSentence in the phone group '
    'and from 14 to 12 points with usual care. Sleep did not change. '
    'Caregivers said the calls were short enough to take in the parking lot.';

/// A draft that passes every rule against [studyText].
Map<String, Object?> goodDraft({
  String headline =
      'Six short phone calls eased distress for cancer caregivers.',
}) => {
  'badge': 'Trial: caregivers',
  'headline': headline,
  'why_this_helps_at_40':
      'You do not have to leave the house. The calls were made for people who '
      'are already out of time.',
  'key_takeaways': [
    {'label': 'The finding', 'text': '$secretSentence.'},
    {
      'label': 'The catch',
      'text': 'Sleep did not change, and it was one trial.',
    },
  ],
  'skeptic_note':
      'Helpful, not magic. It will not fix the insurance paperwork.',
};

/// Every outside service the drop run talks to, all friendly at first.
final class Newsroom {
  /// Answers for the feeds, Crossref, Gemini and the auditors on [cloud].
  Newsroom(this.cloud) {
    cloud
      ..on('triagecancer.org', (_) => textReply(rss(const [])))
      ..on('www.cancer.gov', (_) => textReply(rss(const [])))
      ..on(
        'www.ebi.ac.uk',
        (_) => jsonReply({
          'resultList': {'result': <Object?>[]},
        }),
      )
      ..on('eutils.ncbi.nlm.nih.gov', _pubmed)
      ..on(
        'api.crossref.org',
        (call) => jsonReply({
          'message': {
            if (retracted.any(call.url.path.endsWith))
              'updated-by': [
                {'type': 'retraction'},
              ],
          },
        }, status: crossrefDown ? 503 : 200),
      )
      ..on('generativelanguage.googleapis.com', gemini)
      ..onModel('llama', (_) => workersAi(quotes))
      ..onModel('mistral', (_) => workersAi(safety));
  }

  /// The fake internet.
  final FakeCloud cloud;

  /// Studies that PubMed knows, by number, with their titles.
  Map<int, String> studies = {
    501: 'Brief skills training for cancer caregivers: a randomized trial',
  };

  /// When every study came out.
  DateTime publishedOn = DateTime.utc(2027, 1, 12);

  /// Endings of retracted DOIs.
  List<String> retracted = [];

  /// Whether Crossref is out.
  bool crossrefDown = false;

  /// What triage says about a title.
  Map<String, Object?> Function(String prompt) triage = (_) => triageReply();

  /// What the writer sends back, attempt by attempt.
  Object? Function(String prompt) draft = (_) => goodDraft();

  /// How long the writer's replies are.
  int draftOutputTokens = 200;

  /// What the first auditor says.
  Object? quotes = quotesReply(quote: '$secretSentence in the phone group');

  /// What the second auditor says.
  Object? safety = safetyReply();

  /// Everything sent to the writer.
  final List<String> draftPrompts = [];

  HttpReply _pubmed(HttpCall call) {
    if (call.url.path.endsWith('esearch.fcgi')) {
      final psycho = call.url.queryParameters['term']!.contains('Cancer Nurs');
      return jsonReply({
        'esearchresult': {
          'idlist': [
            if (psycho)
              for (final id in studies.keys) '$id',
          ],
        },
      });
    }
    final date =
        '<Year>${publishedOn.year}</Year><Month>${publishedOn.month}</Month>'
        '<Day>${publishedOn.day}</Day>';
    return textReply(
      '''
<PubmedArticleSet>${[for (final MapEntry(:key, :value) in studies.entries) '''
<PubmedArticle><MedlineCitation><PMID>$key</PMID><Article>
<Journal><Title>Psycho-Oncology</Title></Journal>
<ArticleTitle>$value.</ArticleTitle>
<ELocationID EIdType="doi">10.1002/pon.$key</ELocationID>
<Abstract><AbstractText>$studyText</AbstractText></Abstract>
<PublicationTypeList><PublicationType>Randomized Controlled Trial</PublicationType></PublicationTypeList>
<ArticleDate>$date</ArticleDate></Article></MedlineCitation></PubmedArticle>'''].join()}</PubmedArticleSet>''',
    );
  }

  /// Answers as the text model.
  HttpReply gemini(HttpCall call) {
    final request = utf8.decode(call.body!);
    final isTriage = request.contains('"usefulness"');
    if (!isTriage) draftPrompts.add(request);
    return isTriage
        ? geminiText(triage(request))
        : geminiText(draft(request), output: draftOutputTokens);
  }

  /// A drop run in this newsroom.
  DropRun run({
    required StateStore store,
    required RunLog log,
    required DateTime Function() now,
    String runId = 'run-1',
  }) {
    final guard = BudgetGuard(
      http: cloud,
      store: store,
      caps: repo.models.caps,
      runId: runId,
    );
    return DropRun(
      repo: repo,
      store: store,
      reader: SourceReader(cloud, today: now()),
      crossref: CrossrefCheck(cloud, sleep: (_) async {}),
      writer: GeminiText(guard, apiKey: 'g-secret'),
      auditors: Auditors(guard, repo, cloudflareToken: 'cf-secret'),
      log: log,
      now: now,
    );
  }
}
