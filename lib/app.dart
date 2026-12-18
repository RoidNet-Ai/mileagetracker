import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalMaterialLocalizations, GlobalCupertinoLocalizations;
import 'package:material_ui/material_ui.dart';

import 'core/config/app_config.dart';
import 'core/l10n/strings.dart';
import 'core/theme/app_theme.dart';
import 'data/providers.dart';
import 'ui/home_page.dart';
import 'ui/rates_page.dart';
import 'ui/reports_page.dart';
import 'ui/settings_page.dart';
import 'ui/trips_page.dart';

class MileageApp extends StatefulWidget {
  const MileageApp({super.key, required this.controller});
  final AppController controller;

  @override
  State<MileageApp> createState() => _MileageAppState();
}

class _MileageAppState extends State<MileageApp>
    with WidgetsBindingObserver {
  bool _resumed = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Nothing animates while the app is in the background: the tickers are
    // switched off, not merely unseen.
    final resumed = state == AppLifecycleState.resumed;
    if (resumed != _resumed) setState(() => _resumed = resumed);
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final language = controller.settings.language;
    return AppScope(
      controller: controller,
      child: AnimatedBuilder(
        animation: controller,
        builder: (context, _) {
          final chosen = language == 'system' ? null : Locale(language);
          return TickerMode(
            enabled: _resumed,
            child: MaterialApp(
            title: AppConfig.appNameEn,
            debugShowCheckedModeBanner: false,
            theme: AppTheme.build(Brightness.light, arabic: language == 'ar'),
            darkTheme: AppTheme.build(Brightness.dark, arabic: language == 'ar'),
            locale: chosen,
            supportedLocales: Strings.supported.map(Locale.new).toList(),
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
            ],
            home: const RootShell(),
          ),
          );
        },
      ),
    );
  }
}

class RootShell extends StatefulWidget {
  const RootShell({super.key});

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final pages = const [
      HomePage(),
      TripsPage(),
      RatesPage(),
      ReportsPage(),
      SettingsPage(),
    ];
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: IndexedStack(index: _index, children: pages),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.play_circle_outline),
            selectedIcon: const Icon(Icons.play_circle),
            label: s.t('tabDrive'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.receipt_long_outlined),
            selectedIcon: const Icon(Icons.receipt_long),
            label: s.t('tabTrips'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.gavel_outlined),
            selectedIcon: const Icon(Icons.gavel),
            label: s.t('tabRates'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.table_chart_outlined),
            selectedIcon: const Icon(Icons.table_chart),
            label: s.t('tabReports'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.tune_outlined),
            selectedIcon: const Icon(Icons.tune),
            label: s.t('tabSettings'),
          ),
        ],
      ),
    );
  }
}
