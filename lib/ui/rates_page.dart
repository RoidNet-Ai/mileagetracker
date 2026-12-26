import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/ads/banner_ad_bar.dart';
import '../core/l10n/strings.dart';
import '../core/theme/app_theme.dart';
import '../data/models.dart';
import '../rates/rate_data.dart';
import '../core/util/money.dart';
import '../rates/sources.dart';
import 'artwork.dart';
import 'widgets.dart';

class RatesPage extends StatelessWidget {
  const RatesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final p = AppPalette.of(context);
    final now = DateTime.now();

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      children: [
        PageHeader(kicker: s.t('ratesKicker'), title: s.t('ratesTitle')),
        const SizedBox(height: 8),
        Text(s.t('sourcesIntro'), style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 16),
        for (final country in allCountries) ...[
          _CountryCard(country: country, today: now),
          const SizedBox(height: 12),
        ],
        const SizedBox(height: 6),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SourcesPage()),
            ),
            icon: const Icon(Icons.link),
            label: Text(s.t('viewSources')),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '${s.t('readOn')} ${s.d('2026-12-18')}',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: p.inkSoft),
        ),
        const BannerAdBar(),
      ],
    );
  }
}

class _CountryCard extends StatelessWidget {
  const _CountryCard({required this.country, required this.today});
  final CountryRates country;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final p = AppPalette.of(context);
    final period = country.periodFor(today);
    final business = period?.rates[Purpose.business]?.first;

    final source = period == null ? null : sourceById(period.sourceId);

