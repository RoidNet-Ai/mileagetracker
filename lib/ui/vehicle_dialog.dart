import 'package:material_ui/material_ui.dart';

import '../core/l10n/strings.dart';
import '../data/models.dart';
import '../data/providers.dart';
import '../rates/rate_data.dart';

/// The one place a vehicle is created, so the empty Drive tab and the settings
/// card open the same form. A first launch has no vehicle, and the screen that
/// says so has to be able to fix it.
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
    final label = _name.text.trim().isEmpty ? s.t('vehicle') : _name.text.trim();
    await widget.controller.addVehicle(Vehicle(
      id: '${DateTime.now().microsecondsSinceEpoch}',
      name: label,
      plate: _plate.text.trim(),
      countryCode: _country,
      unitMiles: countryByCode(_country).unit == RateUnit.mile,
      openingOdometer: double.tryParse(_odo.text.replaceAll(',', '.')) ?? 0,
    ));
    if (mounted) Navigator.of(context).pop();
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
