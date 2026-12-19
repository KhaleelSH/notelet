import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

import 'types.dart';
import 'vendor/scroll_drag_detector.dart';

/// The centered card's geometry; the compact width breakpoint derives from
/// what it needs to fit.
const _kCardWidth = 580.0;
const _kCardHeight = 650.0;
const _kCardHorizontalMargin = 40.0;
const _kCardVerticalMargin = 64.0;

/// The gap a full-height bottom sheet leaves below the status bar.
const _kSheetTopGap = 8.0;

/// Windows shorter than this, such as phones in landscape, get a full-height
/// bottom sheet, as a card or a partial-height sheet would leave little room
/// for the notes. iOS sheets fill compact-height screens too, and Material's
/// compact window height class ends here.
const _kCompactHeight = 480.0;

bool _isCompactHeight(Size size) => size.height < _kCompactHeight;

/// The space around the centered card: at least its margins, and at least
/// the system UI on either side, so the card stays centered and clear of it,
/// such as iPhone Duo's status bar and camera along one side.
EdgeInsets _cardMargins(EdgeInsets padding) {
  final horizontal = math.max(
    _kCardHorizontalMargin,
    math.max(padding.left, padding.right),
  );
  final vertical = math.max(
    _kCardVerticalMargin,
    math.max(padding.top, padding.bottom),
  );
  return EdgeInsets.symmetric(horizontal: horizontal, vertical: vertical);
}

/// Whether the sheet is a bottom sheet rather than a centered card.
bool _isCompact(Size size, EdgeInsets padding) =>
    size.width < _kCardWidth + _cardMargins(padding).horizontal ||
    _isCompactHeight(size);

/// Where the sheet rests, in the units of the route's animation: 0 is
/// dismissed, 1 is open at the smallest detent, and every screen height the
/// sheet's top edge travels adds 1. Above 1 the sheet grows toward its largest
/// detent instead of moving, and past that it stretches.
@immutable
class _SheetGeometry {
  const _SheetGeometry({
    required this.screenHeight,
    required this.fullHeight,
    required this.fractions,
  });

  /// Stands in until the first build.
  static const placeholder = _SheetGeometry(
    screenHeight: 1,
    fullHeight: 1,
    fractions: [1],
  );

  final double screenHeight;

  /// The sheet's height at a fraction of 1.
  final double fullHeight;

  /// The fractions of [fullHeight] the sheet rests at, smallest first.
  final List<double> fractions;

  int get lastRest => fractions.length - 1;

  double get smallestHeight => fractions.first * fullHeight;

  /// The animation value at which the sheet rests at `fractions[index]`.
  double restValue(int index) =>
      1 + (fractions[index] - fractions.first) * fullHeight / screenHeight;

  double get maxValue => restValue(lastRest);

  Iterable<double> get restValues sync* {
    for (var index = 0; index < fractions.length; index++) {
      yield restValue(index);
    }
  }

  /// The index of the detent closest to [value].
  int nearestRest(double value) {
    var nearest = 0;
    for (var index = 1; index < fractions.length; index++) {
      if ((restValue(index) - value).abs() <
          (restValue(nearest) - value).abs()) {
        nearest = index;
      }
    }
    return nearest;
  }

  /// The sheet's height at [value], as a fraction of [fullHeight].
  double heightFactor(double value) => math.min(
    fractions.first +
        clampDouble(value - 1, 0, maxValue - 1) * screenHeight / fullHeight,
    fractions.last,
  );

  /// How far the sheet is shifted down at [value]: on its way to dismissed
  /// below 1, and negative while stretched past its largest detent.
  double offset(double value) {
    if (value < 1) return (1 - value) * screenHeight;
    final max = maxValue;
    return value > max ? (max - value) * screenHeight : 0;
  }
}

/// Presents release notes as a draggable bottom sheet below the status bar in
/// compact windows, and as a centered card in large ones such as iPad. The
/// route re-reads the size, so resizing the window morphs the presentation in
/// place.
class NoteletSheetRoute extends PopupRoute<void> {
  NoteletSheetRoute({
    required this.builder,
    required List<NoteletSheetDetent> detents,
    required this.capturedThemes,
    required this._barrierLabel,
  }) : _fractions = _restFractions(detents);

  final WidgetBuilder builder;
  final CapturedThemes capturedThemes;

  /// The fractions of the height below the status bar that a bottom sheet in
  /// portrait rests at, smallest first.
  final List<double> _fractions;

