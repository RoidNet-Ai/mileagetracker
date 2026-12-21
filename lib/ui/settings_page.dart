import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/ads/rewarded_ad.dart';
import '../core/billing.dart';
import '../core/config/app_config.dart';
import '../core/l10n/bidi.dart';
import '../core/l10n/strings.dart';
import '../core/theme/app_theme.dart';
import '../data/backup.dart';
import '../data/providers.dart';
import '../tracking/auto_tracking.dart';
import '../rates/rate_data.dart';
import 'paywall.dart';
import 'rates_page.dart';
import 'vehicle_dialog.dart';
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
        const _RewardedCard(),
        const SizedBox(height: 12),
        // Two settings, not two menus: five languages and three unit modes
        // as chips, so the whole of Settings fits on one screen instead of
        // scrolling past a list of words to reach the next thing.
        SectionCard(
          title: s.t('language'),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in const {
                'system': null,
                'en': 'English',
                'ar': 'العربية',
                'tr': 'Türkçe',
                'de': 'Deutsch',
              }.entries)
                ChoiceChip(
                  label: Text(entry.value ?? s.t('followPhone')),
                  selected: c.settings.language == entry.key,
                  onSelected: (_) => c.saveSettings(
                    c.settings.copyWith(language: entry.key),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: s.t('units'),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in const {
                'auto': 'unitsAuto',
                'km': 'unitsKm',
                'mi': 'unitsMi',
              }.entries)
                ChoiceChip(
                  label: Text(s.t(entry.value)),
                  selected: c.settings.unitMode == entry.key,
                  onSelected: (_) => c.saveSettings(
                    c.settings.copyWith(unitMode: entry.key),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const _TrackingCard(),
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
                  // The form always opens; whether a second vehicle is free or
                  // part of the unlock is decided when the form is saved, so
                  // this button never answers with nothing.
                  onPressed: () => _addVehicle(context, c, s),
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
        const _BackupCard(),
        const SizedBox(height: 12),
        SectionCard(
          title: s.t('sources'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.t('aboutBody'), style: Theme.of(context).textTheme.bodyMedium),
              const SizedBox(height: 10),
              // Two pills that wrap instead of a Row that overflows: the
              // German and Arabic words for these are longer than the English
              // ones, and a fixed Row pushed 54 pixels off a 360-wide screen.
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  Pill(text: s.t('offline'), tone: PillTone.earned),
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
        const _ContactCard(),
        const SizedBox(height: 12),
        Text(
          '${AppConfig.appNameEn} · ${AppConfig.packageName}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  Future<void> _addVehicle(BuildContext context, AppController c, Strings s) =>
      showAddVehicleDialog(context, c, s);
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


/// The switch that lets the app record a drive by itself.
///
/// It is off until the person turns it on, the permission is asked for at that
/// moment rather than at install, and the battery cost is written on the
/// switch itself rather than in a help page nobody opens.
class _TrackingCard extends StatefulWidget {
  const _TrackingCard();

  @override
  State<_TrackingCard> createState() => _TrackingCardState();
}

class _TrackingCardState extends State<_TrackingCard> {
  final _tracker = AutoTracker();
  bool _busy = false;
  bool _supported = true;
  String? _note;

  @override
  void initState() {
    super.initState();
    _probe();
  }

  Future<void> _probe() async {
    final supported = await _tracker.isSupported();
    if (!mounted) return;
    setState(() => _supported = supported);
  }

  Future<void> _toggle(AppController c, bool wanted) async {
    final s = Strings.of(context);
    setState(() {
      _busy = true;
      _note = null;
    });
    if (!wanted) {
      await _tracker.disable();
      await c.saveSettings(c.settings.copyWith(autoTrackEnabled: false));
      if (mounted) {
        setState(() {
          _busy = false;
          _note = s.t('trackingOff');
        });
      }
      return;
    }
    final granted = await _tracker.enable();
    if (!mounted) return;
    if (granted) {
      await c.saveSettings(c.settings.copyWith(autoTrackEnabled: true));
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      // A refused permission leaves the switch off and says why. Leaving it on
      // would promise a record that will never exist.
      _note = granted ? s.t('trackingOn') : s.t('trackingNeedsPermission');
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final s = Strings.of(context);
    final on = c.settings.autoTrackEnabled;
    return SectionCard(
      title: s.t('trackingTitle'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: on,
            onChanged: !_supported || _busy ? null : (v) => _toggle(c, v),
            title: Text(s.t('trackingSwitch')),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(s.t('trackingCost')),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            !_supported
                ? s.t('trackingUnsupported')
                : (_note ?? (on ? s.t('trackingOn') : s.t('trackingOff'))),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

/// A file the person owns: export it wherever they keep files, restore it on
/// any phone. No account, no server, no sign-in.
class _BackupCard extends StatefulWidget {
  const _BackupCard();

  @override
  State<_BackupCard> createState() => _BackupCardState();
}

class _BackupCardState extends State<_BackupCard> {
  bool _busy = false;
  String? _message;
  bool _failed = false;

  Future<void> _export(AppController c) async {
    final s = Strings.of(context);
    setState(() {
      _busy = true;
      _message = null;
      _failed = false;
    });
    try {
      final file = await Backup.writeFile(c.store);
      await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path)], subject: s.t('backupTitle')),
      );
      if (mounted) setState(() => _message = s.t('backupExported'));
    } catch (_) {
      if (mounted) {
        setState(() {
          _failed = true;
          _message = s.t('backupExportFailed');
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore(AppController c) async {
    final s = Strings.of(context);
    setState(() {
      _busy = true;
      _message = null;
      _failed = false;
    });
    try {
      final picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      if (picked.isEmpty) return;
      final path = picked.first.path;
      if (path == null) {
        setState(() {
          _failed = true;
          _message = s.t('backupUnreadable');
        });
        return;
      }
      final text = await File(path).readAsString();
      final backup = Backup.decode(text);
      if (!mounted) return;
      final go = await _confirm(c, s, backup);
      if (!go) return;
      final report = await Backup.restore(c, text);
      if (!mounted) return;
      setState(() {
        _message = [
          s.t('backupDone', {
            'trips': '${report.trips}',
            'vehicles': '${report.vehicles}',
            'photos': '${report.photos}',
          }),
          if (report.missingPhotos.isNotEmpty)
            s.t('backupMissingPhotos', {'n': '${report.missingPhotos.length}'}),
        ].join(' ');
      });
    } on BackupRefusal catch (refusal) {
      if (mounted) {
        setState(() {
          _failed = true;
          _message = '${s.t('backupRefused')} ${s.t(refusal.key)}'
              '${refusal.detail == null ? '' : ': ${refusal.detail}'}';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _failed = true;
          _message = s.t('backupUnreadable');
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirm(AppController c, Strings s, Backup backup) async {
    final answer = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.t('backupConfirmTitle')),
        content: Text(s.t('backupConfirmBody', {
          'now': '${c.trips.length}',
          'backup': '${backup.data.trips.length}',
        })),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(s.t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(s.t('backupConfirmAction')),
          ),
        ],
      ),
    );
    return answer ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final s = Strings.of(context);
    final p = AppPalette.of(context);
    return SectionCard(
      title: s.t('backupTitle'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.t('backupIntro'), style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _busy ? null : () => _export(c),
              icon: const Icon(Icons.ios_share),
              label: Text(s.t('backupExport')),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _busy ? null : () => _restore(c),
              icon: const Icon(Icons.file_open_outlined),
              label: Text(s.t('backupRestore')),
            ),
          ),
          if (_busy || _message != null) ...[
            const SizedBox(height: 10),
            Text(
              _busy ? s.t('backupWorking') : _message!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: _failed ? p.ink : null,
                  ),
            ),
          ],
        ],
      ),
    );
  }
}


/// Rewarded entry, visible in Settings before any free limit: watch one
/// short ad, every ad stops for 24 hours. Hidden for Pro.
class _RewardedCard extends StatefulWidget {
  const _RewardedCard();

  @override
  State<_RewardedCard> createState() => _RewardedCardState();
}

class _RewardedCardState extends State<_RewardedCard> {
  bool _busy = false;
  String? _message;

  Future<void> _watch() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    final earned = await RewardedAds.show();
    if (earned) await Billing.grantRewardedAdFreeDay();
    if (!mounted) return;
    final s = Strings.of(context);
    setState(() {
      _busy = false;
      _message = s.t(earned ? 'rewardedDone' : 'rewardedFailed');
    });
  }

  @override
  Widget build(BuildContext context) {
    if (Billing.isPro.value) return const SizedBox.shrink();
    final s = Strings.of(context);
    return SectionCard(
      title: s.t('rewardedTitle'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.t('rewardedBody')),
          const SizedBox(height: 10),
          FilledButton(
            onPressed: _busy ? null : _watch,
            child: Text(s.t('rewardedButton')),
          ),
          if (_message != null) ...[
            const SizedBox(height: 8),
            Text(_message!),
          ],
        ],
      ),
    );
  }
}


/// Contact by market, rate, privacy and terms. Arabic UI: WhatsApp first
/// with the development message. Other languages: support email first,
/// WhatsApp secondary with an app-support message. The number itself is
/// never shown as text.
class _ContactCard extends StatelessWidget {
  const _ContactCard();

  Future<void> _open(String url) async {
    final uri = Uri.parse(url);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final arabic = s.code == 'ar';
    final whatsapp = ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.chat_outlined),
      title: Text(s.t('contactWhatsapp')),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _open(AppConfig.getWhatsappUrl(s.code)),
    );
    final email = ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.mail_outline),
      title: Text(s.t('contactEmail')),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _open(AppConfig.supportEmailUrl),
    );
    return SectionCard(
      title: s.t('contactTitle'),
      child: Column(
        children: [
          if (arabic) whatsapp else email,
          if (!arabic) whatsapp,
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.star_outline),
            title: Text(s.t('rateApp')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _open(
              Theme.of(context).platform == TargetPlatform.iOS
                  ? AppConfig.appStoreUrl
                  : AppConfig.playStoreUrl,
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.privacy_tip_outlined),
            title: Text(s.t('privacyPolicy')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _open(AppConfig.privacyPolicyUrl),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.description_outlined),
            title: Text(s.t('termsOfUse')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _open(AppConfig.termsOfUseUrl),
          ),
        ],
      ),
    );
  }
}
