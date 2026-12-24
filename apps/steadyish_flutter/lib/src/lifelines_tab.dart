import 'package:flutter/widgets.dart';
import 'package:steadyish_core/steadyish_core.dart';

import 'controls.dart';
import 'dock.dart';
import 'glyphs.dart';
import 'look.dart';
import 'paper.dart';
import 'twin_model.dart';

/// Tab 1: this week's cards and the field guide.
final class LifelinesTab extends StatelessWidget {
  /// Creates the tab.
  const LifelinesTab(this.model, {super.key});

  /// State of the app.
  final TwinModel model;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final state = model.state;
    final gone = state.retiredNotice;
    return ReadingPage(
      name: 'lifelines',
      children: [
        if (look.utilitiesInFlow) UtilityBar(open: model.show),
        PageTitle(title: AppCopy.tabLifelines, lead: UiText.lifelinesLead.text),
        Words(
          model.isBundled
              ? UiText.bundledGuide.text
              : UiText.editionOf.fill([longDay(model.edition.publishedAt)]),
          kind: TextKind.note,
          color: look.colors.textSecondary,
        ),
        if (gone > 0)
          PadCard(
            children: [
              CardBody(
                children: [
                  Words(
                    gone == 1
                        ? UiText.retiredOne.text
                        : UiText.retiredMany.fill([gone]),
                  ),
                  ActionButton(
                    UiText.gotIt.text,
                    onTap: () => model.send(const DismissRetiredNotice()),
                  ),
                ],
              ),
            ],
          ),
        if (model.edition.weeklyDrop.isNotEmpty) _WeeklyDrop(model),
        Section(
          title: UiText.fieldGuide.text,
          children: [
            ChoiceBar<LifelineCategory?>(
              name: UiText.category.text,
              choices: [null, ...AppView.categories(state)],
              selection: state.category,
              title: (c) => c?.label ?? UiText.allCategories.text,
              onSelect: (c) => model.send(SelectCategory(c)),
            ),
            CheckBox(
              label: AppCopy.kidsToggleLabel,
              isOn: state.personal.includeKids,
              onChange: () => model.send(
                SetIncludeKids(include: !state.personal.includeKids),
              ),
            ),
            ActionButton(
              UiText.openSaved.fill([state.personal.savedLifelines.length]),
              onTap: () => model.show(TwinSheet.saved),
            ),
            for (final program in AppView.lifelines(model.edition, state))
              ProgramCard(
                key: ValueKey('program.${program.id}'),
                model: model,
                program: program,
              ),
          ],
        ),
      ],
    );
  }
}

/// One program: what it is, who it turns away, and the catch.
final class ProgramCard extends StatelessWidget {
  /// Creates a card.
  const ProgramCard({required this.model, required this.program, super.key});

  /// State of the app.
  final TwinModel model;

  /// The program.
  final Lifeline program;

  @override
  Widget build(BuildContext context) {
    final colors = Look.of(context).colors;
    final isSaved = model.state.personal.savedLifelines.contains(program.id);
    final save = (isSaved ? UiText.saved : UiText.save).text;
    return PadCard(
      children: [
        TitleBlock(
          leading: StatusLabel(program.liveStatus),
          trailing: Words(
            UiText.minutesToApply.fill([program.applyMinutes]),
            kind: TextKind.status,
            color: colors.textSecondary,
          ),
        ),
        CardBody(
          children: [
            Words(program.name, kind: TextKind.cardTitle, isHeading: true),
            Words(program.tagline),
            MarginNote(
              label: UiText.theCatch.text,
              text: program.theCatch,
              color: colors.accent,
            ),
            Fold(
              title: UiText.programDetails.text,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 16,
                children: [
                  LabeledText(
                    label: UiText.whatItIs.text,
                    text: program.whatItActuallyIs,
                  ),
                  LabeledText(
                    label: UiText.whoQualifies.text,
                    text: program.whoReallyQualifies,
                  ),
                  Words(
                    '${program.statusNote}\n'
                    '${UiText.lastChecked.fill([longDay(program.lastCheckedAt)])}',
                    kind: TextKind.note,
                    color: colors.textSecondary,
                  ),
                ],
              ),
            ),
            ActionRow(
              main: ActionButton.main(
                UiText.openSite.text,
                label: '${UiText.openSite.text}, ${program.name}',
                isLink: true,
                onTap: () => model.opened.add(program.url),
              ),
              other: ActionButton(
                save,
                label: '$save, ${program.name}',
                glyph: isSaved ? Glyph.bookmarkFilled : Glyph.bookmark,
                isSelected: isSaved,
                onTap: () => model.send(ToggleSavedLifeline(program.id)),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// At most four cards a week, and then an end.
final class _WeeklyDrop extends StatefulWidget {
  const _WeeklyDrop(this.model);

  final TwinModel model;

  @override
  State<_WeeklyDrop> createState() => _WeeklyDropState();
}

final class _WeeklyDropState extends State<_WeeklyDrop> {
  var _showsRead = false;

  @override
  Widget build(BuildContext context) {
    final model = widget.model;
    final read = model.state.personal.readDrops;
    return Section(
      title: UiText.weeklyDrop.text,
      children: [
        for (final item in model.edition.weeklyDrop)
          if (_showsRead || !read.contains(item.id))
            _DropCard(model: model, item: item),
        if (model.isCaughtUp) ...[
          const Words(AppCopy.weeklyDropEnd, kind: TextKind.lead),
          if (!_showsRead)
            ActionButton(
              UiText.showDropAgain.text,
              onTap: () => setState(() => _showsRead = true),
            ),
        ],
        Words(
          AppCopy.verificationFooter,
          kind: TextKind.note,
          color: Look.of(context).colors.textSecondary,
        ),
      ],
    );
  }
}

final class _DropCard extends StatelessWidget {
  const _DropCard({required this.model, required this.item});

  final TwinModel model;
  final WeeklyDropItem item;

  @override
  Widget build(BuildContext context) {
    final colors = Look.of(context).colors;
    final source = item.primarySource;
    Words cell(String text) =>
        Words(text, kind: TextKind.status, color: colors.textSecondary);
    return PadCard(
      children: [
        TitleBlock(leading: cell(item.badge), trailing: cell(item.kind.label)),
        CardBody(
          children: [
            Words(item.headline, kind: TextKind.cardTitle, isHeading: true),
            Words(item.whyThisHelpsAt40),
            for (final takeaway in item.keyTakeaways)
              LabeledText(label: takeaway.label, text: takeaway.text),
            MarginNote(
              label: UiText.skepticNote.text,
              text: item.skepticNote,
              color: colors.accentSecondary,
            ),
            Words(
              '${source.publisher}, '
              '${longDay(DateTime.parse(source.publishedOn))}',
              kind: TextKind.note,
              color: colors.textSecondary,
            ),
            ActionRow(
              main: model.state.personal.readDrops.contains(item.id)
                  ? null
                  : ActionButton.main(
                      UiText.markRead.text,
                      onTap: () => model.send(ToggleDropRead(item.id)),
                    ),
              other: ActionButton(
                UiText.readSource.text,
                label: '${UiText.readSource.text}, ${item.headline}',
                isLink: true,
                onTap: () => model.opened.add(source.url),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
