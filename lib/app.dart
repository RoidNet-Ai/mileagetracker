import 'package:material_ui/material_ui.dart';

import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import 'core/ads/banner_ad_bar.dart';
import 'core/ads/fullscreen_ads.dart';
import 'core/config/app_config.dart';
import 'core/l10n/strings.dart';
import 'core/theme/app_theme.dart';
import 'data/providers.dart';
import 'tracking/auto_tracking.dart';
import 'ui/home_page.dart';
import 'ui/intro.dart';
import 'ui/rates_page.dart';
import 'ui/reports_page.dart';
import 'ui/settings_page.dart';
import 'ui/trips_page.dart';
import 'ui/wide.dart';

class MileageApp extends StatefulWidget {
  const MileageApp({super.key, required this.controller, this.showIntro = false});
  final AppController controller;

  /// True only on the very first run: main reads the flag before the first
  /// frame, so a test or a returning user never sees the intro.
  final bool showIntro;

  @override
  State<MileageApp> createState() => _MileageAppState();
}

class _MileageAppState extends State<MileageApp>
    with WidgetsBindingObserver {
  bool _resumed = true;
  DateTime? _backgroundAt;
  late bool _intro = widget.showIntro;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // A drive recorded while the app was closed is waiting in the phone's own
    // list. It is taken the moment the app opens, before the first frame
    // settles, so the log is never behind the phone.
    unawaited(_absorbDrives());
  }

  /// Moves any drive the phone recorded into the log. Cheap and silent: it
  /// does nothing at all when automatic tracking is off, which is the default.
  Future<void> _absorbDrives() async {
    final controller = widget.controller;
    if (!controller.settings.autoTrackEnabled) return;
    await const DriveIntake().absorb(controller, AutoTracker());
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
    if (!resumed) _backgroundAt ??= DateTime.now();
    if (resumed) {
      unawaited(_absorbDrives());
      final away = _backgroundAt == null
          ? Duration.zero
          : DateTime.now().difference(_backgroundAt!);
      _backgroundAt = null;
      // App-open ad: warm resume only, never cold start.
      FullscreenAds.maybeShowAppOpen(away);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return AppScope(
      controller: controller,
      child: AnimatedBuilder(
        animation: controller,
        builder: (context, _) {
          // Read inside the builder: the language lives on the controller, and
          // a value captured outside it never changes when the setting does,
          // which is what made the switch look like it took a minute.
          final language = controller.settings.language;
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
            // Follow the phone, but never to nothing: a phone whose language
            // the app does not speak lands on the language of its region.
            localeResolutionCallback: Strings.resolve,
            // The plural list also declares the Cupertino delegate, without
            // which every locale but English warns at startup.
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: _intro
                ? IntroPages(
                    onDone: () {
                      setState(() => _intro = false);
                      unawaited(_rememberIntroSeen());
                    },
                  )
                : const RootShell(),
          ),
          );
        },
      ),
    );
  }
}

/// The intro is shown once. The flag is written when it is finished or skipped.
Future<void> _rememberIntroSeen() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool('intro_seen', true);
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
    // A tablet gets a rail: the tabs down the left edge, the page beside
    // them, and the whole width of the screen for the page itself. A phone
    // keeps the bar along the bottom.
    final wide = Wide.of(context);
    if (wide) {
      return Scaffold(
        body: SafeArea(
          bottom: false,
          child: Row(
            children: [
              NavigationRail(
                selectedIndex: _index,
                onDestinationSelected: (i) => setState(() => _index = i),
                labelType: NavigationRailLabelType.all,
                destinations: [
                  NavigationRailDestination(
                    icon: const Icon(Icons.play_circle_outline),
                    selectedIcon: const Icon(Icons.play_circle),
                    label: Text(s.t('tabDrive')),
                  ),
                  NavigationRailDestination(
                    icon: const Icon(Icons.receipt_long_outlined),
                    selectedIcon: const Icon(Icons.receipt_long),
                    label: Text(s.t('tabTrips')),
                  ),
                  NavigationRailDestination(
                    icon: const Icon(Icons.gavel_outlined),
                    selectedIcon: const Icon(Icons.gavel),
                    label: Text(s.t('tabRates')),
                  ),
                  NavigationRailDestination(
                    icon: const Icon(Icons.table_chart_outlined),
                    selectedIcon: const Icon(Icons.table_chart),
                    label: Text(s.t('tabReports')),
                  ),
                  NavigationRailDestination(
                    icon: const Icon(Icons.tune_outlined),
                    selectedIcon: const Icon(Icons.tune),
                    label: Text(s.t('tabSettings')),
                  ),
                ],
              ),
              const VerticalDivider(width: 1),
              Expanded(
                child: Wide.pageColumn(
                  context,
                  child: IndexedStack(index: _index, children: pages),
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: const BannerAdBar(),
      );
    }
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: IndexedStack(index: _index, children: pages),
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Banner fully above the bottom bar; collapses when unfilled.
          const BannerAdBar(),
          NavigationBar(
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
        ],
      ),
    );
  }
}