  static List<double> _restFractions(List<NoteletSheetDetent> detents) {
    if (detents.isEmpty) {
      detents = const NoteletConfiguration().detents;
    }
    return {for (final detent in detents) detent.fraction}.toList()..sort();
  }

  /// A smooth (bounce-free) iOS-feel spring. The drag writes straight into the
  /// route's controller, so drag and transition are one continuous motion: a
  /// release hands the finger's velocity to this spring.
  static final SpringDescription _spring =
      SpringDescription.withDurationAndBounce(
        duration: const Duration(milliseconds: 350),
      );

  /// How hard the sheet resists being dragged past fully open.
  static const _overshootResistance = 5000.0;

  /// Release velocity that counts as a fling, which moves the sheet on in its
  /// direction regardless of position, matching Material's bottom sheet.
  static const _flingVelocity = 700.0;

  /// How many seconds of its release velocity a fling carries the sheet on
  /// for, when choosing where it lands.
  static const _flingProjection = 0.2;

  final String _barrierLabel;

  /// Lets touches through to the page behind while the sheet animates out.
  final ValueNotifier<bool> _popped = ValueNotifier(false);

  /// Whether an upward drag may still pull the sheet toward its largest
  /// detent — judged by where the running animation is heading, so settling
  /// does not flap it. A notifier, so only its flips rebuild the drag
  /// detector.
  final ValueNotifier<bool> _scrollableCanMoveBack = ValueNotifier(false);

  /// Updated on every build, so the drag handlers can use it.
  _SheetGeometry _geometry = _SheetGeometry.placeholder;

  /// Whether the sheet is at rest at a detent, namely [_restIndex]. Its place
  /// then follows from the geometry rather than the controller, whose value
  /// goes stale when a resize or rotation moves the detents.
  bool _settled = false;
  int _restIndex = 0;

  /// The detent the sheet rests at, which a rotation may leave with fewer.
  int get _currentRest => math.min(_restIndex, _geometry.lastRest);

  /// Notifies whenever the sheet moves.
  Listenable get _motion => controller!;

  /// Where the sheet is, in the units of [_SheetGeometry].
  double get _value =>
      _settled ? _geometry.restValue(_currentRest) : controller!.value;

  /// Finger velocity at release in screen-heights per second, positive
  /// downward, for [createSimulation] to carry into the dismissal spring.
  double? _dragEndVelocity;

  /// Created once, as widgets given an animation resubscribe whenever it's a
  /// different object.
  _ClampedAnimation? _clampedAnimation;

  /// Dims the screen as much as a native iOS sheet, like Cupertino's
  /// kCupertinoModalBarrierColor. The navigator rebuilds the barrier when its
  /// theme changes.
  @override
  Color? get barrierColor => switch (Theme.of(navigator!.context).brightness) {
    Brightness.light => const Color(0x33000000),
    Brightness.dark => const Color(0x7A000000),
  };

  @override
  bool get barrierDismissible => true;

