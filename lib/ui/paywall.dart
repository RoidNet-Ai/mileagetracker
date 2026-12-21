import 'package:material_ui/material_ui.dart';
import 'package:purchases_flutter/purchases_flutter.dart' show Package;

import '../core/billing.dart';
import '../core/l10n/strings.dart';
import '../core/theme/app_theme.dart';
import 'motion.dart';

/// The one thing this app sells, shown only when it is worth something to the
/// person reading it. No countdown, no dark pattern: the free plan is named
/// first and keeps everything the tax record needs.
/// First paywall; closing it without buying immediately shows the real
/// discount offer, and closing that goes back to the app.
Future<void> openPaywall(BuildContext context) async {
  final bought = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const PaywallSheet(),
  );
  if (bought == true || !context.mounted || Billing.isPro.value) return;
  await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const PaywallSheet(offer: true),
  );
}

class PaywallSheet extends StatefulWidget {
  const PaywallSheet({super.key, this.offer = false});

  /// True for the discount sheet shown after the first paywall closes.
  final bool offer;

  @override
  State<PaywallSheet> createState() => _PaywallSheetState();
}

class _PaywallSheetState extends State<PaywallSheet> {
  List<Package> _packages = const [];
  bool _busy = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final packages = await Billing.packages();
    if (!mounted) return;
    setState(() => _packages = packages);
  }

  Future<void> _buy(Package package) async {
    setState(() {
      _busy = true;
      _failed = false;
    });
    final ok = await Billing.purchase(package);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failed = !ok;
    });
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  Future<void> _restore() async {
    setState(() {
      _busy = true;
      _failed = false;
    });
    final ok = await Billing.restore();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failed = !ok;
    });
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final p = AppPalette.of(context);
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: BoxDecoration(
          color: p.paper,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(s.t(widget.offer ? 'unlockOfferTitle' : 'unlockTitle'),
                  style: theme.textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(s.t(widget.offer ? 'unlockOfferBody' : 'unlockBody'),
                  style: theme.textTheme.bodyMedium),
              const SizedBox(height: 16),
              for (final key in const [
                'unlockNoAds',
                'unlockVehicles',
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Icon(Icons.check_circle, size: 20, color: p.earned),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(s.t(key), style: theme.textTheme.bodyLarge),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 12),
              if (_packages.isEmpty)
                Text(
                  s.t('unlockUnavailable'),
                  style: theme.textTheme.bodySmall,
                )
              else
                for (final package in _packages.where((p) =>
                    p.storeProduct.identifier.contains('offer') ==
                    widget.offer))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Pressable(
                      child: SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _busy ? null : () => _buy(package),
                          child: Text(
                            '${s.t('unlockBuy')}  ·  ${package.storeProduct.priceString}',
                          ),
                        ),
                      ),
                    ),
                  ),
              if (_failed) ...[
                const SizedBox(height: 4),
                Text(
                  s.t('unlockFailed'),
                  style: theme.textTheme.bodySmall?.copyWith(color: p.amber),
                ),
              ],
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: _busy ? null : _restore,
                  child: Text(s.t('unlockRestore')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
