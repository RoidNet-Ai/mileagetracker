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

    return InkWell(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => CountryRatePage(country: country)),
      ),
      borderRadius: BorderRadius.circular(18),
      child: SectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(s.t(country.nameKey),
                      style: Theme.of(context).textTheme.titleMedium),
                ),
                if (country.hasPerUnitRate && business != null)
                  Text(
                    Money.rate(business.rate, country.currency),
                    style: TextStyle(
                      fontFamily: AppType.displayFamily(false),
                      fontSize: 24,
                      fontWeight: AppType.displayWeight(false),
                      color: p.route,
                    ),
                  )
                else
                  Pill(text: s.t('noRate'), tone: PillTone.amber),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              country.hasPerUnitRate
                  ? '${country.unit == RateUnit.mile ? s.t('perMile') : s.t('perKm')}'
                      '  ·  ${country.authority}'
                  : country.authority,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            TierBar(
              tiers: business == null ? const [] : period!.rates[Purpose.business]!,
              unitLabel: s.t('noRate'),
              currency: country.currency,
              hasRate: country.hasPerUnitRate && business != null,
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
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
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
                  FactRow(label: s.t('inForce'), value: period.label),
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
                                  ? '${_rateText(tier.rate)} ${country.currency} '
                                      '${s.t('flat', {'unit': unit})}'
                                  : '${_rateText(tier.rate)} ${country.currency} '
                                      '${s.t('firstUpTo', {
                                        'n': tier.upTo!.toStringAsFixed(0),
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
                          '${s.d(cap.amount.toStringAsFixed(0))} ${cap.currency}',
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

  static String _rateText(double rate) => rate < 1
      ? (rate * 100).toStringAsFixed(rate * 100 % 1 == 0 ? 0 : 1)
      : rate.toStringAsFixed(2);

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

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final p = AppPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(source.title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 2),
        Text('${source.publisher} · ${source.docRef}',
            style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 6),
        Text(source.establishes, style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: () => _open(source.url),
                child: Text(
                  source.url,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: p.route, decoration: TextDecoration.underline),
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
      appBar: AppBar(title: Text(s.t('sourcesTitle'))),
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
