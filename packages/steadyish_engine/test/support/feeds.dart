/// One made-up story in a feed.
typedef Story = ({String title, String link, String date, String body});

/// An RSS feed with made-up stories.
String rss(List<Story> stories) =>
    '''
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0"><channel><title>Feed</title>
${[for (final s in stories) '<item><title>${s.title}</title><link>${s.link}</link>'
              '<pubDate>${s.date}</pubDate><description><![CDATA[${s.body}]]>'
              '</description></item>'].join('\n')}
</channel></rss>'''
        .trim();

/// Two made-up PubMed records. The second one is a retracted review.
const pubmedXml = '''
<?xml version="1.0" ?>
<PubmedArticleSet>
<PubmedArticle><MedlineCitation>
  <PMID Version="1">101</PMID>
  <Article PubModel="Print-Electronic">
    <Journal><Title>Psycho-Oncology</Title><ISOAbbreviation>Psychooncology</ISOAbbreviation></Journal>
    <ArticleTitle>A sleep program for <i>partners</i> of people with cancer.</ArticleTitle>
    <ELocationID EIdType="doi" ValidYN="Y">10.1002/pon.70001</ELocationID>
    <Abstract>
      <AbstractText Label="BACKGROUND">Partners sleep badly.</AbstractText>
      <AbstractText Label="RESULTS">Partners slept 32 minutes more a night.</AbstractText>
    </Abstract>
    <PublicationTypeList><PublicationType UI="D016449">Randomized Controlled Trial</PublicationType></PublicationTypeList>
    <ArticleDate DateType="Electronic"><Year>2027</Year><Month>01</Month><Day>09</Day></ArticleDate>
  </Article>
</MedlineCitation>
<PubmedData><History>
  <PubMedPubDate PubStatus="pubmed"><Year>2027</Year><Month>1</Month><Day>10</Day></PubMedPubDate>
</History></PubmedData></PubmedArticle>
<PubmedArticle><MedlineCitation>
  <PMID Version="1">102</PMID>
  <Article PubModel="Print">
    <Journal><Title>Cancer Nursing : an international journal</Title></Journal>
    <ArticleTitle>Respite for caregivers: a systematic review.</ArticleTitle>
    <Abstract><AbstractText>We looked at respite.</AbstractText></Abstract>
    <PublicationTypeList><PublicationType UI="D000078182">Systematic Review</PublicationType></PublicationTypeList>
  </Article>
  <CommentsCorrectionsList><CommentsCorrections RefType="RetractionIn"><RefSource>x</RefSource></CommentsCorrections></CommentsCorrectionsList>
</MedlineCitation>
<PubmedData><History>
  <PubMedPubDate PubStatus="received"><Year>2026</Year><Month>3</Month><Day>1</Day></PubMedPubDate>
  <PubMedPubDate PubStatus="pubmed"><Year>2027</Year><Month>1</Month><Day>11</Day></PubMedPubDate>
</History></PubmedData></PubmedArticle>
</PubmedArticleSet>''';

/// One made-up Europe PMC result.
const europePmc = {
  'resultList': {
    'result': [
      {
        'pmid': '201',
        'doi': '10.1007/s00520-027-00001-1',
        'title': 'Couples and money during chemotherapy.',
        'abstractText':
            '<h4>Background</h4>Couples were asked about bills. '
            '<h4>Results</h4>Most had put off a purchase.',
        'firstPublicationDate': '2027-01-08',
        'journalInfo': {
          'journal': {'title': 'Supportive Care in Cancer'},
        },
        'pubTypeList': {
          'pubType': ['research-article', 'Journal Article'],
        },
      },
    ],
  },
};