  @override
  String get barrierLabel => _barrierLabel;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 350);

  /// Unbounded, so a drag can grow the sheet to its larger detents and
  /// rubber-band past the largest, and springs may overshoot; everything
  /// reading route progress gets the clamped [animation].
  @override
  AnimationController createAnimationController() =>
      AnimationController.unbounded(debugLabel: debugLabel, vsync: navigator!)
        ..addStatusListener(_handleStatusChanged);

  /// Every spring toward a detent runs forward, so completing one means the
  /// sheet came to rest there.
  void _handleStatusChanged(AnimationStatus status) {
    _settled = status.isCompleted;
    if (_settled) {
      // While a rotation leaves the one detent, the sheet keeps the one it
      // had, for when the others return.
      if (_geometry.lastRest > 0) {
        _restIndex = _geometry.nearestRest(controller!.value);
      }
      _scrollableCanMoveBack.value = _currentRest < _geometry.lastRest;
    }
  }

  @override
  Animation<double>? get animation => switch (super.animation) {
    null => null,
    final parent => _clampedAnimation ??= _ClampedAnimation(parent),
  };

  @override
  Simulation createSimulation({required bool forward}) {
    final releaseVelocity = _dragEndVelocity ?? 0;
    _dragEndVelocity = null;
    final end = forward ? 1.0 : 0.0;
    _scrollableCanMoveBack.value = end < _geometry.maxValue;
    return SpringSimulation(
      _spring,
      controller == null ? 1 - end : _value,
      end,
      -releaseVelocity,
      snapToEnd: true,
    );
  }

  @override
  bool didPop(void result) {
    _popped.value = true;
    return super.didPop(result);
  }

  @override
  void dispose() {
    _popped.dispose();
    _scrollableCanMoveBack.dispose();
    super.dispose();
  }

  @override
  Widget buildModalBarrier() {
    final color = animation!.drive(
      ColorTween(
        begin: barrierColor!.withValues(alpha: 0),
        end: barrierColor,
      ).chain(CurveTween(curve: barrierCurve)),
    );
    return ValueListenableBuilder<bool>(
      valueListenable: _popped,
      builder: (context, popped, child) =>
          IgnorePointer(ignoring: popped, child: child),
      child: AnimatedModalBarrier(
        color: color,
        semanticsLabel: barrierLabel,
        barrierSemanticsDismissible: semanticsDismissible,
      ),
    );
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final geometry = _updateGeometry(context);
    final screenHeight = geometry.screenHeight;
    return capturedThemes.wrap(
      ValueListenableBuilder<bool>(
        valueListenable: _scrollableCanMoveBack,
        builder: (context, canMoveBack, child) => ScrollDragDetector(
          // At rest, a resize or rotation may have added or removed detents
          // above the sheet.
          scrollableCanMoveBack: _settled
              ? _currentRest < geometry.lastRest
              : canMoveBack,
          onVerticalDragUpdate: (details, wouldScroll) =>
              _handleDragUpdate(details.delta.dy / screenHeight, wouldScroll),
          onVerticalDragEnd: (details, willScroll) => _handleDragEnd(
            details.velocity.pixelsPerSecond.dy / screenHeight,
            willScroll,
          ),
          onVerticalDragCancel: _handleDragCancel,
          child: child!,
        ),
        child: _NoteletSheetLayout(route: this),
      ),
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    _updateGeometry(context);
    // The raw controller, not the clamped animation: overshoot must render.
    return AnimatedBuilder(
      animation: controller!,
      builder: (context, child) => Transform.translate(
        offset: Offset(0, _geometry.offset(_value)),
        child: child,
      ),
      child: child,
    );
  }

  /// A bottom sheet in portrait rests at its detents. Phones in landscape
  /// have no room for anything but the full height, and the card has one
  /// size.
  _SheetGeometry _updateGeometry(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);
    final isCompact = _isCompact(size, padding);
    final fullHeight = isCompact
        ? size.height - padding.top - _kSheetTopGap
        : math.min(_kCardHeight, size.height - _cardMargins(padding).vertical);
    return _geometry = _SheetGeometry(
      screenHeight: math.max(size.height, 1),
      fullHeight: math.max(fullHeight, 1),
      fractions: isCompact && !_isCompactHeight(size) ? _fractions : const [1],
    );
  }

  void _handleDragUpdate(double delta, bool wouldScroll) {
    if (_popped.value) return;
    final max = _geometry.maxValue;
    // Resistance applies to the whole drag past the largest detent, not per
    // event, so a single large event (a fast drag) can't skip it.
    final target = _undoOvershootResistance(_value, max) - delta;
    final double value;
    if (target <= max) {
      value = target;
    } else if (wouldScroll) {
      // A hand-off frame must not push the sheet past its largest detent.
      value = max;
    } else {
      value = max + _applyOvershootResistance(target - max);
    }
    controller!.value = value;
    _scrollableCanMoveBack.value = value < max;
  }

  /// How far past its largest detent the sheet moves for a [drag] past it,
  /// both in screen heights: the resistance grows with the distance already
  /// stretched.
  double _applyOvershootResistance(double drag) =>
      (math.sqrt(1 + 2 * _overshootResistance * drag) - 1) /
      _overshootResistance;

  /// Where the finger would have taken the sheet without resistance.
  double _undoOvershootResistance(double value, double max) {
    final overshoot = value - max;
    if (overshoot <= 0) return value;
    return max + overshoot + _overshootResistance * overshoot * overshoot / 2;
  }

  void _handleDragEnd(double relativeVelocity, bool willScroll) {
    if (_popped.value) return;
    final geometry = _geometry;
    final current = _value;
    if (willScroll || current > geometry.maxValue) {
      // The gesture carries on as a scroll inside the sheet, or the sheet is
      // stretched past its largest detent: spring home.
      _springToNearestRest();
      return;
    }
    final target = _releaseTarget(geometry, current, relativeVelocity);
    if (target == null) {
      _dragEndVelocity = relativeVelocity;
      navigator?.pop();
    } else {
      _springTo(target, velocity: -relativeVelocity);
    }
  }

  /// Where a sheet released at [current] comes to rest, or null to dismiss
  /// it.
  double? _releaseTarget(
    _SheetGeometry geometry,
    double current,
    double relativeVelocity,
  ) {
    // Below this, more than half of the sheet at its smallest detent is off
    // the screen.
    final dismissLine = 1 - geometry.smallestHeight / 2 / geometry.screenHeight;
    final absoluteVelocity = relativeVelocity * geometry.screenHeight;
    if (absoluteVelocity.abs() < _flingVelocity) {
      if (current < dismissLine) return null;
      return geometry.restValue(geometry.nearestRest(current));
    }

    // Any deliberate motion at release continues in its direction: at least
    // to the next detent, and further the faster it is.
    final projected = current - relativeVelocity * _flingProjection;
    final isDownward = absoluteVelocity > 0;
    double? target;
    for (final rest in geometry.restValues) {
      final isAhead = isDownward
          ? rest < current - precisionErrorTolerance
          : rest > current + precisionErrorTolerance;
      if (isAhead &&
          (target == null ||
              (rest - projected).abs() < (target - projected).abs())) {
        target = rest;
      }
    }
    if (isDownward) {
      return target == null || projected < dismissLine ? null : target;
    }
    return target ?? geometry.maxValue;
  }

  void _handleDragCancel() {
    if (_popped.value) return;
    _springToNearestRest();
  }

  void _springToNearestRest() {
    final geometry = _geometry;
    _springTo(geometry.restValue(geometry.nearestRest(_value)), velocity: 0);
  }

  void _springTo(double target, {required double velocity}) {
    _scrollableCanMoveBack.value = target < _geometry.maxValue;
    controller!.animateWith(
      SpringSimulation(_spring, _value, target, velocity, snapToEnd: true),
    );
  }
}

