import 'package:material_ui/material_ui.dart';

import '../core/billing.dart';
import '../core/config/app_config.dart';
import '../core/l10n/bidi.dart';
import '../core/l10n/strings.dart';
import '../core/theme/app_theme.dart';
import '../data/models.dart';
import '../data/providers.dart';
import '../rates/rate_data.dart';
import 'paywall.dart';
import 'rates_page.dart';
import 'widgets.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final s = Strings.of(context);
    final p = AppPalette.of(context);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      children: [
        PageHeader(kicker: s.t('settingsKicker'), title: s.t('tabSettings')),
        const SizedBox(height: 16),
        // The whole configuration of a mileage log in one plate: the vehicle
        // the trips belong to, the country whose rates apply to it, the unit
        // its distances are read in, and the plan. Everything below this is
        // the detail of those four facts.
        _VehiclePlate(controller: c),
        const SizedBox(height: 12),
        SectionCard(
          title: s.t('language'),
          child: Column(
            children: [
              for (final entry in const {
                'system': null,
                'en': 'English',
                'ar': 'العربية',
                'tr': 'Türkçe',
                'de': 'Deutsch',
              }.entries)
                _ChoiceRow(
                  label: entry.value ?? s.t('followPhone'),
                  selected: c.settings.language == entry.key,
                  onTap: () => c.saveSettings(c.settings.copyWith(language: entry.key)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: s.t('units'),
          child: Column(
            children: [
              for (final entry in const {
                'auto': 'unitsAuto',
                'km': 'unitsKm',
                'mi': 'unitsMi',
              }.entries)
                _ChoiceRow(
                  label: s.t(entry.value),
                  selected: c.settings.unitMode == entry.key,
                  onTap: () => c.saveSettings(c.settings.copyWith(unitMode: entry.key)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: s.t('vehicle'),
          child: Column(
            children: [
              for (final v in c.vehicles)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.directions_car_outlined),
                  title: Text(v.name),
                  subtitle: Text(s.t(countryByCode(v.countryCode).nameKey)),
                  trailing: c.currentVehicle?.id == v.id
                      ? Icon(Icons.check, color: p.route)
                      : null,
                  onTap: () => c.saveSettings(c.settings.copyWith(defaultVehicleId: v.id)),
                ),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    // One vehicle is free; a second is what the unlock buys.
                    if (!Billing.isPro.value &&
                        c.vehicles.length >= Billing.freeVehicles) {
                      openPaywall(context);
                      return;
                    }
                    _addVehicle(context, c, s);
                  },
                  icon: const Icon(Icons.add),
                  label: Text(s.t('newVehicle')),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        ValueListenableBuilder<bool>(
          valueListenable: Billing.isPro,
          builder: (context, pro, _) => SectionCard(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                pro ? Icons.verified_outlined : Icons.lock_open_outlined,
                color: pro ? p.earned : p.inkSoft,
              ),
              title: Text(pro ? s.t('proActive') : s.t('unlockTitle')),
              subtitle: Text(
                pro ? s.t('unlockNoAds') : s.t('proFree'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              trailing: pro ? null : const Icon(Icons.chevron_right),
              onTap: pro ? null : () => openPaywall(context),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: s.t('sources'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.t('aboutBody'), style: Theme.of(context).textTheme.bodyMedium),
              const SizedBox(height: 10),
              Row(
                children: [
                  Pill(text: s.t('offline'), tone: PillTone.earned),
                  const SizedBox(width: 8),
                  Pill(text: s.t('noAccount'), tone: PillTone.route),
                ],
              ),
              const SizedBox(height: 12),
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
                '${s.t('readOn')} ${s.d(AppConfig.ratesReviewedOn)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          '${AppConfig.appNameEn} · ${AppConfig.packageName}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  Future<void> _addVehicle(BuildContext context, AppController c, Strings s) async {
    final name = TextEditingController();
    final plate = TextEditingController();
    final odo = TextEditingController();
    var country = 'US';
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setState) => AlertDialog(
          title: Text(s.t('newVehicle')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  decoration: InputDecoration(labelText: s.t('vehicleName')),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: plate,
                  decoration: InputDecoration(labelText: s.t('plate')),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: country,
                  decoration: InputDecoration(labelText: s.t('country')),
                  items: [
                    for (final c in allCountries)
                      DropdownMenuItem(value: c.code, child: Text(s.t(c.nameKey))),
                  ],
                  onChanged: (v) => setState(() => country = v ?? country),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: odo,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: s.t('openingOdometer')),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(s.t('cancel')),
            ),
            FilledButton(
              onPressed: () async {
                final label = name.text.trim().isEmpty ? s.t('vehicle') : name.text.trim();
                await c.addVehicle(Vehicle(
                  id: '${DateTime.now().microsecondsSinceEpoch}',
                  name: label,
                  plate: plate.text.trim(),
                  countryCode: country,
                  unitMiles: countryByCode(country).unit == RateUnit.mile,
                  openingOdometer:
                      double.tryParse(odo.text.replaceAll(',', '.')) ?? 0,
                ));
                if (dialogContext.mounted) Navigator.of(dialogContext).pop();
              },
              child: Text(s.t('save')),
            ),
          ],
        ),
      ),
    );
    name.dispose();
    plate.dispose();
    odo.dispose();
  }
}

/// One choice in a list: the label, and a check when it is the chosen one.
class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
        child: Row(
          children: [
            Expanded(
              child: Text(label, style: Theme.of(context).textTheme.bodyLarge),
            ),
            if (selected) Icon(Icons.check, color: p.route, size: 20),
          ],
        ),
      ),
    );
  }
}

/// The plate: a registration document, drawn. It does not move.
class _VehiclePlate extends StatelessWidget {
  const _VehiclePlate({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final p = AppPalette.of(context);
    final theme = Theme.of(context);
    final vehicle = controller.currentVehicle;
    final country = vehicle == null ? null : countryByCode(vehicle.countryCode);
    final unit = vehicle == null
        ? s.t('unitsAuto')
        : controller.showMiles(vehicle.countryCode)
            ? s.t('unitsMi')
            : s.t('unitsKm');

    return Container(
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.line),
      ),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.t('vehicle').toUpperCase(),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: p.route,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      vehicle?.name ?? s.t('newVehicle'),
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (vehicle != null && vehicle.plate.trim().isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        // A plate is Latin and digits mixed: one token, or an
                        // Arabic screen reorders it.
                        bidiIsolated(vehicle.plate),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: p.inkSoft,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              ValueListenableBuilder<bool>(
                valueListenable: Billing.isPro,
                builder: (context, pro, _) => Pill(
                  text: pro ? s.t('proActive') : s.t('proFree'),
                  tone: pro ? PillTone.earned : PillTone.neutral,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Divider(height: 1, color: p.line),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _PlateFact(
                  label: s.t('country'),
                  value: country == null ? '-' : s.t(country.nameKey),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(child: _PlateFact(label: s.t('units'), value: unit)),
            ],
          ),
        ],
      ),
    );
  }
}

/// One stamped fact on the plate.
class _PlateFact extends StatelessWidget {
  const _PlateFact({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = AppPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(color: p.inkSoft),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}
