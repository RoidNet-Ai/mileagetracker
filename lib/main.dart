import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/ads/ads_init.dart';
import 'core/ads/fullscreen_ads.dart';
import 'core/billing.dart';
import 'data/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = await AppController.load();
  final prefs = await SharedPreferences.getInstance();
  runApp(MileageApp(
    controller: controller,
    showIntro: !(prefs.getBool('intro_seen') ?? false),
  ));

  // Neither of these may delay the first frame: the log opens offline, with
  // no account, and works whether or not consent or the store answers.
  unawaited(Billing.start());
  unawaited(AdsInit.start().then((_) => FullscreenAds.preload()));
}
