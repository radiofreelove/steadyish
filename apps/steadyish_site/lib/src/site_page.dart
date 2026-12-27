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
    this.zone = PaintZone.house,
    this.inSearch = true,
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

  /// The paint on its walls.
  final PaintZone zone;

  /// False for the error page.
  final bool inSearch;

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

/// Says what is on the picture in link previews.
const _cardAlt =
    'Got a minute? Three painted bays answer: 5 minutes to apply for something '
    'real, 65 seconds to get your shoulders down, 0 minutes to send a text and '
    'be done.';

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
          attributes: scope(page.type),
        ),
        _footer(),
      ], classes: page.zone.wire),
    ],
  );

  List<Component> _head() {
    final origin = inputs.site.canonicalOrigin;
    Component tag(String name, Map<String, String> attributes) =>
        Component.element(tag: name, attributes: attributes);
    Component toolbar(PaletteId id, String scheme) => tag('meta', {
      'name': 'theme-color',
      'media': '(prefers-color-scheme: $scheme)',
      'content': inputs.tokens.palettes[id]!.zones[page.zone]!.field.fill.hex,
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
        'og:image:alt': _cardAlt,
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
      for (final font in const ['Anybody', 'RadioCanada'])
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

  Component _header() {
    final lifeline = inputs.edition.crisisHelplines.firstWhere(
      (h) => h.phoneOrSms == WireLimits.crisisNumber,
    );
    final helpline = inputs.edition.crisisHelplines.firstWhere(
      (h) => h.phoneOrSms == WireLimits.cancerHelplineNumber,
    );
    final helplineTel = 'tel:+1${helpline.phoneOrSms.replaceAll('-', '')}';
    return header([
      a(
        [const Wordmark()],
        href: '/',
        classes: 'home',
        attributes: {if (page.route == '/') 'aria-current': 'page'},
      ),
      nav(
        [
          for (final MapEntry(:key, :value) in _navigation.entries)
            _navLink(key, value),
        ],
        classes: 'tray',
        attributes: const {'aria-label': 'Main'},
      ),
      details([
        summary(
          [t(UiText.crisisShort.text)],
          classes: 'help',
          attributes: const {
            'aria-label': '${AppCopy.crisisLinkLabel} Call or text 988.',
          },
        ),
        div([
          p([t(AppCopy.crisisLinkLabel)], classes: 'help-title'),
          para('${lifeline.availability}.', classes: 'help-note'),
          div([
            a(
              [const Mark(Glyph.phone), t(UiText.call988.text)],
              href: 'tel:${lifeline.phoneOrSms}',
              classes: 'key',
            ),
            a(
              [t(UiText.text988.text)],
              href: 'sms:${lifeline.phoneOrSms}',
              classes: 'key key-quiet',
            ),
            a(
              [t(UiText.callHelpline.text)],
              href: helplineTel,
              classes: 'key key-quiet',
            ),
          ], classes: 'keys'),
          para(
            '${helpline.name}. ${helpline.availability}.',
            classes: 'help-note',
          ),
          a([t('More crisis options on Support')], href: '/support#crisis'),
        ], classes: 'help-panel house'),
      ], classes: 'help-menu'),
    ], classes: 'top');
  }

  Component _footer() {
    final lifeline = inputs.edition.crisisHelplines.firstWhere(
      (h) => h.phoneOrSms == WireLimits.crisisNumber,
    );
    final helpline = inputs.edition.crisisHelplines.firstWhere(
      (h) => h.phoneOrSms == WireLimits.cancerHelplineNumber,
    );
    final helplineTel = 'tel:+1${helpline.phoneOrSms.replaceAll('-', '')}';
    return footer([
      div([
        div([
          a(
            [t(UiText.crisisShort.text)],
            href: '/support#crisis',
            classes: 'foot-number',
            attributes: const {'tabindex': '-1', 'aria-hidden': 'true'},
          ),
          div([
            p([
              a([t(AppCopy.crisisLinkLabel)], href: '/support#crisis'),
            ], classes: 'foot-title'),
            para('${AppCopy.crisisPrimary}.'),
            para('${AppCopy.crisisSecondary}.'),
            div([
              a(
                [const Mark(Glyph.phone), t(UiText.call988.text)],
                href: 'tel:${lifeline.phoneOrSms}',
                classes: 'key',
              ),
              a(
                [t(UiText.text988.text)],
                href: 'sms:${lifeline.phoneOrSms}',
                classes: 'key key-quiet',
              ),
              a(
                [t(UiText.callHelpline.text)],
                href: helplineTel,
                classes: 'key key-quiet',
              ),
            ], classes: 'keys'),
          ]),
        ], classes: 'foot-help'),
        nav(
          [
            for (final MapEntry(:key, :value) in {
              ..._navigation,
              ..._smallPrint,
            }.entries)
              _navLink(key, value),
            a([t('Code on GitHub')], href: inputs.site.repositoryUrl),
          ],
          classes: 'foot-nav',
          attributes: const {'aria-label': 'Everything else'},
        ),
        para(AppCopy.disclaimer, classes: 'foot-note'),
      ], classes: 'wall'),
    ], classes: 'foot house');
  }
}