    return InkWell(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => CountryRatePage(country: country)),
      ),
      borderRadius: BorderRadius.circular(18),
      child: SectionCard(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // The bands are the card's spine, not a strip inside it: the card
            // is a citation, and the shape of the rate is its first line.
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: TierBar(
                tiers: business == null ? const [] : period!.rates[Purpose.business]!,
                unitLabel: s.t('noRate'),
                currency: country.currency,
                hasRate: country.hasPerUnitRate && business != null,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(s.t(country.nameKey),
                            style: Theme.of(context).textTheme.titleMedium),
                      ),
                      // The figure is already the card's spine above; repeating
                      // it here was the loudest thing on a page about sources.
                      if (!country.hasPerUnitRate || business == null)
                        Pill(text: s.t('noRate'), tone: PillTone.amber),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    country.hasPerUnitRate
                        ? '${country.unit == RateUnit.mile ? s.t('perMile') : s.t('perKm')}'
                            '  ·  ${country.authority}'
                        : country.authority,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (source != null) ...[
                    const SizedBox(height: 12),
                    // The document itself, as a drawn citation: what was read,
                    // when it was read, and when it applies.
                    Container(
                      decoration: BoxDecoration(
                        color: p.cardDeep,
                        borderRadius: BorderRadius.circular(12),
                        border: Border(
                          left: BorderSide(color: p.route, width: 3),
                        ),
                      ),
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.description_outlined,
                                  size: 15, color: p.route),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  source.docRef,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(color: p.ink),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          // Each fact is its own line with the Latin value in
                          // a left-to-right isolate, so an Arabic card reads
                          // "in force: 2026-07-01 to 2026-12-31" in that order
                          // instead of having the dates reordered by the
                          // paragraph direction.
                          _CiteFact(
                            label: s.t('inForce'),
                            value: s.range(period!.from, period.to),
                          ),
                          const SizedBox(height: 3),
                          _CiteFact(
                            label: s.t('readOn'),
                            value: s.d(source.retrievedOn),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class CountryRatePage extends StatelessWidget {
  const CountryRatePage({super.key, required this.country});
  final CountryRates country;

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final p = AppPalette.of(context);
    final now = DateTime.now();
    final period = country.periodFor(now);
    final unit = country.unit == RateUnit.mile ? s.t('mi') : s.t('km');

    return Scaffold(
      appBar: AppBar(title: Text(s.t(country.nameKey))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        children: [
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.t('authority'), style: Theme.of(context).textTheme.labelMedium),
                const SizedBox(height: 2),
                Text(country.authority, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 10),
                if (period != null) ...[
                  FactRow(
                    label: s.t('inForce'),
                    value: s.range(period.from, period.to),
                  ),
                  if (period.noteKey != null)
                    Text(s.t(period.noteKey!), style: Theme.of(context).textTheme.bodySmall),
                ] else
                  Text(s.t('noRate'), style: Theme.of(context).textTheme.bodyMedium),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (period != null)
            SectionCard(
              title: s.t('tiers'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final entry in period.rates.entries)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(purposeLabel(s, entry.key.name),
                              style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 2),
                          for (final tier in entry.value)
                            Text(
                              tier.upTo == null
                                  ? '${Money.rate(tier.rate, country.currency, localeCode: s.code)} '
                                      '${s.t('flat', {
                                        'unit': country.unit == RateUnit.mile
                                            ? s.t('flatUnitMile')
                                            : s.t('flatUnitKm'),
                                      })}'
                                  : '${Money.rate(tier.rate, country.currency, localeCode: s.code)} '
                                      '${s.t('firstUpTo', {
                                        'n': s.d(tier.upTo!.toStringAsFixed(0)),
                                        'unit': unit,
                                      })}',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                        ],
                      ),
                    ),
                  if (period.annualCap != null)
                    Text(
                      s.t('noteAuCap'),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                ],
              ),
            ),
          if (country.caps.isNotEmpty) ...[
            const SizedBox(height: 12),
            SectionCard(
              title: s.t('caps'),
              child: Column(
                children: [
                  for (final cap in country.caps)
                    FactRow(
                      label: s.t(cap.key),
                      value:
                          Money.amount(cap.amount, cap.currency, s.code),
                    ),
                ],
              ),
            ),
          ],
          if (country.retention != null) ...[
            const SizedBox(height: 12),
            SectionCard(
              title: s.t('retentionTitle'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.t('retentionLine', {
                      'years': '${country.retention!.years}',
                      'from': s.t(country.retention!.fromKey),
                    }),
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  if (country.retention!.extraKey != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      s.t(country.retention!.extraKey!),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                  const SizedBox(height: 6),
                  InkWell(
                    onTap: () => _open(sourceById(country.retention!.sourceId).url),
                    child: Row(
                      children: [
                        Icon(Icons.description_outlined, size: 14, color: p.route),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            sourceById(country.retention!.sourceId).docRef,
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: p.route),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          SectionCard(
            title: s.t('lawNotes'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final note in country.notes) ...[
                  Text(s.t(note.key), style: Theme.of(context).textTheme.bodyMedium),
                  const SizedBox(height: 6),
                  InkWell(
                    onTap: () => _open(sourceById(note.sourceId).url),
                    child: Row(
                      children: [
                        Icon(Icons.description_outlined, size: 14, color: p.route),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            sourceById(note.sourceId).docRef,
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: p.route),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: s.t('sources'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final id in _sourcesFor(country))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: SourceTile(source: sourceById(id)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static List<String> _sourcesFor(CountryRates country) {
    final ids = <String>{
      for (final p in country.periods) p.sourceId,
      for (final n in country.notes) n.sourceId,
    };
    return ids.toList();
  }
}

class SourceTile extends StatelessWidget {
  const SourceTile({super.key, required this.source});
  final RateSource source;

  /// The link as a person reads it: host and path, no scheme, one line.
  /// The tap still opens the full address.
  static String displayUrl(String url) {
    var text = url.replaceFirst(RegExp(r'^https?://'), '');
    if (text.startsWith('www.')) text = text.substring(4);
    return Uri.decodeComponent(text);
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final p = AppPalette.of(context);
    // Source titles and sentences are English documents. In an Arabic
    // screen they keep their own left-to-right order instead of being
    // reordered by the paragraph direction.
    Widget english(String text, TextStyle? style) => Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(text, style: style),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        english(source.title, Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 2),
        english('${source.publisher} \u00B7 ${source.docRef}',
            Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 6),
        english(source.establishes, Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: () => _open(source.url),
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    displayUrl(source.url),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: p.route,
                        decoration: TextDecoration.underline),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text('${s.t('readOn')} ${s.d(source.retrievedOn)}',
                style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ],
    );
  }
}

class SourcesPage extends StatelessWidget {
  const SourcesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    return Scaffold(
      appBar: AppBar(),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          PageHeader(kicker: s.t('sourcesKicker'), title: s.t('sourcesTitle')),
          const SizedBox(height: 8),
          Text(s.t('sourcesIntro'), style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 16),
          for (final source in allSources) ...[
            SectionCard(child: SourceTile(source: source)),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

Future<void> _open(String url) async {
  final uri = Uri.parse(url);
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}

/// One fact on a citation card: the label, then the value as its own token.
class _CiteFact extends StatelessWidget {
  const _CiteFact({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$label: ', style: theme.textTheme.bodySmall),
        Expanded(
          child: Text(
            '\u2066$value\u2069',
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppPalette.of(context).ink,
            ),
          ),
        ),
      ],
    );
  }
}
