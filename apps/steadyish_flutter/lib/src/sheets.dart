import 'package:flutter/widgets.dart';
import 'package:steadyish_core/steadyish_core.dart';

import 'controls.dart';
import 'generated/design_tokens.g.dart';
import 'lifelines_tab.dart';
import 'look.dart';
import 'paper.dart';
import 'twin_model.dart';

/// The page behind an open sheet, the only thing in the app that is see-through.
const dimmed = Color(0x66000000);

/// The frame around each of the five sheets.
final class SheetFrame extends StatelessWidget {
  /// Creates an open sheet.
  const SheetFrame({required this.model, required this.sheet, super.key});

  /// State of the app.
  final TwinModel model;

  /// Which one.
  final TwinSheet sheet;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final screen = MediaQuery.sizeOf(context);
    final isWide = screen.width >= LayoutRules.oneBarFromPt;
    final close = Align(
      alignment: look.isRightHanded
          ? Alignment.centerRight
          : Alignment.centerLeft,
      heightFactor: 1,
      child: ActionButton(UiText.close.text, onTap: () => model.show(null)),
    );
    return ColoredBox(
      color: dimmed,
      child: SafeArea(
        bottom: false,
        child: Align(
          alignment: isWide ? Alignment.center : Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: isWide
                ? const BoxConstraints(maxWidth: 580, maxHeight: 640)
                : const BoxConstraints.expand(),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(Radii.panel),
              child: PadGrid(
                child: Column(
                  children: [
                    if (!look.utilitiesInFlow) ...[
                      Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: look.margin,
                          vertical: Space.snug,
                        ),
                        child: close,
                      ),
                      const Hairline(),
                    ],
                    Expanded(
                      child: ReadingPage(
                        name: 'sheet.${sheet.name}',
                        children: [
                          if (look.utilitiesInFlow) close,
                          ..._content(look),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _content(Look look) => switch (sheet) {
    TwinSheet.comfort => _comfort(),
    TwinSheet.about => _about(look),
    TwinSheet.crisis => _crisis(look),
    TwinSheet.saved => _saved(),
    TwinSheet.glossary => _glossary(look),
  };

  static Widget _title(String text) =>
      Words(text, kind: TextKind.screenTitle, isHeading: true);

  Widget _link(String title, String address, {String? subject}) => ActionButton(
    title,
    label: subject == null ? title : '$title, $subject',
    isLink: true,
    onTap: () => model.opened.add(address),
  );

  // ---------------------------------------------------------------- comfort

  List<Widget> _comfort() {
    final comfort = model.state.comfort;
    ChoiceRow choice(String title, AppEvent event, {required bool isChosen}) =>
        ChoiceRow(
          title: title,
          isChosen: isChosen,
          onTap: () => model.send(event),
        );
    Widget group(UiText title, List<Widget> rows) => Section(
      title: title.text,
      gap: Space.snug,
      children: [PadCard(children: ruled(rows))],
    );
    return [
      _title(UiText.comfort.text),
      group(UiText.light, [
        choice(
          UiText.matchDevice.text,
          const SetPalette(null),
          isChosen: comfort.palette == null,
        ),
        for (final palette in PaletteId.values)
          choice(
            palette.label,
            SetPalette(palette),
            isChosen: comfort.palette == palette,
          ),
      ]),
      group(UiText.textSize, [
        for (final (index, name) in [
          UiText.sizeStandard,
          UiText.sizeLarger,
          UiText.sizeLargest,
        ].indexed)
          choice(
            name.text,
            SetScale(ComfortSettings.scales[index]),
            isChosen: comfort.scaleMilli == ComfortSettings.scales[index],
          ),
      ]),
      group(UiText.thumbSide, [
        for (final (side, name) in [
          (ThumbSide.right, UiText.rightThumb),
          (ThumbSide.left, UiText.leftThumb),
        ])
          choice(
            name.text,
            SetThumbSide(side),
            isChosen: comfort.thumbSide == side,
          ),
      ]),
      Section(
        title: UiText.downloadedAudio.text,
        gap: Space.snug,
        children: [Words(UiText.noAudio.text)],
      ),
    ];
  }

  // ------------------------------------------------------------------ about

  List<Widget> _about(Look look) {
    Widget small(String text) =>
        Words(text, kind: TextKind.note, color: look.colors.textSecondary);
    Widget column(List<Widget> children, {double gap = Space.tight}) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: gap,
      children: children,
    );
    return [
      _title(UiText.about.text),
      Words(UiText.aboutWhy.text, kind: TextKind.lead),
      Words(UiText.aboutCare.text),
      Words(UiText.aboutMaking.text),
      Words(UiText.aboutPrivacy.text),
      column([
        _link(UiText.howWeCheck.text, 'https://readsteadyish.com/methodology'),
        _link(UiText.visitSite.text, 'https://readsteadyish.com/'),
        _link(
          UiText.readTheCode.text,
          'https://github.com/radiofreelove/steadyish',
        ),
        _link(UiText.writeUs.text, 'mailto:editorial@readsteadyish.com'),
      ]),
      column([
        const Words(AppCopy.companionNod),
        _link(UiText.visitChairside.text, 'https://readchairside.com/'),
      ], gap: Space.snug),
      column([
        const Words(
          AppCopy.dedicationHeader,
          kind: TextKind.cardTitle,
          isHeading: true,
        ),
        const Words(AppCopy.dedicationBody),
      ], gap: Space.hair),
      column([small(AppCopy.disclaimer), small(UiText.fontCredit.text)]),
    ];
  }

  // ----------------------------------------------------------------- crisis

  List<Widget> _crisis(Look look) => [
    _title(AppCopy.crisisLinkLabel),
    Words(UiText.emergency.text, kind: TextKind.lead),
    for (final line in model.edition.crisisHelplines)
      PadCard(
        children: [
          CardBody(
            children: [
              Words(line.name, kind: TextKind.cardTitle, isHeading: true),
              Words(line.availability),
              // Written out for an iPad, which cannot make the call.
              Words(line.phoneOrSms, kind: TextKind.sectionTitle),
              if (line.phoneOrSms == UiText.crisisShort.text)
                ActionRow(
                  main: ActionButton.main(
                    UiText.call988.text,
                    isLink: true,
                    onTap: () => model.opened.add('tel:988'),
                  ),
                  other: _link(UiText.text988.text, 'sms:988'),
                )
              else
                ActionRow(
                  main: ActionButton.main(
                    UiText.callHelpline.text,
                    isLink: true,
                    onTap: () => model.opened.add('tel:${line.phoneOrSms}'),
                  ),
                ),
            ],
          ),
        ],
      ),
    Words(UiText.crisisOffline.text, color: look.colors.textSecondary),
  ];

  // ------------------------------------------------------------------ saved

  List<Widget> _saved() {
    final programs = AppView.savedLifelines(model.edition, model.state);
    return [
      _title(UiText.savedTitle.text),
      if (programs.isEmpty) Words(UiText.savedEmpty.text),
      for (final program in programs)
        ProgramCard(model: model, program: program),
    ];
  }

  // --------------------------------------------------------------- glossary

  /// The idea behind the open reset comes first.
  List<Widget> _glossary(Look look) {
    final first = model.openReset?.evidenceMechanism;
    return [
      _title(UiText.glossaryTitle.text),
      Words(UiText.glossaryLead.text, color: look.colors.textSecondary),
      for (final entry in [
        ...mechanismGlossary.where((e) => e.mechanism == first),
        ...mechanismGlossary.where((e) => e.mechanism != first),
      ])
        PadCard(
          children: [
            CardBody(
              children: [
                Words(
                  entry.mechanism.label,
                  kind: TextKind.cardTitle,
                  isHeading: true,
                ),
                Words(entry.whatItIs),
                LabeledText(
                  label: UiText.whatStudiesShow.text,
                  text: entry.whatStudiesShow,
                ),
                _link(
                  UiText.seeStudy.text,
                  entry.citationUrl,
                  subject: entry.mechanism.label,
                ),
              ],
            ),
          ],
        ),
    ];
  }
}
