import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/l10n/strings.dart';
import '../core/theme/app_theme.dart';
import '../core/util/money.dart';
import 'motion.dart';
import '../rates/rate_data.dart';

/// Artwork drawn by code, in this app's own subject: a road, a distance, a
/// rate band. No stock pictures, no empty boxes.

/// The home hero: a road running from a start pin to the end of the month,
/// with the year's claimable figure sitting on it.
class RouteHero extends StatelessWidget {
  const RouteHero({
    super.key,
    required this.headline,
    required this.caption,
    required this.progress,
    this.running = false,
    this.settle,
    this.plate = false,
  });

  final String headline;
  final String caption;

  /// 0 to 1: how far along the year's distance the log has come.
  final double progress;
  final bool running;

  /// Changing this value settles the headline: a trip saved, a vehicle
  /// switched, a language chosen. Nothing loops.
  final Object? settle;

  /// True when the hero is drawn on the tinted plate that runs to the top of
  /// the screen: the road is then cut out of the plate in white rather than
  /// drawn on paper, so it stays a road and not a smudge.
  final bool plate;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return SizedBox(
      height: plate ? 208 : 250,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: progress.clamp(0.0, 1.0)),
        duration: Motion.of(context, Motion.travel),
        curve: Curves.easeInOutCubic,
        builder: (context, travelled, _) => CustomPaint(
          painter: _RoutePainter(
            line: p.line,
            route: p.route,
            marker: running ? p.amber : p.earned,
            plate: plate,
            roadColor: plate ? p.bright : null,
            dashColor: plate ? p.routeSoft : null,
            travelledColor: plate ? p.route.withValues(alpha: 0.55) : null,
            progress: travelled,
            // The year starts at the right in Arabic, so the travelled part of
            // the road and the marker have to run right to left with it.
            mirrored:
                Directionality.of(context) == TextDirection.rtl,
          ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              EarnedSettle(
                trigger: settle ?? headline,
                child: Text(
                headline,
                style: TextStyle(
                  fontFamily: AppType.displayFamily(
                    Localizations.localeOf(context).languageCode == 'ar',
                  ),
                  fontSize: plate ? 46 : 52,
                  height: 1.02,
                  fontWeight: AppType.displayWeight(
                    Localizations.localeOf(context).languageCode == 'ar',
                  ),
                  color: p.ink,
                  letterSpacing: -0.5,
                ),
              ),
              ),
              const SizedBox(height: 8),
              Text(caption, style: Theme.of(context).textTheme.bodyMedium),
            ],
          ),
          ),
        ),
      ),
    );
  }
}

class _RoutePainter extends CustomPainter {
  _RoutePainter({
    required this.line,
    required this.route,
    required this.marker,
    required this.progress,
    this.mirrored = false,
    this.plate = false,
    this.roadColor,
    this.dashColor,
    this.travelledColor,
  });

  final Color line;
  final Color route;
  final Color marker;
  final double progress;
  final bool mirrored;
  final bool plate;
  final Color? roadColor;
  final Color? dashColor;
  final Color? travelledColor;

  @override
  void paint(Canvas canvas, Size size) {
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 18
      ..strokeCap = StrokeCap.round
      ..color = roadColor ?? line.withValues(alpha: 0.7);

    // The road itself runs past both edges so it reads as a road rather than
    // a line that stops, but the marker is measured on an inset copy of the
    // same curve, so at either end of the year it stays on the screen instead
    // of being cut in half by the edge.
    Path curve(double left, double right) => Path()
      ..moveTo(left, size.height * 0.78)
      ..cubicTo(
        size.width * 0.26,
        size.height * 0.54,
        size.width * 0.58,
        size.height * 0.96,
        right,
        size.height * 0.70,
      );

    final path = curve(-20, size.width + 24);

    canvas.drawPath(path, base);

    // The travelled part of the road, measured along the same path.
    final metric = path.computeMetrics().first;
    final at = mirrored ? 1.0 - progress : progress;
    final travelled = mirrored
        ? metric.extractPath(metric.length * at, metric.length)
        : metric.extractPath(0, metric.length * at);
    canvas.drawPath(
      travelled,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 18
        ..strokeCap = StrokeCap.round
        ..color = travelledColor ?? route.withValues(alpha: 0.20),
    );

    // Dashes down the middle of the road, so it reads as a road and not a line.
    final dash = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = dashColor ?? Colors.white.withValues(alpha: 0.85);
    for (var d = 0.0; d < metric.length; d += 26) {
      final start = metric.getTangentForOffset(d);
      final end = metric.getTangentForOffset(math.min(d + 12, metric.length));
      if (start == null || end == null) continue;
      canvas.drawLine(start.position, end.position, dash);
    }

    // The marker sits where the log has reached.
    final markerMetric = curve(20, size.width - 20).computeMetrics().first;
    final markerAt =
        markerMetric.getTangentForOffset(markerMetric.length * at);
    if (markerAt != null) {
      canvas.drawCircle(
        markerAt.position,
        9,
        Paint()..color = marker,
      );
      canvas.drawCircle(
        markerAt.position,
        16,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = marker.withValues(alpha: 0.35),
      );
    }
  }

