import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:jaspr/server.dart';
import 'package:steadyish_core/steadyish_core.dart';

import 'pages/about.dart';
import 'pages/accessibility.dart';
import 'pages/corrections.dart';
import 'pages/field_guide.dart';
import 'pages/home.dart';
import 'pages/methodology.dart';
import 'pages/not_found.dart';
import 'pages/privacy.dart';
import 'pages/support.dart';
import 'site_inputs.dart';
import 'site_page.dart';

/// Renders the whole website and returns its files by path.
Future<Map<String, Uint8List>> buildSite(SiteInputs inputs) async {
  Jaspr.initializeApp();
  final css = utf8.encode(_stylesheet(inputs));
  final cssPath =
      'assets/site.${AudioDigest.sha256Hex(css).substring(0, 12)}.css';
  final pages = [
    homePage(inputs),
    fieldGuidePage(inputs),
    methodologyPage(inputs),
    aboutPage(inputs),
    correctionsPage(inputs),
    accessibilityPage(inputs),
    privacyPage(inputs),
    supportPage(inputs),
    notFoundPage(inputs),
  ];
  return {
    for (final page in pages) page.file: await _render(page, inputs, cssPath),
    cssPath: css,
    ...inputs.assets,
    'sitemap.xml': utf8.encode(_sitemap(pages, inputs)),
    'robots.txt': utf8.encode(
      'User-agent: *\n'
      'Allow: /\n'
      'Sitemap: ${inputs.site.canonicalOrigin}/sitemap.xml\n',
    ),
    '.well-known/security.txt': utf8.encode(_securityTxt(inputs.site)),
  };
}

Future<Uint8List> _render(
  SitePage page,
  SiteInputs inputs,
  String cssPath,
) async {
  final reply = await IOOverrides.runZoned(
    () => renderComponent(
      PageShell(page, inputs, stylesheet: '/$cssPath'),
      standalone: true,
    ),
    stdout: _NoOutput.new,
  );
  if (reply.statusCode != 200) {
    throw StateError('${page.route} did not render.');
  }
  return utf8.encode('<!DOCTYPE html>\n${utf8.decode(reply.body)}\n');
}

/// Jaspr prints advice to add a script whenever a page has none. Having none is
/// the point here. Errors still reach stderr.
final class _NoOutput implements Stdout {
  @override
  Object? noSuchMethod(Invocation invocation) => null;
}

String _stylesheet(SiteInputs inputs) =>
    '${inputs.tokenCss}\n${_breathCss(inputs.seed.resets.first.hapticPattern)}'
    '\n${inputs.css}';

/// Times the breath preview from the same numbers as the app.
String _breathCss(HapticPattern breath) {
  String percent(int ms) =>
      '${(ms * 100 / breath.cycleMs).toStringAsFixed(2)}%';
  final more = breath.inhaleMs;
  final out = more + breath.topUpInhaleMs;
  final rest = out + breath.exhaleMs;
  String word(String name, int from, int to) =>
      '@keyframes word-$name {\n'
      '  0% { opacity: ${from == 0 ? 1 : 0}; }\n'
      '${from == 0 ? '' : '  ${percent(from)} { opacity: 1; }\n'}'
      '${to == breath.cycleMs ? '' : '  ${percent(to)} { opacity: 0; }\n'}'
      '}\n\n';
  return '/* Written from the first reset in config/resets_seed.json. */\n'
      ':root {\n'
      '  --breath: ${breath.cycleMs}ms;\n'
      '  --breaths: ${breath.cycles};\n'
      '}\n\n'
      '@keyframes press {\n'
      '  0% { transform: none; }\n'
      '  ${percent(more)} { transform: scale(1.05); }\n'
      '  ${percent(out)} { transform: scale(1.08); }\n'
      '  ${percent(rest)}, 100% { transform: none; }\n'
      '}\n\n'
      '${word('in', 0, more)}${word('more', more, out)}'
      '${word('out', out, rest)}${word('rest', rest, breath.cycleMs)}';
}

String _sitemap(List<SitePage> pages, SiteInputs inputs) {
  final out = StringBuffer(
    '<?xml version="1.0" encoding="UTF-8"?>\n'
    '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n',
  );
  for (final page in pages.where((p) => p.inSearch)) {
    out.writeln(
      '  <url><loc>${inputs.site.canonicalOrigin}${page.route}</loc></url>',
    );
  }
  out.writeln('</urlset>');
  return '$out';
}

String _securityTxt(SiteConfig site) =>
    'Contact: mailto:${site.securityContact}\n'
    'Contact: ${site.repositoryUrl}/security/advisories/new\n'
    'Expires: ${formatWireInstant(site.securityTxtExpires)}\n'
    'Preferred-Languages: en\n'
    'Canonical: ${site.canonicalOrigin}/.well-known/security.txt\n'
    'Policy: ${site.repositoryUrl}/blob/main/SECURITY.md\n';
