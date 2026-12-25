import 'package:jaspr/dom.dart';
import 'package:jaspr/server.dart';
import 'package:steadyish_core/steadyish_core.dart';

/// The Pocket Stone as a drawing that a stylesheet can move.
///
/// Everything follows one number, `--full`, which says how full the lungs are.
/// The outlines are the ones the apps use, a thousand units wide.
final class Stone extends StatelessComponent {
  /// Creates the stone.
  const Stone();

  /// Points around each outline.
  static const _points = 96;

  /// One lamp, up and to the left. A step that stands out catches it on its
  /// near side, and one that lies low on its far side.
  static const _light = {
    'lit': [(0, 'glow'), (50, 'none'), (50, 'none'), (100, 'dusk')],
    'dim': [(0, 'dark'), (50, 'none'), (100, 'haze')],
    'near': [(0, 'edge'), (50, 'haze'), (100, 'none')],
    'far': [(0, 'none'), (50, 'haze'), (100, 'rim')],
  };

  @override
  Component build(BuildContext context) {
    final out = StringBuffer(
      '<svg class="stone" aria-hidden="true" viewBox="0 0 1000 1040"><defs>',
    );
    for (var i = 0; i < StoneShape.steps; i++) {
      final step = StoneShape.step(i, thumbSide: ThumbSide.right);
      final edge = [
        for (final (x, y) in step.outline(_points))
          '${(x * 1000).toStringAsFixed(1)} ${(y * 1000).toStringAsFixed(1)}',
      ];
      out.write('<path id="stone-$i" d="M${edge.join(' ')}Z"/>');
    }
    for (var i = 0; i < StoneShape.steps; i++) {
      out.write('<clipPath id="cut-$i"><use href="#stone-$i"/></clipPath>');
    }
    for (final MapEntry(key: name, value: stops) in _light.entries) {
      out
        ..write('<linearGradient id="$name" ')
        ..write('x1=".14" y1=".02" x2=".81" y2=".98">');
      for (final (offset, color) in stops) {
        out.write('<stop class="ray-$color" offset="$offset%"/>');
      }
      out.write('</linearGradient>');
    }
    out.write(
      '<filter id="soft"><feGaussianBlur stdDeviation="26"/></filter></defs>',
    );

    void layers(int index, List<String> names) => out.writeAll([
      for (final name in names)
        '<use class="step-$name" href="#stone-$index"'
            '${switch (name) {
              'lit' || 'dim' => ' fill="url(#$name)"',
              'near' || 'far' => ' fill="none" stroke="url(#$name)"',
              'cast' => ' filter="url(#soft)"',
              _ => '',
            }}/>',
    ]);
    layers(0, ['cast', 'base']);
    out.write('<g class="stone-top"><g class="step step-0">');
    layers(0, ['face', 'lit', 'near']);
    out.write('</g>');
    for (var i = 1; i < StoneShape.steps; i++) {
      out.write('<g class="step step-$i" clip-path="url(#cut-${i - 1})">');
      layers(i, ['haze', 'shade', 'side', 'deep']);
      out.write('<g clip-path="url(#cut-$i)"><g class="step-sunk">');
      layers(i, ['face', 'dim']);
      out.write('</g>');
      layers(i, ['lit']);
      out.write('</g>');
      layers(i, ['far', 'near']);
      out.write('</g>');
    }
    out.write('</g></svg>');
    return RawText('$out');
  }
}
