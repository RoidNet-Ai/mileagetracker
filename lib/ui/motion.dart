import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/theme/app_theme.dart';

/// Motion in this app has three jobs and no others: show that a number changed,
/// show where a trip has got to, and show that something was completed. Every
/// animation here is short, ends at rest, and stops entirely for anyone who has
/// asked their phone to reduce motion.
class Motion {
  Motion._();

  static const Duration quick = Duration(milliseconds: 160);
  static const Duration count = Duration(milliseconds: 620);
  static const Duration travel = Duration(milliseconds: 900);
  static const Duration breath = Duration(milliseconds: 2400);

  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  static Duration of(BuildContext context, Duration duration) =>
      reduced(context) ? Duration.zero : duration;
}

/// A number that counts to its new value instead of jumping, so the eye can
/// follow what changed. It starts from the value it was showing, not from zero,
/// so a small change is a small movement.
class AnimatedNumber extends StatefulWidget {
  const AnimatedNumber({
    super.key,
    required this.value,
    required this.format,
    this.style,
    this.duration,
  });

  final double value;
  final String Function(double) format;
  final TextStyle? style;
  final Duration? duration;

  @override
  State<AnimatedNumber> createState() => _AnimatedNumberState();
}

class _AnimatedNumberState extends State<AnimatedNumber> {
  late double _from = widget.value;

  @override
  void didUpdateWidget(AnimatedNumber old) {
    super.didUpdateWidget(old);
    _from = old.value;
  }

  @override
  Widget build(BuildContext context) {
    final duration = widget.duration ?? Motion.count;
    if (Motion.reduced(context) || _from == widget.value) {
      return Text(widget.format(widget.value), style: widget.style);
    }
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: _from, end: widget.value),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, value, _) => Text(widget.format(value), style: widget.style),
    );
  }
}

/// A marker that breathes while a trip is running: a slow expansion and
/// contraction of the ring around it, so a glance tells you the log is live
/// without any text. It stops when the trip stops, and never starts at all
/// under reduce-motion.
class BreathingDot extends StatefulWidget {
  const BreathingDot({super.key, required this.color, this.size = 16, this.active = true});
  final Color color;
  final double size;
  final bool active;

  @override
  State<BreathingDot> createState() => _BreathingDotState();
}

class _BreathingDotState extends State<BreathingDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: Motion.breath,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(BreathingDot old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    // One swell, then rest. It used to repeat for as long as the dot was on
    // screen, which made a live trip pulse forever; a loop is not information,
    // it is noise, and it never lets the frame settle.
    final shouldRun = widget.active && !Motion.reduced(context);
    if (shouldRun && !_controller.isAnimating && _controller.value == 0) {
      _controller.forward();
    } else if (!shouldRun) {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        // Up and back down in one pass: the swell is a bell, not a breath.
        final t = math.sin(_controller.value * math.pi).clamp(0.0, 1.0);
        return Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: widget.color,
            boxShadow: [
              BoxShadow(
                color: widget.color.withValues(alpha: 0.18 + 0.16 * t),
                blurRadius: 4 + 10 * t,
                spreadRadius: 1 + 5 * t,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// The reward when a day's logging is finished: the week's bar for today rises
/// into place and settles once. No confetti, no sound, nothing that repeats.
class EarnedSettle extends StatefulWidget {
  const EarnedSettle({super.key, required this.child, required this.trigger});
  final Widget child;
  final Object trigger;

  @override
  State<EarnedSettle> createState() => _EarnedSettleState();
}

class _EarnedSettleState extends State<EarnedSettle>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );

  @override
  void didUpdateWidget(EarnedSettle old) {
    super.didUpdateWidget(old);
    if (old.trigger != widget.trigger && !Motion.reduced(context)) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (Motion.reduced(context)) return widget.child;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = Curves.easeOutBack.transform(_controller.value.clamp(0.0, 1.0));
        return Transform.scale(scale: 0.97 + 0.03 * t, child: child);
      },
      child: widget.child,
    );
  }
}

/// A fade with a short upward drift, used for every route change so a screen
/// never cuts in.
class FadeThroughTransition extends PageTransitionsBuilder {
  const FadeThroughTransition();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (Motion.reduced(context)) return child;
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    // A slide alone reads as a panel being pushed in. This arrives: the page
    // starts a little smaller and a little lower and settles into place, and
    // the page underneath recedes instead of sitting still.
    final scale = Tween<double>(begin: 0.97, end: 1).animate(curved);
    final lift = Tween<Offset>(
      begin: const Offset(0, 0.035),
      end: Offset.zero,
    ).animate(curved);
    // secondaryAnimation belongs to the page that is being covered, so this
    // is what makes it recede while the new one arrives.
    final recede = Tween<double>(begin: 1, end: 0.985).animate(
      CurvedAnimation(parent: secondaryAnimation, curve: Curves.easeOutCubic),
    );
    return FadeTransition(
      opacity: curved,
      child: ScaleTransition(
        scale: recede,
        child: ScaleTransition(
          scale: scale,
          child: SlideTransition(position: lift, child: child),
        ),
      ),
    );
  }
}


