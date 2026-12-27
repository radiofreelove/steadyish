import 'package:flutter/foundation.dart';
import 'package:steadyish_core/steadyish_core.dart';

/// Pages that open on top.
enum TwinSheet {
  /// Light, text size, thumb side and haptics.
  comfort,

  /// What this is and who made it.
  about,

  /// Two phone numbers and 911.
  crisis,

  /// Saved programs.
  saved,

  /// The ideas behind the resets.
  glossary,
}

/// What the spoken version of a reset is doing.
enum SpokenStage {
  /// There is no recording.
  missing,

  /// There is one to download.
  idle,

  /// It is on the device.
  downloaded,

  /// It is on its way.
  fetching,

  /// It is playing.
  playing,

  /// It is paused.
  paused,

  /// The download failed.
  offline,

  /// The recording did not match the edition.
  refused,
}

/// What the breathing pacer is doing.
enum PacerStage {
  /// Not started.
  ready,

  /// Running.
  running,

  /// Waiting at the start of a breath.
  paused,

  /// Through every breath.
  finished,
}

/// Discrete milestone of a breathing pacer: what it is doing, which part of a
/// breath is active, and which breath it is on.
typedef PacerStep = ({PacerStage stage, HapticPhase phase, int breath});

/// The clock behind the Pocket Stone.
final class TwinPacer extends ChangeNotifier {
  /// Creates a pacer for [pattern].
  TwinPacer(this.pattern)
    : _held = ValueNotifier<bool>(false),
      _step = ValueNotifier<PacerStep>(
        _stepFor(PacerStage.ready, PacerFrame.at(pattern, 0)),
      );

  /// Lengths of the four parts.
  final HapticPattern pattern;

  final ValueNotifier<bool> _held;
  final ValueNotifier<PacerStep> _step;

  PacerStage _stage = PacerStage.ready;
  var _elapsedMs = 0;
  var _isHeld = false;

  /// What it is doing.
  PacerStage get stage => _stage;

  /// Whether lifting the thumb would pause it.
  bool get isHeld => _isHeld && _stage == PacerStage.running;

  /// Notifies only when [isHeld] changes.
  ValueListenable<bool> get held => _held;

  /// Notifies only when [stage], the active phase, or the breath count changes.
  ValueListenable<PacerStep> get step => _step;

  /// Where it is.
  PacerFrame get frame => PacerFrame.at(pattern, _elapsedMs);

  static PacerStep _stepFor(PacerStage stage, PacerFrame current) =>
      (stage: stage, phase: current.phase, breath: current.breath);

  void _sync(PacerFrame current) {
    _held.value = isHeld;
    _step.value = _stepFor(_stage, current);
  }

  /// A thumb rests on the stone.
  void press() => _run(isHeld: true);

  /// The thumb lifts.
  void lift() {
    if (isHeld) pause();
  }

  /// Runs without a thumb.
  void startWithoutHolding() => _run(isHeld: false);

  void _run({required bool isHeld}) {
    if (_stage == PacerStage.finished) return;
    _stage = PacerStage.running;
    _isHeld = isHeld;
    _sync(frame);
    notifyListeners();
  }

  /// Stops and goes back to the start of this breath.
  void pause() {
    if (_stage != PacerStage.running) return;
    _stage = PacerStage.paused;
    _elapsedMs -= _elapsedMs % pattern.cycleMs;
    _sync(frame);
    notifyListeners();
  }

  /// Starts again with the first breath, without a thumb.
  void startOver() {
    _elapsedMs = 0;
    _stage = PacerStage.ready;
    _run(isHeld: false);
  }

  /// Moves on by [ms].
  void tick(int ms) {
    if (_stage != PacerStage.running) return;
    _elapsedMs += ms;
    final current = frame;
    if (current.finished) _stage = PacerStage.finished;
    _sync(current);
    notifyListeners();
  }

