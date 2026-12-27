import 'package:steadyish_site/src/html_minify.dart';
import 'package:test/test.dart';

void main() {
  group('minifyHtml', () {
    test('strips inter-tag newlines and indentation', () {
      const raw = '''
<html lang="en">
  <head>
    <meta charset="utf-8"/>
    <title>Steadyish</title>
  </head>
  <body>
    <main>
      <p>Hello</p>
    </main>
  </body>
</html>
''';
      expect(
        minifyHtml(raw),
        '<html lang="en"><head><meta charset="utf-8"/><title>Steadyish</title>'
        '</head><body><main><p>Hello</p></main></body></html>',
      );
    });

    test('preserves inline inter-tag spaces without newlines', () {
      const raw = '''
<section class="wall ask">
  <h1 class="painted painted-ask"><span>Got a</span> <span>minute?</span></h1>
</section>
''';
      expect(
        minifyHtml(raw),
        '<section class="wall ask">'
        '<h1 class="painted painted-ask"><span>Got a</span> <span>minute?</span></h1>'
        '</section>',
      );
    });

    test(
      'collapses wrapped text-node newlines and indentation to a single space',
      () {
        const raw = '''
<p class="lead">
  The link may be old, or we moved something. The <a href="/field-guide">field guide</a> and the <a href="/">front page</a>
   are still where they were.
</p>
''';
        expect(
          minifyHtml(raw),
          '<p class="lead"> The link may be old, or we moved something. '
          'The <a href="/field-guide">field guide</a> and the <a href="/">front page</a> '
          'are still where they were. </p>',
        );
      },
    );

    test('preserves wrapped space before inline opening tags', () {
      const raw = '''
<p>
  Visit our companion project, Chairside, at
  <a href="https://readchairside.com">readchairside.com</a>.
</p>
''';
      expect(
        minifyHtml(raw),
        '<p> Visit our companion project, Chairside, at '
        '<a href="https://readchairside.com">readchairside.com</a>. </p>',
      );
    });

    test('preserves contents verbatim inside pre, code, textarea, script, and style', () {
      const raw = '''
<div>
  <pre class="sample">
    line 1
      line 2
  </pre>
  <code>  a   b
  c  </code>
  <textarea rows="3">
    keep   spaces
    and newlines
  </textarea>
  <script>
    if (a < b && c > d) {
      const s = "<div>\\n  keep</div>";
    }
  </script>
  <style>
    .a > .b {
      content: "  keep  ";
    }
  </style>
</div>
''';
      final out = minifyHtml(raw);
      expect(
        out,
        contains('<pre class="sample">\n    line 1\n      line 2\n  </pre>'),
      );
      expect(out, contains('<code>  a   b\n  c  </code>'));
      expect(
        out,
        contains(
          '<textarea rows="3">\n    keep   spaces\n    and newlines\n  </textarea>',
        ),
      );
      expect(
        out,
        contains(
          '<script>\n    if (a < b && c > d) {\n'
          '      const s = "<div>\\n  keep</div>";\n    }\n  </script>',
        ),
      );
      expect(
        out,
        contains(
          '<style>\n    .a > .b {\n      content: "  keep  ";\n    }\n  </style>',
        ),
      );
      expect(out, isNot(contains('</pre>\n')));
      expect(out, isNot(contains('</code>\n')));
    });

    test(
      'tracks verbatim tags case-insensitively and handles nested pre/code',
      () {
        const raw = '''
<div>
  <PRE><code>  nested
    block
  </code></PRE>
  <SCRIPT type="module">
    const x = 1;
  </SCRIPT>
</div>
''';
        expect(
          minifyHtml(raw),
          '<div><PRE><code>  nested\n    block\n  </code></PRE>'
          '<SCRIPT type="module">\n    const x = 1;\n  </SCRIPT></div>',
        );
      },
    );

    test('does not confuse tag prefixes or self-closing tags with verbatim elements', () {
      const raw = '''
<div>
  <prefix>
    <span>ok</span>
  </prefix>
  <script src="/app.js"/>
  <p>after</p>
</div>
''';
      expect(
        minifyHtml(raw),
        '<div><prefix><span>ok</span></prefix><script src="/app.js"/><p>after</p></div>',
      );
    });

    test('copies quoted attributes containing > or spaces and SVG paths verbatim', () {
      const raw = '''
<div>
  <a title="a > b  and  c" data-expr='1 > 0   ok' href="/">Link</a>
  <svg viewBox="0 0 24 24">
    <path d="M-100 200 300 -400Z"/>
  </svg>
</div>
''';
      expect(
        minifyHtml(raw),
        '<div><a title="a > b  and  c" data-expr=\'1 > 0   ok\' href="/">Link</a>'
        '<svg viewBox="0 0 24 24"><path d="M-100 200 300 -400Z"/></svg></div>',
      );
    });

    test('copies HTML comments verbatim even when they contain >', () {
      const raw = '''
<div>
  <!-- a > b
    kept -->
  <p>ok</p>
</div>
''';
      expect(minifyHtml(raw), '<div><!-- a > b\n    kept --><p>ok</p></div>');
    });

    test('handles empty input, CRLF line endings, and is idempotent', () {
      expect(minifyHtml(''), '');
      const crlf = '<div>\r\n  <p>hello</p>\r\n</div>\r\n';
      final once = minifyHtml(crlf);
      expect(once, '<div><p>hello</p></div>');
      expect(minifyHtml(once), once);
    });
  });
}
