import 'dart:math';

import 'package:steadyish_core/steadyish_core.dart';
import 'package:xml/xml.dart';

import '../config/source_config.dart';
import '../http/http_call.dart';
import 'page_text.dart';

/// A source that could not be read this time. The run goes on without it.
final class SourceProblem implements Exception {
  /// Creates the error.
  const SourceProblem(this.sourceId, this.reason);

  /// Which source.
  final String sourceId;

  /// Short reason that is safe to print.
  final String reason;

  @override
  String toString() => '$sourceId could not be read: $reason';
}

/// Finds new stories in the feeds and saved searches.
///
/// Everything it returns came from strangers. The source rules run next.
final class SourceReader {
  /// Creates a reader. [today] sets the search window.
  SourceReader(
    this._http, {
    required this.today,
    int maxConcurrentPages = defaultMaxConcurrentPages,
  }) : assert(maxConcurrentPages > 0, 'maxConcurrentPages must be positive'),
       _maxConcurrentPages = maxConcurrentPages;

  /// Default cap on concurrent article page fetches per RSS feed.
  static const defaultMaxConcurrentPages = 3;

  final HttpSender _http;
  final int _maxConcurrentPages;

  /// The current day.
  final DateTime today;

  /// Feed text shorter than this is a teaser, so the page itself is opened.
  static const _teaserLength = 600;

  /// Reads one source. Links in [seenUrls] are skipped before any page opens.
  Future<List<SourceCandidate>> read(
    SourceConfig source, {
    Set<String> seenUrls = const {},
  }) async {
    try {
      final found = switch (source.format) {
        SourceFormat.rss => await _rss(source, seenUrls),
        SourceFormat.pubmed => await _pubmed(source),
        SourceFormat.europePmc => await _europePmc(source),
        SourceFormat.fundStatus ||
        SourceFormat.lifelinesProbe => throw ArgumentError.value(
          source.id,
          'source',
          'the Monday sweep reads this one',
        ),
      };
      return found.take(source.maxItems).toList();
    } on HttpProblem catch (problem) {
      throw SourceProblem(source.id, problem.kind.name);
    } on _BadStatus catch (bad) {
      throw SourceProblem(source.id, 'status ${bad.status}');
    } on XmlException {
      throw SourceProblem(source.id, 'unreadable reply');
    } on FormatException {
      throw SourceProblem(source.id, 'unreadable reply');
    }
  }

  Future<HttpReply> _get(Uri url) async {
    final reply = await _http.send(HttpCall.get(url));
    if (!reply.ok) throw _BadStatus(reply.status);
    return reply;
  }

  // ------------------------------------------------------------------- RSS

  Future<List<SourceCandidate>> _rss(
    SourceConfig source,
    Set<String> seenUrls,
  ) async {
    final feed = XmlDocument.parse((await _get(source.url)).text);
    final items =
        <({String title, String link, DateTime published, String text})>[];
    final toFetch = <int>[];
    for (final item in feed.findAllElements('item').take(source.maxItems)) {
      String field(String name) => item.getElement(name)?.innerText ?? '';
      final title = cleanText(field('title'));
      final link = field('link').trim();
      final url = Uri.tryParse(link);
      final published = parseFeedDate(field('pubDate'));
      final text = cleanText(
        item.getElement('content:encoded')?.innerText ?? field('description'),
      );
      if (title.isEmpty ||
          url == null ||
          !_sameSite(url, source.url) ||
          published == null ||
          !source.matches('$title $text') ||
          seenUrls.contains(SourceRules.canonicalUrl(link))) {
        continue;
      }
      if (text.length < _teaserLength) {
        toFetch.add(items.length);
      }
      items.add((title: title, link: link, published: published, text: text));
    }

    if (toFetch.isNotEmpty) {
      var nextFetch = 0;
      final workerCount = min(_maxConcurrentPages, toFetch.length);

      Future<void> worker() async {
        while (nextFetch < toFetch.length) {
          final index = toFetch[nextFetch++];
          final item = items[index];
          final fetched = await _page(source, item.link);
          if (fetched != null) {
            items[index] = (
              title: item.title,
              link: item.link,
              published: item.published,
              text: fetched,
            );
          }
        }
      }

      await Future.wait([for (var i = 0; i < workerCount; i++) worker()]);
    }

    return [
      for (final item in items)
        SourceCandidate(
          sourceId: source.id,
          url: item.link,
          title: item.title,
          text: item.text,
          publisher: source.publisher,
          publishedOn: item.published,
          kind: source.itemKind,
          licenseTier: source.licenseTier,
        ),
    ];
  }