class _NoteletSheetLayout extends StatelessWidget {
  const _NoteletSheetLayout({required this.route});

  final NoteletSheetRoute route;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);
    final isCompact = _isCompact(size, padding);
    // The bottom sheet's background continues below the screen, so a stretch
    // or spring past its largest detent never lifts it off the bottom edge.
    final skirt = isCompact ? size.height / 4 : 0.0;

    // Built here rather than in the builders below, so that moving between
    // detents lays the content out again without rebuilding it.
    //
    // The bottom sheet reaches the bottom and side edges but never the top
    // one, and the card is clear of every edge's system UI; the content must
    // not inset for system UI that is not there. The content keeps the side
    // insets rather than being padded by them, so it can center the drag
    // indicator and page indicator across the sheet while the pages and the
    // button clear a notch in landscape, or iPhone Duo's status bar along one
    // side.
    final content = MediaQuery.removePadding(
      context: context,
      removeTop: true,
      removeBottom: !isCompact,
      removeLeft: !isCompact,
      removeRight: !isCompact,
      child: Builder(builder: route.builder),
    );

    // Both modes build the same tree shape so a resize only changes
    // configuration and the sheet's content keeps its state.
    return Align(
      alignment: isCompact ? Alignment.bottomCenter : Alignment.center,
      child: Padding(
        padding: isCompact
            ? EdgeInsets.only(top: padding.top + _kSheetTopGap)
            : _cardMargins(padding),
        child: ConstrainedBox(
          constraints: isCompact
              ? const BoxConstraints.expand()
              : const BoxConstraints(
                  maxWidth: _kCardWidth,
                  maxHeight: _kCardHeight,
                ),
          // The sheet grows from its smallest detent, which leaves part of
          // the presenting screen visible, to its largest as it's dragged up.
          child: AnimatedBuilder(
            animation: route._motion,
            builder: (context, child) => FractionallySizedBox(
              alignment: Alignment.bottomCenter,
              heightFactor: route._geometry.heightFactor(route._value),
              child: child,
            ),
            child: LayoutBuilder(
              builder: (context, constraints) => OverflowBox(
                alignment: Alignment.topCenter,
                minHeight: constraints.maxHeight + skirt,
                maxHeight: constraints.maxHeight + skirt,
                child: Material(
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedSuperellipseBorder(
                    borderRadius: isCompact
                        ? const BorderRadius.vertical(top: Radius.circular(32))
                        : BorderRadius.circular(32),
                  ),
                  child: Padding(
                    padding: EdgeInsets.only(bottom: skirt),
                    child: content,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ClampedAnimation extends Animation<double>
    with AnimationWithParentMixin<double> {
  /// [NoteletSheetRoute]'s controller is unbounded; everything expecting 0..1
  /// route progress (the barrier fade) reads this instead.
  _ClampedAnimation(this.parent);

  @override
  final Animation<double> parent;

  @override
  double get value => parent.value.clamp(0.0, 1.0);
}
