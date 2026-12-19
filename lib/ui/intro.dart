import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/l10n/strings.dart';
import '../core/theme/app_theme.dart';
import 'motion.dart';

/// The first three things anyone sees. They are not a feature tour: each one
/// answers a question a driver actually asks before trusting a mileage log
/// with a tax year. Shown once, skippable, and never again.
class IntroPages extends StatefulWidget {
  const IntroPages({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<IntroPages> createState() => _IntroPagesState();
}

class _IntroPagesState extends State<IntroPages> {
  final _controller = PageController();
  int _page = 0;

  static const _pages = [
    (title: 'intro1Title', body: 'intro1Body'),
    (title: 'intro2Title', body: 'intro2Body'),
    (title: 'intro3Title', body: 'intro3Body'),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    if (_page == _pages.length - 1) {
      widget.onDone();
      return;
    }
    _controller.nextPage(
      duration: Motion.of(context, const Duration(milliseconds: 320)),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final p = AppPalette.of(context);
    final last = _page == _pages.length - 1;
    return Scaffold(
      backgroundColor: p.paper,
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                child: TextButton(
                  onPressed: widget.onDone,
                  child: Text(s.t('introSkip')),
                ),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _pages.length,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (context, i) => _IntroPage(
                  index: i,
                  title: s.t(_pages[i].title),
                  body: s.t(_pages[i].body),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
              child: Pressable(
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _next,
                    child: Text(s.t(last ? 'introStart' : 'introNext')),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IntroPage extends StatelessWidget {
  const _IntroPage({required this.index, required this.title, required this.body});

  final int index;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final theme = Theme.of(context);
    // The art is not a small picture floating on paper: it sits on the same
    // tinted plate the Drive screen opens with, edge to edge, and the words
    // sit under it. Three pages, one shape, so the intro looks like the app
    // it is introducing rather than like a slideshow bolted on.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The art is not a small picture floating on paper: it sits on the
        // same tinted plate the Drive screen opens with, edge to edge, as a
        // band. The words and the dots then travel together under it, so the
        // space left over is split above and below them instead of opening a
        // hole between the paragraph and the dots.
        Expanded(
          flex: 4,
          child: Container(
            decoration: BoxDecoration(
              color: p.routeSoft,
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(30),
              ),
            ),
            child: Center(
              child: SizedBox(
                height: 300,
                child: switch (index) {
                  0 => const _RoadArt(),
                  1 => const _RatesArt(),
                  _ => const _OfflineArt(),
                },
              ),
            ),
          ),
        ),
        Expanded(
          flex: 6,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(title, style: theme.textTheme.headlineSmall),
                const SizedBox(height: 10),
                Text(
                  body,
                  style: theme.textTheme.bodyLarge?.copyWith(color: p.inkSoft),
                ),
                const SizedBox(height: 22),
                _Dots(count: 3, active: index),
              ],
            ),
          ),
        ),
      ],
    );
  }
}


/// The three marks that say where you are. They live with the words, not in a
/// band of their own, so the eye reads "page one of three" next to the page.
class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.active});

  final int count;
  final int active;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Row(
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: Motion.of(context, Motion.quick),
            margin: const EdgeInsetsDirectional.only(end: 8),
            width: i == active ? 22 : 8,
            height: 8,
            decoration: BoxDecoration(
              color: i == active ? p.route : p.line,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
      ],
    );
  }
}

/// A road running to the horizon with a marker travelling it. The movement is
/// one translate on one small widget: no repaint of the road, no opacity
/// animation, and nothing at all under reduce-motion.
class _RoadArt extends StatefulWidget {
  const _RoadArt();

  @override
  State<_RoadArt> createState() => _RoadArtState();
}