  /// Opens the story itself, but only on the feed's own site.
  Future<String?> _page(SourceConfig source, String link) async {
    final url = Uri.tryParse(link);
    if (url == null || !_sameSite(url, source.url)) return null;
    try {
      return articleText((await _get(url)).text);
    } on HttpProblem {
      return null;
    } on _BadStatus {
      return null;
    }
  }

  static bool _sameSite(Uri a, Uri b) => siteOf(a.host) == siteOf(b.host);

  // ---------------------------------------------------------------- PubMed

  Future<List<SourceCandidate>> _pubmed(SourceConfig source) async {
    Uri eutils(String program, Map<String, String> query) => source.url
        .resolve(program)
        .replace(
          queryParameters: {'db': 'pubmed', 'tool': 'steadyish', ...query},
        );
    final search = await _get(
      eutils('esearch.fcgi', {
        'term': source.query,
        'retmode': 'json',
        'retmax': '${source.maxItems}',
        'reldate': '${source.days}',
        'datetype': 'edat',
        'sort': 'pub_date',
      }),
    );
    final ids = switch (search.json) {
      {'esearchresult': {'idlist': final List<Object?> list}} =>
        list.whereType<String>().toList(),
      _ => throw const FormatException('no result list'),
    };
    if (ids.isEmpty) return const [];
    final records = XmlDocument.parse(
      (await _get(
        eutils('efetch.fcgi', {'id': ids.join(','), 'retmode': 'xml'}),
      )).text,
    );
    return [
      for (final record in records.findAllElements('PubmedArticle'))
        ?_pubmedRecord(source, record),
    ];
  }

  static SourceCandidate? _pubmedRecord(SourceConfig source, XmlElement r) {
    String text(String name) =>
        cleanText(r.findAllElements(name).firstOrNull?.innerXml ?? '');
    final pmid = text('PMID');
    final published =
        _xmlDate(r.findAllElements('ArticleDate').firstOrNull) ??
        _xmlDate(
          r
              .findAllElements('PubMedPubDate')
              .where((d) => d.getAttribute('PubStatus') == 'pubmed')
              .firstOrNull,
        );
    if (pmid.isEmpty || published == null) return null;
    final doi = r
        .findAllElements('ELocationID')
        .where((e) => e.getAttribute('EIdType') == 'doi')
        .firstOrNull
        ?.innerText
        .trim();
    final types = [
      for (final t in r.findAllElements('PublicationType')) t.innerText,
    ];
    return _study(
      source,
      title: text('ArticleTitle'),
      text: [
        for (final part in r.findAllElements('AbstractText'))
          [
            if (part.getAttribute('Label') case final label?) '$label:',
            cleanText(part.innerXml),
          ].join(' '),
      ].join(' '),
      publisher: text('Title'),
      publishedOn: published,
      types: types,
      doi: doi,
      pmid: pmid,
      retracted: r
          .findAllElements('CommentsCorrections')
          .any((c) => c.getAttribute('RefType') == 'RetractionIn'),
    );
  }

  static DateTime? _xmlDate(XmlElement? date) {
    int? part(String name) =>
        int.tryParse(date?.getElement(name)?.innerText ?? '');
    final (year, month, day) = (part('Year'), part('Month'), part('Day'));
    return year == null || month == null || day == null
        ? null
        : DateTime.utc(year, month, day);
  }

  // ------------------------------------------------------------ Europe PMC

