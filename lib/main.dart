import 'package:material_ui/material_ui.dart';

void main() => runApp(const Placeholder());

class Placeholder extends StatelessWidget {
  const Placeholder({super.key});
  @override
  Widget build(BuildContext context) => const MaterialApp(
        home: Scaffold(body: Center(child: Text('Mileage Tracker'))),
      );
}
