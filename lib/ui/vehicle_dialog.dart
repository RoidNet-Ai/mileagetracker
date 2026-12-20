import 'package:material_ui/material_ui.dart';

import '../core/billing.dart';
import '../core/l10n/digits.dart';
import '../core/l10n/strings.dart';
import '../data/models.dart';
import '../data/providers.dart';
import '../rates/rate_data.dart';
import 'paywall.dart';

/// The one place a vehicle is created, so the empty Drive tab, the vehicle
/// picker and the settings card open the same form. A first launch has no
/// vehicle, and the screen that says so has to be able to fix it.
///
/// The form always opens. A second vehicle is what the unlock buys, and that
/// is decided when the form is saved, not when the button is pressed: a button
/// whose only visible effect is a sheet that cannot sell anything is a button
/// that does nothing, which is exactly what was reported.
Future<void> showAddVehicleDialog(
  BuildContext context,
  AppController c,
  Strings s,
) =>
    showDialog<void>(
      context: context,
      builder: (_) => _AddVehicleDialog(controller: c, s: s),
    );

class _AddVehicleDialog extends StatefulWidget {
  const _AddVehicleDialog({required this.controller, required this.s});

  final AppController controller;
  final Strings s;

  @override
  State<_AddVehicleDialog> createState() => _AddVehicleDialogState();
}

class _AddVehicleDialogState extends State<_AddVehicleDialog> {
  // The controllers belong to this widget, not to the function that opened it:
  // they are disposed when the dialog is really gone, not the moment the save
  // future returns, while the closing animation still builds the fields.
  final _name = TextEditingController();
  final _plate = TextEditingController();
  final _odo = TextEditingController();
  String _country = 'US';

  @override
  void dispose() {
    _name.dispose();
    _plate.dispose();
    _odo.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final s = widget.s;
    final atFreeLimit =
        widget.controller.vehicles.length >= Billing.freeVehicles;
    if (atFreeLimit && Billing.gating && await _unlockIsOnSale()) {
      if (!mounted) return;
      // The form stays open behind the sheet, so nothing typed is lost and a
      // buyer comes back to a filled form rather than to an empty one.
      await openPaywall(context);
      return;
    }
    final label = _name.text.trim().isEmpty ? s.t('vehicle') : _name.text.trim();
    await widget.controller.addVehicle(Vehicle(
      id: '${DateTime.now().microsecondsSinceEpoch}',
      name: label,
      plate: _plate.text.trim(),
      countryCode: _country,
      unitMiles: countryByCode(_country).unit == RateUnit.mile,
      // A reading typed on an Arabic keyboard is the reading that is stored.
      openingOdometer: parseDecimal(_odo.text) ?? 0,
    ));
    if (mounted) Navigator.of(context).pop();
  }

  /// Whether the unlock can actually be bought in this build. A build with no
  /// store connection cannot sell it, and a limit that cannot be lifted is not
  /// a limit: it is a dead button. Where nothing is for sale the vehicle is
  /// simply created.
  Future<bool> _unlockIsOnSale() async {
    try {
      return (await Billing.packages()).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    return AlertDialog(
      title: Text(s.t('newVehicle')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              decoration: InputDecoration(labelText: s.t('vehicleName')),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _plate,
              decoration: InputDecoration(labelText: s.t('plate')),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _country,
              decoration: InputDecoration(labelText: s.t('country')),
              items: [
                for (final c in allCountries)
                  DropdownMenuItem(value: c.code, child: Text(s.t(c.nameKey))),
              ],
              onChanged: (v) => setState(() => _country = v ?? _country),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _odo,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: s.t('openingOdometer')),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.t('cancel')),
        ),
        FilledButton(onPressed: _save, child: Text(s.t('save'))),
      ],
    );
  }
}