  Future<List<SourceCandidate>> _europePmc(SourceConfig source) async {
    final from = today.subtract(Duration(days: source.days));
    final reply = await _get(
      source.url.replace(
        queryParameters: {
          'query':
              '${source.query} AND FIRST_PDATE:'
              '[${formatWireDate(from)} TO ${formatWireDate(today)}]',
          'format': 'json',
          'resultType': 'core',
          'pageSize': '${source.maxItems}',
          'sort': 'P_PDATE_D desc',
        },
      ),
    );
    final results = switch (reply.json) {
      {'resultList': {'result': final List<Object?> list}} => list,
      _ => throw const FormatException('no result list'),
    };
    return [
      for (final result in results)
        if (result case {
          'pmid': final String pmid,
          'title': final String title,
          'abstractText': final String text,
          'firstPublicationDate': final String date,
          'journalInfo': {'journal': {'title': final String journal}},
        })
          if (DateTime.tryParse('${date}T00:00:00Z') case final published?)
            _study(
              source,
              title: cleanText(title),
              text: cleanText(text),
              publisher: cleanText(journal),
              publishedOn: published,
              types: switch (result) {
                {'pubTypeList': {'pubType': final List<Object?> types}} =>
                  types.whereType<String>().toList(),
                _ => const [],
              },
              doi: result['doi'] as String?,
              pmid: pmid,
            ),
    ];
  }

  static SourceCandidate _study(
    SourceConfig source, {
    required String title,
    required String text,
    required String publisher,
    required DateTime publishedOn,
    required List<String> types,
    required String? doi,
    required String pmid,
    bool retracted = false,
  }) => SourceCandidate(
    sourceId: source.id,
    url: doi == null
        ? 'https://pubmed.ncbi.nlm.nih.gov/$pmid/'
        : 'https://doi.org/$doi',
    title: title.replaceFirst(RegExp(r'\.$'), ''),
    text: text,
    // PubMed adds long subtitles after a spaced colon.
    publisher: publisher.split(' : ').first,
    publishedOn: publishedOn,
    kind:
        types.any(
          (t) =>
              RegExp('review|meta-analysis', caseSensitive: false).hasMatch(t),
        )
        ? SourceKind.review
        : source.itemKind,
    publicationTypes: types,
    doi: doi,
    licenseTier: source.licenseTier,
    retracted: retracted,
  );
}

final class _BadStatus implements Exception {
  const _BadStatus(this.status);

  final int status;
}

/// The part of a host name that says whose site it is.
///
/// Good enough for the organizations we link to, which all use plain .org,
/// .com, .net or .gov names.
String siteOf(String host) {
  final parts = host.toLowerCase().split('.');
  return parts.length <= 2
      ? parts.join('.')
      : parts.skip(parts.length - 2).join('.');
}

const _months = [
  'jan', 'feb', 'mar', 'apr', 'may', 'jun', //
  'jul', 'aug', 'sep', 'oct', 'nov', 'dec',
];
const _zones = {
  'edt': -4, 'est': -5, 'cdt': -5, 'cst': -6, //
  'mdt': -6, 'mst': -7, 'pdt': -7, 'pst': -8,
};

/// Reads a feed date such as `Fri, 15 Jan 2027 09:30:00 -0800`.
DateTime? parseFeedDate(String text) {
  final m = RegExp(
    r'(\d{1,2})\s+([a-z]{3})[a-z]*\s+(\d{4})\s+(\d{1,2}):(\d{2})(?::(\d{2}))?\s*([+-]\d{4}|[a-z]+)?',
    caseSensitive: false,
  ).firstMatch(text);
  if (m == null) return null;
  final month = _months.indexOf(m[2]!.toLowerCase()) + 1;
  if (month == 0) return null;
  final zone = m[7]?.toLowerCase() ?? 'gmt';
  final offset = zone.startsWith(RegExp('[+-]'))
      ? Duration(
              hours: int.parse(zone.substring(1, 3)),
              minutes: int.parse(zone.substring(3)),
            ) *
            (zone.startsWith('-') ? -1 : 1)
      : Duration(hours: _zones[zone] ?? 0);
  return DateTime.utc(
    int.parse(m[3]!),
    month,
    int.parse(m[1]!),
    int.parse(m[4]!),
    int.parse(m[5]!),
    int.parse(m[6] ?? '0'),
  ).subtract(offset);
}