  @override
  void dispose() {
    _held.dispose();
    _step.dispose();
    super.dispose();
  }
}

/// The state of the twin, with the same reducer as the shipped app.
final class TwinModel extends ChangeNotifier {
  /// Creates a model that shows [edition].
  TwinModel({
    required this.edition,
    AppState state = const AppState(),
    this.isBundled = true,
    DateTime? today,
  }) : state = state.openOnly && AppView.openLifelineCount(edition, state) == 0
           ? SteadyishStateMachine.reduce(
               state,
               const SetOpenOnly(openOnly: false),
             )
           : state,
       today = today ?? DateTime.timestamp();

  /// The field guide.
  final Edition edition;

  /// Whether the guide came with the app.
  final bool isBundled;

  /// Picks the question of the day.
  final DateTime today;

  /// Shared state.
  AppState state;

  /// Page on top, if any.
  TwinSheet? sheet;

  /// The open reset, if any.
  ResetItem? openReset;

  /// Pacer of the open reset.
  TwinPacer? pacer;

  /// The spoken version.
  SpokenStage spoken = SpokenStage.missing;

  /// Addresses the reader opened, newest last.
  final List<String> opened = [];

  /// Texts the reader copied, newest last.
  final List<String> copied = [];

  /// Texts the reader shared, newest last.
  final List<String> shared = [];

  /// Applies [event].
  void send(AppEvent event) {
    state = SteadyishStateMachine.reduce(state, event);
    if (state.openOnly && AppView.openLifelineCount(edition, state) == 0) {
      state = SteadyishStateMachine.reduce(
        state,
        const SetOpenOnly(openOnly: false),
      );
    }
    notifyListeners();
  }

  /// Switches tabs. A second tap on Resets goes back to its list.
  void select(AppTab tab) {
    if (tab == AppTab.resets && state.tab == AppTab.resets) closeReset();
    if (state.tab == AppTab.lifelines && tab != AppTab.lifelines) {
      send(const DismissRemovedLifeline());
    }
    send(SelectTab(tab));
  }

  /// Opens or closes a sheet.
  void show(TwinSheet? next) {
    final closingSaved = sheet == TwinSheet.saved && next != TwinSheet.saved;
    sheet = next;
    if (closingSaved) {
      state = SteadyishStateMachine.reduce(
        state,
        const DismissRemovedLifeline(),
      );
    }
    notifyListeners();
  }

  /// The live program waiting for Undo after an unsave, if any.
  Lifeline? get removedProgram {
    final removed = state.removedLifeline;
    if (removed == null) return null;
    for (final lifeline in edition.lifelines) {
      if (lifeline.id == removed.id) return lifeline;
    }
    return null;
  }

  /// Opens [reset].
  void open(ResetItem reset) {
    openReset = reset;
    pacer = TwinPacer(reset.hapticPattern);
    spoken = reset.audio == null ? SpokenStage.missing : SpokenStage.idle;
    notifyListeners();
  }

  /// Goes back to the list.
  void closeReset() {
    openReset = null;
    pacer = null;
    notifyListeners();
  }

  /// Moves the spoken version to [stage].
  void say(SpokenStage stage) {
    spoken = stage;
    notifyListeners();
  }

  /// The small print of the open tab: where its content comes from, or where
  /// it stays.
  String get stamp => switch (state.tab) {
    AppTab.lifelines =>
      isBundled
          ? UiText.bundledGuide.text
          : UiText.editionOf.fill([formatUtcLongDate(edition.publishedAt)]),
    AppTab.resets => UiText.noScore.text,
    AppTab.shield => UiText.staysHere.text,
  };

  /// The open reset, unless another tab hides it.
  ResetItem? get stageReset => state.tab == AppTab.resets ? openReset : null;

  /// Whether every card of the week is read.
  bool get isCaughtUp => edition.weeklyDrop.every(
    (card) => state.personal.readDrops.contains(card.id),
  );
}
