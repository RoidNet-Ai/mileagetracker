import 'package:material_ui/material_ui.dart';

import '../core/l10n/strings.dart';
import '../core/theme/app_theme.dart';

/// Shared page pieces, so every screen keeps the same rhythm: a small label,
/// a serif heading, a line of plain text, then cards.

class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.kicker, required this.title, this.trailing});
  final String kicker;
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = AppPalette.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                Strings.of(context).upper(kicker),
                style: theme.textTheme.labelMedium?.copyWith(
                  color: p.route,
                  letterSpacing: 1.1,
                ),
              ),
              const SizedBox(height: 6),
              // A single Arabic word has no space to wrap at, so when it does not fit
              // the line Flutter breaks it between letters, and the joined
              // glyphs make «الإعدادات» read as «الاعداد» plus a stray «ت».
              // Scale down instead: the word stays whole, and the scale only
              // applies where it would otherwise have broken.
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(title, style: theme.textTheme.headlineMedium),
              ),
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}

class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    this.title,
    this.trailing,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color,
  });

  final String? title;
  final Widget? trailing;
  final Widget child;
  final EdgeInsets padding;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = AppPalette.of(context);
    return Container(
      decoration: BoxDecoration(
        color: color ?? p.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.line),
      ),
      padding: EdgeInsets.zero,
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: padding,
          child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            Row(
              children: [
                Expanded(
                  child: Text(title!, style: theme.textTheme.titleMedium),
                ),
                ?trailing,
              ],
            ),
            const SizedBox(height: 12),
          ],
          child,
        ],
          ),
        ),
      ),
    );
  }
}

/// A number that matters, with its label under it.
class Figure extends StatelessWidget {
  const Figure({
    super.key,
    required this.value,
    required this.label,
    this.color,
    this.size = 26,
  });

  final String value;
  final String label;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = AppPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: TextStyle(
            fontFamily: AppType.displayFamily(false),
            fontSize: size,
            fontWeight: AppType.displayWeight(false),
            height: 1.1,
            color: color ?? p.ink,
          ),
        ),
        const SizedBox(height: 4),
        Text(label, style: theme.textTheme.bodySmall),
      ],
    );
  }
}

/// A line of small facts about one thing: the source of a rate, an effective
/// date, a threshold.
class FactRow extends StatelessWidget {
  const FactRow({super.key, required this.label, required this.value, this.onTap});
  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = AppPalette.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 118,
              child: Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(color: p.inkSoft),
              ),
            ),
            Expanded(
              child: Text(
                value,
                style: theme.textTheme.bodyMedium?.copyWith(color: p.ink),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class Pill extends StatelessWidget {
  const Pill({super.key, required this.text, this.tone = PillTone.neutral});
  final String text;
  final PillTone tone;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final (bg, fg) = switch (tone) {
      PillTone.route => (p.routeSoft, p.route),
      PillTone.amber => (p.amberSoft, p.amber),
      PillTone.earned => (p.cardDeep, p.earned),
      PillTone.neutral => (p.cardDeep, p.inkSoft),
      // On the tinted plate the pills cannot use the plate's own tint, so they
      // are cut out of it: one solid, one quiet, both readable on routeSoft.
      PillTone.plate => (p.bright, p.route),
      PillTone.plateQuiet => (p.route.withValues(alpha: 0.12), p.route),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context)
            .textTheme
            .labelMedium
            ?.copyWith(color: fg, letterSpacing: 0.2),
      ),
    );
  }
}

enum PillTone { neutral, route, amber, earned, plate, plateQuiet }

/// The empty state every list uses, so "nothing here" never looks broken.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    required this.body,
    this.icon,
    this.action,
  });
  final String title;
  final String body;
  final IconData? icon;

  /// What the person can do about the empty state, when there is something.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = AppPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 12),
      child: Column(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 40, color: p.inkSoft),
            const SizedBox(height: 12),
          ],
          Text(title, style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text(body, style: theme.textTheme.bodyMedium, textAlign: TextAlign.center),
          if (action != null) ...[
            const SizedBox(height: 18),
            action!,
          ],
        ],
      ),
    );
  }
}

String purposeLabel(Strings s, String id) => s.purposeLabel(id);