  @override
  bool shouldRepaint(_RoutePainter old) =>
      old.progress != progress ||
      old.marker != marker ||
      old.mirrored != mirrored ||
      old.plate != plate;
}


/// A day of driving as a road: how far that day ran, against the longest day
/// on the screen. It is the shape of the week at a glance, drawn in the same
/// language as the home road, and it never moves.
class DayGlyph extends StatelessWidget {
  const DayGlyph({super.key, required this.fraction, this.width = 56});

  /// 0 to 1: this day's distance against the longest day shown.
  final double fraction;
  final double width;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return SizedBox(
      width: width,
      height: 14,
      child: CustomPaint(
        painter: _DayGlyphPainter(
          fraction: fraction.clamp(0.0, 1.0),
          line: p.line,
          route: p.route,
        ),
      ),
    );
  }
}

class _DayGlyphPainter extends CustomPainter {
  _DayGlyphPainter({
    required this.fraction,
    required this.line,
    required this.route,
  });

  final double fraction;
  final Color line;
  final Color route;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final start = Offset(0, y);
    final end = Offset(size.width, y);
    canvas.drawLine(
      start,
      end,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..color = line,
    );
    if (fraction <= 0) return;
    final at = Offset(size.width * fraction, y);
    canvas.drawLine(
      start,
      at,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..color = route,
    );
    canvas.drawCircle(at, 3.4, Paint()..color = route);
  }

  @override
  bool shouldRepaint(_DayGlyphPainter old) =>
      old.fraction != fraction || old.line != line || old.route != route;
}

/// A country's rate bands as one bar: the width of each band is how far it
/// runs, and the label is the rate. It answers "how is this rate applied"
/// faster than a paragraph.
class TierBar extends StatelessWidget {
  const TierBar({
    super.key,
    required this.tiers,
    required this.unitLabel,
    required this.currency,
    required this.hasRate,
  });

  final List<Tier> tiers;
  final String unitLabel;
  final String currency;
  final bool hasRate;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final s = Theme.of(context).textTheme;
    if (!hasRate || tiers.isEmpty) {
      return Container(
        height: 44,
        decoration: BoxDecoration(
          color: p.amberSoft,
          borderRadius: BorderRadius.circular(10),
        ),
        alignment: Alignment.center,
        child: Text(unitLabel, style: s.bodySmall?.copyWith(color: p.amber)),
      );
    }
    final capped = tiers.where((t) => t.upTo != null).toList();
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Motion.of(context, const Duration(milliseconds: 520)),
      curve: Curves.easeOutCubic,
      builder: (context, drawn, child) => Transform.scale(
        scaleX: drawn,
        alignment: AlignmentDirectional.centerStart,
        child: child,
      ),
      child: SizedBox(
      height: 46,
      child: Row(
        children: [
          for (var i = 0; i < tiers.length; i++)
            Expanded(
              flex: capped.isEmpty ? 1 : (i == 0 ? 6 : 4),
              child: Container(
                margin: EdgeInsetsDirectional.only(end: i == tiers.length - 1 ? 0 : 6),
                decoration: BoxDecoration(
                  color: i == 0 ? p.routeSoft : p.cardDeep,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Text(
                  Money.rate(tiers[i].rate, currency,
                      localeCode: Strings.of(context).code),
                  style: s.labelLarge?.copyWith(
                    color: i == 0 ? p.route : p.inkSoft,
                    fontSize: 13,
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

/// Seven bars: the last week of driving. Height is the day's distance, so the
/// shape of the week is visible at a glance.
class WeekBars extends StatelessWidget {
  const WeekBars({super.key, required this.values, required this.today});
  final List<double> values;
  final int today;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final peak = values.fold<double>(0, math.max);
    return SizedBox(
      height: 64,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < values.length; i++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween<double>(
                      begin: 0,
                      end: peak == 0 ? 4 : 6 + (values[i] / peak) * 54,
                    ),
                    // Staggered left to right, so the week fills in as a shape.
                    duration: Motion.of(
                      context,
                      Duration(milliseconds: 420 + i * 45),
                    ),
                    curve: Curves.easeOutCubic,
                    builder: (context, height, _) => Container(
                      height: height,
                      decoration: BoxDecoration(
                        color: i == today ? p.route : p.routeSoft,
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
