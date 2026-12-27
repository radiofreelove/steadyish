import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:jaspr/server.dart';
import 'package:steadyish_core/steadyish_core.dart';

import 'breath.dart';
import 'css.dart';
import 'levels/lifelines_level.dart';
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
  final (siteCssText, homeCssText) = _stylesheets(inputs);
  final siteCss = utf8.encode(siteCssText);
  final homeCss = utf8.encode(homeCssText);
  final siteCssPath =
      'assets/site.${AudioDigest.sha256Hex(siteCss).substring(0, 12)}.css';
  final homeCssPath =
      'assets/home.${AudioDigest.sha256Hex(homeCss).substring(0, 12)}.css';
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
    for (final page in pages)
      page.file: await _render(
        page,
        inputs,
        page.route == '/'
            ? ['/$siteCssPath', '/$homeCssPath']
            : ['/$siteCssPath'],
      ),
    siteCssPath: siteCss,
    homeCssPath: homeCss,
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
  List<String> stylesheets,
) async {
  final reply = await IOOverrides.runZoned(
    () => renderComponent(
      PageShell(page, inputs, stylesheets: stylesheets),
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

(String site, String home) _stylesheets(SiteInputs inputs) {
  final lifelines = lifelineCss(inputs.edition.lifelines);
  final breath = breathCss(inputs.edition.resets);
  final siteTokens = pruneTokenCss(
    inputs.tokenCss,
    [inputs.css],
    zones: const {'house', 'lifelines'},
  );
  final sharedRootProps = rootCustomProperties(siteTokens);
  final homeTokens = pruneTokenCss(
    inputs.tokenCss,
    [inputs.css, inputs.homeCss, lifelines, breath],
    zones: const {'resets', 'shield'},
    includeFontFace: false,
    includeRootNonCustom: false,
    excludeRootProps: sharedRootProps,
  );
  return (
    minifyCss('$siteTokens\n${inputs.css}'),
    minifyCss('$homeTokens\n${inputs.homeCss}\n$lifelines\n$breath'),
  );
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