/// A figure that counts to its new value, with its label underneath. The
/// distance and the money on the home screen are the two numbers a driver
/// checks, so both move to their new value instead of jumping to it.
class AnimatedFigure extends StatelessWidget {
  const AnimatedFigure({
    super.key,
    required this.value,
    required this.format,
    required this.label,
    this.color,
    this.size = 26,
    this.unit,
  });

  final double value;
  final String Function(double) format;
  final String label;
  final Color? color;
  final double size;

  /// A unit word set beside the figure, smaller, so the number stays the
  /// figure and the caption stays a caption.
  final String? unit;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Flexible(
              child: AnimatedNumber(
                value: value,
                format: format,
                style: figureStyle(context, size: size, color: color ?? p.ink),
              ),
            ),
            if (unit != null)
              Flexible(
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(start: 5),
                  child: Text(
                    unit!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: figureStyle(
                      context,
                      size: size * 0.52,
                      color: p.inkSoft,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

/// The clock on a running trip, counting in seconds. This is information, not
/// decoration: it keeps counting for anyone who has asked their phone to
/// reduce motion, and it stops the moment the app is backgrounded.
/// The clock [RunningClock] reads, in one place so a capture can hold it still.
///
/// The app reads the wall clock, which is right on a phone: a trip in progress
/// is measured from now. A store frame that carries that stopwatch is a picture
/// of the second the capture ran, so every render is a different file and the
/// manifest gate fails for a reason nobody can name. The capture sets this to
/// one instant; the app leaves it alone.
DateTime Function() runningClockNow = DateTime.now;

class RunningClock extends StatefulWidget {
  const RunningClock({
    super.key,
    required this.start,
    required this.format,
    this.style,
  });

  final DateTime start;
  final String Function(Duration) format;
  final TextStyle? style;

  @override
  State<RunningClock> createState() => _RunningClockState();
}

class _RunningClockState extends State<RunningClock> {
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(RunningClock old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final live = TickerMode.valuesOf(context).enabled;
    if (live && _timer == null) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!live && _timer != null) {
      _timer!.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final elapsed = runningClockNow().difference(widget.start);
    return Text(widget.format(elapsed), style: widget.style);
  }
}

/// The control answers the finger: it dips a little while it is held and comes
/// straight back. Nothing moves on its own.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.depth = 0.97});

  final Widget child;
  final double depth;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    if (Motion.reduced(context)) return widget.child;
    return Listener(
      onPointerDown: (_) => setState(() => _down = true),
      onPointerUp: (_) => setState(() => _down = false),
      onPointerCancel: (_) => setState(() => _down = false),
      child: AnimatedScale(
        scale: _down ? widget.depth : 1,
        duration: Motion.quick,
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

/// A row or a card arriving: it fades in and rises a few pixels, once, when it
/// first appears. The delay is the stagger, so a list assembles rather than
/// appearing whole.
class EnterOnce extends StatefulWidget {
  const EnterOnce({
    super.key,
    required this.child,
    this.delay = Duration.zero,
  });

  final Widget child;
  final Duration delay;

  @override
  State<EnterOnce> createState() => _EnterOnceState();
}

class _EnterOnceState extends State<EnterOnce> {
  bool _shown = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.delay, () {
      if (mounted) setState(() => _shown = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (Motion.reduced(context)) return widget.child;
    return AnimatedSlide(
      offset: _shown ? Offset.zero : const Offset(0, 0.05),
      duration: Motion.quick,
      curve: Curves.easeOutCubic,
      child: AnimatedOpacity(
        opacity: _shown ? 1 : 0,
        duration: Motion.quick,
        child: widget.child,
      ),
    );
  }
}

/// The display weight and family a big figure is set in, so a figure that
/// animates and a figure that does not still look identical.
TextStyle figureStyle(BuildContext context, {double size = 26, Color? color}) {
  final arabic = Localizations.localeOf(context).languageCode == 'ar';
  final p = AppPalette.of(context);
  return TextStyle(
    fontFamily: AppType.displayFamily(arabic),
    fontSize: size,
    fontWeight: AppType.displayWeight(arabic),
    height: 1.1,
    color: color ?? p.ink,
  );
}
