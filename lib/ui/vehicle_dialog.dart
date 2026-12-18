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
) async {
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
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration:
                    InputDecoration(labelText: s.t('openingOdometer')),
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
              final label =
                  name.text.trim().isEmpty ? s.t('vehicle') : name.text.trim();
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
