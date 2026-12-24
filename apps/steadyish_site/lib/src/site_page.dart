import 'package:jaspr/dom.dart';
import 'package:jaspr/server.dart';
import 'package:steadyish_core/steadyish_core.dart';

import 'components/marks.dart';
import 'markup.dart';
import 'site_inputs.dart';

/// One page before it becomes a file.
final class SitePage {
  /// Creates a page.
  const SitePage({
    required this.route,
    required this.title,
    required this.description,
    required this.body,
    this.type = 'WebPage',
    this.inSearch = true,
    this.classes = 'page',
  });

  /// Address, such as `/privacy`.
  final String route;

  /// Text of the browser tab.
  final String title;

  /// One sentence for search results and link previews.
  final String description;

  /// What sits inside `main`.
  final List<Component> body;

  /// Schema.org type of the page.
  final String type;

  /// False for the error page.
  final bool inSearch;

  /// Class of the `main` element, if it needs one.
  final String? classes;

  /// Path of the file, without a leading slash.
  String get file => switch (route) {
    '/' => 'index.html',
    _ when route.endsWith('.html') => route.substring(1),
    _ => '${route.substring(1)}.html',
  };
}

const _navigation = {
  '/field-guide': 'Field guide',
  '/methodology': 'How we check',
  '/about': 'About',
  '/support': 'Support',
};

const _smallPrint = {
  '/corrections': 'Corrections',
  '/accessibility': 'Accessibility',
  '/privacy': 'Privacy',
};

/// Head, header and footer around a [page].
final class PageShell extends StatelessComponent {
  /// Wraps [page].
  const PageShell(this.page, this.inputs, {required this.stylesheet});

  /// The page.
  final SitePage page;

  /// Site-wide values.
  final SiteInputs inputs;

  /// Address of the stylesheet.
  final String stylesheet;

  @override
  Component build(BuildContext context) => Component.element(
    tag: 'html',
    attributes: const {'lang': 'en'},
    children: [
      head(_head()),
      body([
        a([t('Skip to the page')], href: '#main', classes: 'skip'),
        _header(),
        main_(
          [
            property('name', page.title),
            property('description', page.description),
            ...page.body,
          ],
          id: 'main',
          classes: page.classes,
          attributes: scope(page.type),
        ),
        _footer(),
      ]),
    ],
  );

  List<Component> _head() {
    final origin = inputs.site.canonicalOrigin;
    Component tag(String name, Map<String, String> attributes) =>
        Component.element(tag: name, attributes: attributes);
    Component toolbar(PaletteId id, String scheme) => tag('meta', {
      'name': 'theme-color',
      'media': '(prefers-color-scheme: $scheme)',
      'content': inputs.tokens.palettes[id]![ColorRole.canvas].hex,
    });
    return [
      tag('meta', const {'charset': 'utf-8'}),
      tag('meta', const {
        'name': 'viewport',
        'content': 'width=device-width, initial-scale=1',
      }),
      Component.element(tag: 'title', children: [t(page.title)]),
      tag('meta', {'name': 'description', 'content': page.description}),
      if (page.inSearch)
        tag('link', {'rel': 'canonical', 'href': '$origin${page.route}'})
      else
        tag('meta', const {'name': 'robots', 'content': 'noindex'}),
      tag('meta', const {'name': 'color-scheme', 'content': 'light dark'}),
      toolbar(PaletteId.daylight, 'light'),
      toolbar(PaletteId.evening, 'dark'),
      for (final MapEntry(:key, :value) in {
        'og:type': 'website',
        'og:site_name': AppCopy.appName,
        'og:title': page.title,
        'og:description': page.description,
        if (page.inSearch) 'og:url': '$origin${page.route}',
        'og:image': '$origin/social-card.png',
        'og:image:alt': 'A spirit level with its bubble a little off center.',
      }.entries)
        tag('meta', {'property': key, 'content': value}),
      tag('meta', const {
        'name': 'twitter:card',
        'content': 'summary_large_image',
      }),
      tag('link', const {
        'rel': 'icon',
        'href': '/icon.svg',
        'type': 'image/svg+xml',
      }),
      tag('link', const {
        'rel': 'apple-touch-icon',
        'href': '/apple-touch-icon.png',
      }),
      for (final font in const ['Besley-Display', 'AtkinsonHyperlegibleNext'])
        tag('link', {
          'rel': 'preload',
          'href': '/fonts/$font.woff2',
          'as': 'font',
          'type': 'font/woff2',
          'crossorigin': '',
        }),
      tag('link', {'rel': 'stylesheet', 'href': stylesheet}),
    ];
  }

  Component _navLink(String route, String label) => a(
    [t(label)],
    href: route,
    attributes: {if (route == page.route) 'aria-current': 'page'},
  );

  Component _header() => header([
    a(
      [const LevelMark(), t(AppCopy.appName)],
      href: '/',
      classes: 'wordmark',
      attributes: {if (page.route == '/') 'aria-current': 'page'},
    ),
    nav(
      [
        for (final MapEntry(:key, :value) in _navigation.entries)
          _navLink(key, value),
      ],
      classes: 'site-nav',
      attributes: const {'aria-label': 'Main'},
    ),
  ], classes: 'site-header');

  Component _footer() => footer([
    div([
      p([
        a(
          [t(AppCopy.crisisLinkLabel)],
          href: '/support#crisis',
          classes: 'crisis-link',
        ),
      ]),
      para('${AppCopy.crisisPrimary}.'),
    ], classes: 'footer-crisis'),
    nav(
      [
        for (final MapEntry(:key, :value) in {
          ..._navigation,
          ..._smallPrint,
        }.entries)
          _navLink(key, value),
        a([t('Code on GitHub')], href: inputs.site.repositoryUrl),
      ],
      classes: 'footer-nav',
      attributes: const {'aria-label': 'Everything else'},
    ),
    para(AppCopy.disclaimer, classes: 'footer-note'),
  ], classes: 'site-footer');
}