class _RoadArtState extends State<_RoadArt> with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: const Duration(seconds: 9));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // One pass, then the marker rests at the end of the road. It used to
    // repeat for as long as the page was open, which is decoration: a loop
    // never settles, so nothing downstream of it can either.
    final run = !Motion.reduced(context) && TickerMode.valuesOf(context).enabled;
    if (run && !_controller.isAnimating && _controller.value == 0) {
      _controller.forward();
    } else if (!run && _controller.isAnimating) {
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
    final p = AppPalette.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth;
        return AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final t = Curves.easeInOut.transform(_controller.value);
            return Stack(
              alignment: Alignment.center,
              children: [
                // The road is cut out of the plate in white, the way the Drive
                // screen's road is, so the two screens speak the same language.
                CustomPaint(
                  size: Size(width, 200),
                  painter: _RoadPainter(line: p.route, road: p.bright),
                ),
                Transform.translate(
                  offset: Offset(-width * 0.34 + width * 0.68 * t, 6),
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: p.earned,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: p.earned.withValues(alpha: 0.25),
                          blurRadius: 12,
                          spreadRadius: 4,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _RoadPainter extends CustomPainter {
  _RoadPainter({required this.line, required this.road});

  final Color line;
  final Color road;

  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.height / 2 + 24;
    final path = Path()
      ..moveTo(0, mid)
      ..cubicTo(
        size.width * 0.28,
        mid - 34,
        size.width * 0.62,
        mid + 34,
        size.width,
        mid - 10,
      );
    canvas.drawPath(
      path,
      Paint()
        ..color = road
        ..style = PaintingStyle.stroke
        ..strokeWidth = 18
        ..strokeCap = StrokeCap.round,
    );
    final dashes = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (var t = 0.02; t < 1; t += 0.06) {
      final metric = path.computeMetrics().first;
      final start = metric.getTangentForOffset(metric.length * t)?.position;
      final end = metric.getTangentForOffset(metric.length * (t + 0.028))?.position;
      if (start != null && end != null) {
        canvas.drawLine(start, end, dashes);
      }
    }
  }

  @override
  bool shouldRepaint(_RoadPainter old) => old.line != line || old.road != road;
}

/// Three rate bands, one per country, each with its own length. They draw in
/// once, left to right, and then stay still.
class _RatesArt extends StatelessWidget {
  const _RatesArt();

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final theme = Theme.of(context);
    const rows = [
      ('US', '76¢', 0.94),
      ('UK', '55p', 0.70),
      ('DE', '30¢', 0.46),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (final (i, row) in rows.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(
              children: [
                SizedBox(
                  width: 34,
                  child: Text(
                    row.$1,
                    style: theme.textTheme.labelMedium?.copyWith(color: p.inkSoft),
                  ),
                ),
                _GrowingBar(
                  fraction: row.$3,
                  delay: Duration(milliseconds: 90 * i),
                  // On the tinted plate a plate-coloured bar disappears, so
                  // the bars are the route blue itself: one solid, two quiet.
                  color: i == 0 ? p.route : p.route.withValues(alpha: 0.32),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 38,
                  child: Text(
                    row.$2,
                    textAlign: TextAlign.end,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: i == 0 ? p.route : p.inkSoft,
                    ),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 10),
        Row(
          children: [
            Icon(Icons.article_outlined, size: 18, color: p.inkSoft),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'IRS  ·  HMRC  ·  CRA  ·  ATO  ·  BMF  ·  GİB',
                style: theme.textTheme.bodySmall?.copyWith(color: p.route),
              ),
            ),
          ],
        ),
      ],
      ),
    );
  }
}

/// One bar growing to its fraction, once. Its own controller, so it is the
/// same in a test as on a phone, and it never runs again.
class _GrowingBar extends StatefulWidget {
  const _GrowingBar({
    required this.fraction,
    required this.delay,
    required this.color,
  });

  final double fraction;
  final Duration delay;
  final Color color;

  @override
  State<_GrowingBar> createState() => _GrowingBarState();
}

class _GrowingBarState extends State<_GrowingBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 560),
  );
  Timer? _start;

  @override
  void initState() {
    super.initState();
    _start = Timer(widget.delay, () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _start?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 170,
      height: 26,
      child: Motion.reduced(context)
          ? _bar(widget.fraction)
          : AnimatedBuilder(
              animation: _controller,
              builder: (context, _) => Align(
                alignment: AlignmentDirectional.centerStart,
                child: _bar(widget.fraction *
                    Curves.easeOutCubic.transform(_controller.value)),
              ),
            ),
    );
  }

  Widget _bar(double fraction) => Container(
        width: (170 * fraction).clamp(2.0, 170),
        height: 26,
        decoration: BoxDecoration(
          color: widget.color,
          borderRadius: BorderRadius.circular(8),
        ),
      );
}

/// A phone with the log inside it and the cloud crossed out. The only movement
/// is a slow breathing ring on the check, which is a transform and stops for
/// reduce-motion.
class _OfflineArt extends StatelessWidget {
  const _OfflineArt();

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final theme = Theme.of(context);
    return Center(
      child: Container(
        width: 190,
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 20),
        decoration: BoxDecoration(
          color: p.card,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: p.line),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.phone_iphone, size: 40, color: p.ink),
            const SizedBox(height: 12),
            for (var i = 0; i < 3; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: Container(
                  height: 8,
                  width: i == 2 ? 90 : 130,
                  decoration: BoxDecoration(
                    color: i == 0 ? p.routeSoft : p.cardDeep,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.cloud_off_outlined, size: 18, color: p.inkSoft),
                const SizedBox(width: 6),
                Icon(Icons.verified_outlined, size: 18, color: p.earned),
                const SizedBox(width: 6),
                BreathingDot(color: p.earned, size: 10),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'CSV  ·  PDF',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
