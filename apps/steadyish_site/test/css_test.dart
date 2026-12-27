import 'package:steadyish_site/src/css.dart';
import 'package:test/test.dart';

void main() {
  group('pruneTokenCss', () {
    test('drops unreferenced custom properties across nested blocks', () {
      const tokens = '''
@font-face {
  font-family: "Anybody";
  src: url("/fonts/Anybody.woff2") format("woff2");
}
:root {
  color-scheme: light dark;
  --used: 1rem;
  --unused: 2rem;
}
@supports (color: light-dark(#111, #eee)) and selector(:has(a)) {
  @media (prefers-contrast: more) {
    .house {
      --field: light-dark(#efe8ec, #120c10);
      --dead-color: light-dark(#000, #fff);
    }
  }
}
''';
      const consumer = '''
body {
  padding: var(--used);
  background: var(--field);
}
''';
      final pruned = pruneTokenCss(tokens, [consumer]);
      expect(pruned, contains('@font-face'));
      expect(pruned, contains('color-scheme: light dark;'));
      expect(pruned, contains('--used: 1rem;'));
      expect(pruned, contains('--field: light-dark(#efe8ec, #120c10);'));
      expect(pruned, isNot(contains('--unused')));
      expect(pruned, isNot(contains('--dead-color')));
    });

    test('resolves transitive references and drops unused chains', () {
      const tokens = '''
:root {
  --primary: var(--base);
  --base: #22121b;
  --orphan-a: var(--orphan-b);
  --orphan-b: #999999;
}
''';
      const consumer = 'body { color: var(--primary); }';
      final pruned = pruneTokenCss(tokens, [consumer]);
      expect(pruned, contains('--primary: var(--base);'));
      expect(pruned, contains('--base: #22121b;'));
      expect(pruned, isNot(contains('--orphan-a')));
      expect(pruned, isNot(contains('--orphan-b')));
    });

    test('ignores var() mentions inside comments', () {
      const tokens = '''
:root {
  --real: 1rem;
  --commented: 2rem;
}
''';
      const consumer = '''
/* color: var(--commented); */
body { margin: var(--real); }
''';
      final pruned = pruneTokenCss(tokens, [consumer]);
      expect(pruned, contains('--real: 1rem;'));
      expect(pruned, isNot(contains('--commented')));
    });
  });

  group('minifyCss', () {
    test('strips comment blocks and redundant whitespace', () {
      const raw = '''
/* Leading comment */
:root {
  color-scheme: light dark;
  /* Inline comment */
  --pad: 1rem;
}
''';
      expect(minifyCss(raw), ':root{color-scheme:light dark;--pad:1rem}');
    });

    test('preserves calc() and math operator spacing', () {
      const raw = '''
.box {
  margin-left: calc(-1em * var(--l));
  width: calc((100% - var(--gap)) * 7 / 12 + var(--gap));
  font-size: clamp(1.1875rem, 1.05rem + 0.6vw, 1.5rem);
  opacity: calc(1 - max(var(--n) - var(--word), var(--word) - var(--n)));
}
''';
      final out = minifyCss(raw);
      expect(out, contains('calc(-1em * var(--l))'));
      expect(out, contains('calc((100% - var(--gap)) * 7 / 12 + var(--gap))'));
      expect(out, contains('clamp(1.1875rem,1.05rem + 0.6vw,1.5rem)'));
      expect(
        out,
        contains(
          'calc(1 - max(var(--n) - var(--word),var(--word) - var(--n)))',
        ),
      );
    });

    test('preserves quoted strings and url() verbatim', () {
      const raw = '''
@font-face {
  font-family: "Radio Canada";
  src: url( "/fonts/RadioCanada.woff2" ) format("woff2");
}
.note::after {
  content: "keep /* not a comment */ and  spaces; { }";
}
''';
      final out = minifyCss(raw);
      expect(out, contains('font-family:"Radio Canada"'));
      expect(
        out,
        contains('src:url("/fonts/RadioCanada.woff2") format("woff2")'),
      );
      expect(
        out,
        contains('content:"keep /* not a comment */ and  spaces; { }"'),
      );
    });

    test('preserves @supports, @media, and light-dark() syntax', () {
      const raw = '''
@supports not ((color: light-dark(#111111, #EEEEEE)) and selector(:has(a))) {
  :root {
    --dock: #2A1A22;
  }
}
@supports (color: light-dark(#111111, #EEEEEE)) and selector(:has(a)) {
  @media (prefers-contrast: more) {
    :root {
      --dock: light-dark(#180C12, #070406);
    }
  }
}
''';
      final out = minifyCss(raw);
      expect(
        out,
        contains(
          '@supports not ((color:light-dark(#111111,#EEEEEE)) and selector(:has(a))){',
        ),
      );
      expect(
        out,
        contains(
          '@supports (color:light-dark(#111111,#EEEEEE)) and selector(:has(a)){'
          '@media (prefers-contrast:more){'
          ':root{--dock:light-dark(#180C12,#070406)}}}',
        ),
      );
    });

    test('preserves descendant selectors including pseudo-classes', () {
      const raw = '''
tbody :is(th, td) {
  padding: 0.75rem 1.25rem;
}
.ask-keys :checked + label .plate {
  color: inherit;
}
.bench:has(#breathe:checked) :is(.sign, .words) {
  animation: var(--pace);
}
''';
      final out = minifyCss(raw);
      expect(out, contains('tbody :is(th,td){padding:0.75rem 1.25rem}'));
      expect(out, contains('.ask-keys :checked+label .plate{color:inherit}'));
      expect(
        out,
        contains(
          '.bench:has(#breathe:checked) :is(.sign,.words){animation:var(--pace)}',
        ),
      );
    });

    test('preserves @page, @media print, and attr(href) content strings', () {
      const raw = '''
@page {
  margin: 0.6in;
}
@media print {
  .help,
  .filter {
    display: none;
  }
  .dossier-foot > a.key[href^="http"]::after {
    content: " (" attr(href) ")";
    overflow-wrap: anywhere;
  }
}
''';
      final out = minifyCss(raw);
      expect(out, contains('@page{margin:0.6in}'));
      expect(out, contains('@media print{.help,.filter{display:none}'));
      expect(
        out,
        contains(
          '.dossier-foot>a.key[href^="http"]::after{'
          'content:" (" attr(href) ")";overflow-wrap:anywhere}}',
        ),
      );
    });
  });
}
