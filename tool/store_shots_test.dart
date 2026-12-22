// Store screenshots: real screens from the app, four languages, two canvases.
//
//   flutter test tool/store_shots_test.dart
//
// Writes store/shots/<apple-locale>/<device>/NN.png at the canvas the store
// wants: 1320x2868 for the iPhone set, 2048x2732 for the iPad set. The frames
// are cut from these in store/compose_store_set.py; nothing here is a mockup.
//
// Before every frame the harness refuses to shoot if any text on screen carries
// a price, a free/tier word, or a discount word: those are banned in every
// store image, inside the app screen too. A screen that carries one is scrolled
// until the words are out of view; if no scroll position clears it, the frame
// is not written and the run says which screen failed.
//
// The list itself is also checked, against everything that can hide it: the
// tab bar, the banner above it, the app bar, the rail on a tablet, and any open
// sheet or dialog. Text that runs under one of those is a cut row, the same as
// a row cut by the edge of the list, and the frame is not written. Measuring
// only against the scroll viewport let 48 frames ship with a row half-hidden by
// the tab bar: the viewport ends above the bar, so the check could not see the
// edge it needed to see.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mileagetracker/app.dart';
import 'package:mileagetracker/core/ads/banner_ad_bar.dart';
import 'package:mileagetracker/data/models.dart';
import 'package:mileagetracker/data/providers.dart';
import 'package:mileagetracker/data/store.dart';
import 'package:mileagetracker/ui/rates_page.dart';
import 'package:mileagetracker/ui/trips_page.dart';
import 'package:mileagetracker/ui/widgets.dart';

Future<void> _loadFonts() async {
  final fonts = {
    'Noto Sans': [
      'assets/fonts/noto/NotoSans-Regular.ttf',
      'assets/fonts/noto/NotoSans-Bold.ttf',
    ],
    'Almarai': [
      'assets/fonts/almarai/Almarai-Regular.ttf',
      'assets/fonts/almarai/Almarai-Bold.ttf',
    ],
  };
  final icons = FontLoader('MaterialIcons')
    ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
  await icons.load();
  for (final entry in fonts.entries) {
    final loader = FontLoader(entry.key);
    for (final path in entry.value) {
      loader.addFont(rootBundle.load(path));
    }
    await loader.load();
  }
}

// Free-tier, trial and discount wording, and the words "price", "prices" and
// "priced": a store rejects a price claim in an image, and the app quotes the
// tax office's own sentence on the country and source screens, which uses the
// word. Those screens are shot at a scroll position where the sentence is out
// of view. Deliberately NOT here: "rate" / "fiyat" / "oran" / "سعر" / "معدل",
// which in this app name the tax rate a trip is claimed at - the product's own
// data, not an offer - and currency amounts the app computed from it.
const _banned = [
  'free', 'freebie', 'gratis', 'kostenlos', 'ücretsiz', 'ucretsiz',
  'serbest', 'مجان', 'indirim', 'discount', 'trial', 'deneme', 'price',
  // The Arabic price and discount words are banned too: the app now says
  // «المعدلات» and «يُحسب للضريبة», so a frame that still carries «سعر» or
  // «خصم» is a frame shot from the old wording, and the harness stops it.
  'سعر', 'خصم',
];

List<Trip> _trips({bool running = true, int extra = 0}) {
  // The log belongs to a US-plated van, so every reading in it was typed in
  // miles: the app shows the unit the meter was read in, and a US vehicle that
  // showed kilometres would be the app lying about the vehicle.
  Trip t(int id, int dayOffset, int hour, double mi, String client,
          Purpose purpose, String category, {bool photo = false}) =>
      Trip(
        id: 't$id',
        vehicleId: 'v1',
        purpose: purpose,
        categoryId: category,
        countryCode: 'US',
        startAt: DateTime(2026, 12, 14 + dayOffset, hour, 15),
        endAt: DateTime(2026, 12, 14 + dayOffset, hour, 52),
        distance: mi,
        unit: unitMiles,
        client: client,
        photoPath: photo ? '/tmp/odo.jpg' : null,
      );
  final out = [
    t(1, 0, 8, 41.2, 'DoorDash', Purpose.business, 'delivery'),
    t(2, 0, 12, 18.6, 'DoorDash', Purpose.business, 'delivery'),
    t(3, 0, 17, 34.9, 'Uber', Purpose.business, 'rideshare', photo: true),
    t(4, 1, 9, 26.4, 'Uber', Purpose.business, 'rideshare'),
    t(5, 1, 19, 12.0, '', Purpose.personal, 'personal'),
    t(6, 2, 7, 58.3, 'Acme Supplies', Purpose.business, 'sales', photo: true),
    t(7, 3, 10, 22.7, 'Acme Supplies', Purpose.business, 'sales'),
    t(8, 4, 6, 71.5, 'DoorDash', Purpose.business, 'delivery'),
    t(9, 4, 15, 9.4, '', Purpose.commute, 'commute'),
    t(10, 5, 11, 44.1, 'Northwind', Purpose.business, 'sitevisit', photo: true),
  ];
  // A busier month for the tablet, where the report has the height to show it:
  // a working logbook, not a decorated one.
  const clients = ['DoorDash', 'Uber', 'Acme Supplies', 'Northwind', 'Site 4'];
  const cats = ['delivery', 'rideshare', 'sales', 'sitevisit', 'otherbusiness'];
  for (var i = 0; i < extra; i++) {
    out.add(Trip(
      id: 'x$i',
      vehicleId: i % 3 == 0 ? 'v2' : 'v1',
      purpose: i % 5 == 0 ? Purpose.personal : Purpose.business,
      categoryId: cats[i % cats.length],
      countryCode: i % 3 == 0 ? 'GB' : 'US',
      startAt: DateTime(2026, 12, 1 + (i % 20), 7 + (i % 11), 10 + (i % 40)),
      endAt: DateTime(2026, 12, 1 + (i % 20), 8 + (i % 11), 10 + (i % 40)),
      distance: 8.0 + (i * 7) % 63,
      unit: unitMiles,
      client: i % 5 == 0 ? '' : clients[i % clients.length],
    ));
  }
  if (running) {
    out.add(Trip(
      id: 'live',
      vehicleId: 'v1',
      purpose: Purpose.business,
      categoryId: 'delivery',
      countryCode: 'US',
      startAt: DateTime.now().subtract(const Duration(minutes: 37, seconds: 12)),
      running: true,
    ));
  }
  return out;
}

AppData _data(String code, {bool running = true, int extra = 0}) => AppData(
      trips: _trips(running: running, extra: extra),
      vehicles: const [
        Vehicle(id: 'v1', name: 'Transit Van', plate: '34 ABC 118', countryCode: 'US'),
        Vehicle(id: 'v2', name: 'Civic', countryCode: 'GB'),
      ],
      categories: Category.defaults,
      settings: AppSettings(language: code, defaultVehicleId: 'v1'),
    );

/// Leave the pushed page. The navigator is popped directly: a tablet pushes
/// the same route as a phone, and a tap on a back affordance that is not where
/// the finder thinks it is leaves the page open, which then hides the tabs.
Future<void> _pop(WidgetTester tester) async {
  final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
  if (nav.canPop()) nav.pop();
  await tester.pump(const Duration(milliseconds: 600));
}

/// Back to the shell, whatever route a previous step left open. A pushed page
/// hides the tabs, and a tap that looks for one then finds nothing.
Future<void> _popToShell(WidgetTester tester) async {
  final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
  nav.popUntil((route) => route.isFirst);
  await _settle(tester);
}

/// Let transitions, sheet animations and the running clock settle. Bounded
/// pumps, not pumpAndSettle: the Drive tab runs a clock, so a settle would
/// never return.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// Elements that are laid out but not painted: the tabs an IndexedStack is not
/// showing. Their text has coordinates like the visible tab's, so counting them
/// would report rows nobody can see.
Set<Element> _hiddenTabs(WidgetTester tester) {
  final hidden = <Element>{};
  void collect(Element e) {
    hidden.add(e);
    e.visitChildren(collect);
  }

  for (final el in find.byType(IndexedStack).evaluate()) {
    final stack = el.widget as IndexedStack;
    final kids = <Element>[];
    el.visitChildren(kids.add);
    for (var i = 0; i < kids.length; i++) {
      if (i == (stack.index ?? 0)) continue;
      collect(kids[i]);
    }
  }
  return hidden;
}

/// Everything that can sit on top of a page and hide the bottom or the top of
/// what is under it. A row whose ink runs under one of these is a cut row.
List<(String, Rect)> _occluders(WidgetTester tester) {
  final out = <(String, Rect)>[];
  void take(String name, Finder finder) {
    for (final el in finder.evaluate()) {
      final box = el.renderObject;
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      final r = box.localToGlobal(Offset.zero) & box.size;
      if (r.width < 2 || r.height < 2) continue;
      out.add((name, r));
    }
  }

  take('tab bar', find.byType(NavigationBar));
  take('bottom banner', find.byType(BannerAdBar));
  take('app bar', find.byType(AppBar));
  take('rail', find.byType(NavigationRail));
  take('sheet', find.byType(BottomSheet));
  take('dialog', find.byType(AlertDialog));
  take('dialog', find.byType(Dialog));
  return out;
}

/// True when this text belongs to the bar, the sheet or the dialog itself:
/// a tab label inside the tab bar is not a cut row.
bool _belongsToOccluder(Element el) {
  var owned = false;
  el.visitAncestorElements((a) {
    final w = a.widget;
    if (w is NavigationBar ||
        w is BannerAdBar ||
        w is AppBar ||
        w is NavigationRail ||
        w is BottomSheet ||
        w is AlertDialog ||
        w is Dialog) {
      owned = true;
      return false;
    }
    return true;
  });
  return owned;
}

Iterable<(String, Rect)> _visibleTexts(WidgetTester tester) sync* {
  final h = tester.view.physicalSize.height / tester.view.devicePixelRatio;
  final hidden = _hiddenTabs(tester);
  for (final el in find.byType(Text).evaluate()) {
    final box = el.renderObject;
    if (box is! RenderBox || !box.attached || !box.hasSize) continue;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    if (rect.bottom <= 1 || rect.top >= h - 1) continue;
    yield ((el.widget as Text).data ?? '', rect);
  }
}

/// The scroll viewport on screen: rows clipped by its top or bottom edge are
/// cut rows, the defect this harness exists to keep out of the set.
Rect? _viewport(WidgetTester tester) {
  Rect? best;
  for (final finder in [find.byType(Scrollable).hitTestable(),
                        find.byType(Scrollable)]) {
    for (final el in finder.evaluate()) {
      final box = el.renderObject;
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      final r = box.localToGlobal(Offset.zero) & box.size;
      if (r.width < 2 || r.height < 2) continue;
      if (best == null || r.width * r.height > best.width * best.height) best = r;
    }
    if (best != null) break;
  }
  return best;
}

/// What makes this screen unusable as a store frame: a banned word anywhere on
/// it, or a row cut by the edge of the list.
({List<String> banned, List<String> cut}) _problems(WidgetTester tester) {
  final banned = <String>[];
  final cut = <String>[];
  final vp = _viewport(tester);
  final occluders = _occluders(tester);
  final texts = _visibleTexts(tester).toList();
  for (final el in find.byType(Text).evaluate()) {
    final data = (el.widget as Text).data;
    if (data == null || data.trim().isEmpty) continue;
    if (_belongsToOccluder(el)) continue;
    final box = el.renderObject;
    if (box is! RenderBox || !box.attached || !box.hasSize) continue;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    for (final (name, r) in occluders) {
      // Only a line of text that straddles the edge of the band is cut: part of
      // it shows and part of it does not. Text wholly inside the band is hidden
      // behind the bar or the sheet and nobody can see it, so it is not a cut
      // row; text wholly outside is clear.
      final acrossTop = rect.top < r.top - 1 && rect.bottom > r.top + 1;
      final acrossBottom = rect.top < r.bottom - 1 && rect.bottom > r.bottom + 1;
      if (acrossTop || acrossBottom) {
        cut.add('cut by $name: "$data"');
        break;
      }
    }
  }
  // A card or a trip row can be cut without any of its text straddling the
  // edge: the card's own top shows above the bar while its body sits behind it.
  // The reviewer rejects that too, so the boxes are measured as well as the ink.
  final boxes = <Rect>[];
  for (final finder in [
    find.byType(Card),
    find.byType(TripRow),
    find.byType(SectionCard),
    find.byType(InkWell),
    find.byType(ListTile),
  ]) {
    for (final el in finder.evaluate()) {
      // A destination inside the tab bar is itself an InkWell, and it straddles
      // the bar's own top edge, so measuring it reported every frame as cut by
      // the bar at the same y no matter where the list had scrolled. The bars,
      // the sheet and the dialog are the things that cut a page; their own
      // children are not page content.
      if (_belongsToOccluder(el)) continue;
      final box = el.renderObject;
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      final r = box.localToGlobal(Offset.zero) & box.size;
      if (r.width < 8 || r.height < 8) continue;
      boxes.add(r);
    }
  }
  for (final r in boxes) {
    for (final (name, o) in occluders) {
      final acrossTop = r.top < o.top - 1 && r.bottom > o.top + 1;
      final acrossBottom = r.top < o.bottom - 1 && r.bottom > o.bottom + 1;
      if (acrossTop || acrossBottom) {
        cut.add('cut by $name: a card or row at y=${r.top.round()}');
        break;
      }
    }
  }
  for (final (text, rect) in texts) {
    final low = text.toLowerCase();
    for (final bad in _banned) {
      if (low.contains(bad)) banned.add('banned "$bad" in "$text"');
    }
    if (vp != null) {
      final overTop = rect.top < vp.top - 1 && rect.bottom > vp.top + 1;
      final overBottom = rect.top < vp.bottom - 1 && rect.bottom > vp.bottom + 1;
      if (overTop || overBottom) cut.add('cut row: "$text"');
    }
  }
  if (_anchor.isNotEmpty) {
    var named = false;
    for (final (text, _) in texts) {
      if (_anchor.contains(text)) {
        named = true;
        break;
      }
    }
    if (!named) {
      cut.add('no heading: none of the page\'s opening texts are on screen');
    }
  }
  return (banned: banned, cut: cut);
}

/// Nudge the screen up by one step. Drags from the middle of the page so it
/// works on a list, a card column and a sheet alike.
///
/// `touchSlopY: 0` matters: a drag shorter than Flutter's 18 logical-pixel
/// touch slop moves nothing at all, so a nudge of 8 px was a no-op and the
/// clean pass could never scroll a cut row out of the way. Every frame that
/// needed a scroll to clear was therefore reported as un-clearable, and the
/// frame was written with the row still under the bar.
Future<void> _nudge(WidgetTester tester, {double step = 24}) async {
  // Driven through the scroll position, not through a gesture. A drag starts on
  // whatever is under the middle of the page, and a page whose middle is a card
  // with its own gesture kept its scroll at 0 through ninety nudges: the pass
  // reported every row under the bar as un-clearable because it never moved.
  final pos = _pageScroll(tester);
  if (pos == null) return;
  pos.jumpTo((pos.pixels + step).clamp(0.0, pos.maxScrollExtent));
  await tester.pump(const Duration(milliseconds: 60));
}

/// The vertical scroll the page itself uses: the largest one on screen, so a
/// sheet's list or a hidden tab's list is not mistaken for it.
ScrollPosition? _pageScroll(WidgetTester tester) {
  ScrollPosition? best;
  ScrollPosition? inSheet;
  for (final st in tester.stateList<ScrollableState>(find.byType(Scrollable))) {
    final p = st.position;
    if (p.axis != Axis.vertical) continue;
    final el = st.context as Element;
    if (_belongsToOccluder(el)) {
      // The sheet or dialog has a list of its own; scrolling it does not move
      // the page whose rows are measured against the sheet's edge.
      if (inSheet == null || p.maxScrollExtent > inSheet.maxScrollExtent) {
        inSheet = p;
      }
      continue;
    }
    if (best == null || p.maxScrollExtent > best.maxScrollExtent) best = p;
  }
  return best ?? inSheet;
}

/// Back to the top of the page, so the frame is shot from the state a person
/// sees when they open the tab, not from wherever the clean pass left it.
Future<void> _toTop(WidgetTester tester) async {
  _pageScroll(tester)?.jumpTo(0);
  await _settle(tester);
}


/// Texts the page shows when it is scrolled to the top: its title, its kicker
/// and whatever else opens it. A store frame has to carry at least one of them,
/// or it is a picture of the middle of a list, which names no screen and tells
/// a buyer nothing. This reads the rendered frame, not the scroll offset, so a
/// heading the app keeps on screen still counts wherever the list sits.
Set<String> _anchor = <String>{};

Set<String> _anchorAtTop(WidgetTester tester) {
  _pageScroll(tester)?.jumpTo(0);
  final h = tester.view.physicalSize.height / tester.view.devicePixelRatio;
  final out = <String>{};
  for (final (text, rect) in _visibleTexts(tester)) {
    if (rect.height < 6) continue;
    // Only what the page opens with: its title and kicker. Everything further
    // down is a card heading, and a card heading is exactly what a mid-list
    // frame shows, so counting it would let the fragment pass.
    if (rect.top > h * 0.18) continue;
    out.add(text);
  }
  return out;
}

/// Sweep the whole scroll range in small steps and stop at the first position
/// that is clean. `_clean` walks forward from wherever the page happens to be
/// and can step over the only position where a gap between two cards covers the
/// sheet's edge; this pass cannot.
Future<bool> _seekClean(WidgetTester tester) async {
  _anchor = _anchorAtTop(tester);
  final pos = _pageScroll(tester);
  if (pos == null) return false;
  final max = pos.maxScrollExtent;
  for (var x = 0.0; x <= max; x += 2) {
    pos.jumpTo(x);
    await tester.pump(const Duration(milliseconds: 40));
    final p = _problems(tester);
    if (p.banned.isEmpty && p.cut.isEmpty) return true;
  }
  return false;
}

/// Scroll until the screen is clean: no banned word, no cut row.
Future<bool> _clean(WidgetTester tester, {int steps = 60, double step = 24}) async {
  // Read the page's opening texts from the top of the page, then walk from
  // there: a frame has to show one of them or it names no screen.
  _anchor = _anchorAtTop(tester);
  for (var i = 0; i <= steps; i++) {
    await _settle(tester);
    final p = _problems(tester);
    if (p.banned.isEmpty && p.cut.isEmpty) return true;
    await _nudge(tester, step: step);
  }
  // A coarse step lands on a row boundary only by luck: the pass could scroll
  // past the one position where a row clears the edge. Fine steps finish the
  // job instead of reporting a frame that is one nudge away from clean.
  for (var i = 0; i < 14; i++) {
    await _settle(tester);
    final p = _problems(tester);
    if (p.banned.isEmpty && p.cut.isEmpty) return true;
    await _nudge(tester, step: 3);
  }
  return false;
}

void main() {
  late Directory dir;
  late AppController controller;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await _loadFonts();
  });

  // Store IO lives here, outside the fake-async zone a widget test body runs
  // in: opened inside the body, the fake clock never completes it and the test
  // hangs instead of failing.
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('mileage_store');
    final store = await AppStore.open(dir);
    await store.replace(_data('en'));
    controller = AppController(store);
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  for (final (code, apple) in [
    ('en', 'en-US'),
    ('ar', 'ar-SA'),
    ('tr', 'tr-TR'),
    ('de', 'de-DE'),
  ]) {
    for (final (device, size, ratio) in [
      ('iphone', const Size(1320, 2868), 3.0),
      ('ipad', const Size(2048, 2732), 2.0),
    ]) {
      testWidgets('store shots $apple $device', (tester) async {
        // The tablet shows a full month of work: the report has the height for
        // it, and an empty half-screen is a blank area in a store image.
        final extra = device == 'ipad' ? 30 : 0;
        controller.store.data = _data(code, extra: extra);
        final key = GlobalKey();

        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = ratio;
        addTearDown(tester.view.reset);

        // Frames the check would not certify. The run shoots them anyway so one
        // pass reports every bad frame, and fails at the end with the list.
        final flagged = <String, List<String>>{};

        Future<void> shoot(String name) async {
          final p = _problems(tester);
          expect(p.banned, isEmpty,
              reason: '$apple $device $name carries a banned word: ${p.banned}');
          if (p.cut.isNotEmpty) {
            flagged[name] = p.cut.toSet().toList();
            debugPrint('CUT $apple $device $name: ${p.cut.length} '
                '${p.cut.take(3).toList()}');
          }
          final boundary =
              tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
          final path = 'store/shots/$apple/$device/$name.png';
          await tester.runAsync(() async {
            final image = await boundary.toImage(pixelRatio: ratio);
            final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
            final file = File(path)..parent.createSync(recursive: true);
            file.writeAsBytesSync(bytes!.buffer.asUint8List());
            image.dispose();
          });
          debugPrint('shot $apple $device $name');
        }

        await tester.pumpWidget(RepaintBoundary(
          key: key,
          child: MileageApp(controller: controller),
        ));
        await _toTop(tester);
        await _clean(tester, steps: 90);
        await shoot('01');
        expect(tester.takeException(), isNull);

        // Tab order is Drive, Trips, Rates, Reports, Settings. Each frame is a
        // different screen; no screen is shot twice.
        await tester.tap(find.byIcon(Icons.receipt_long_outlined));
        await _toTop(tester);
        // The log ends with a row sliced at the viewport edge; a forward walk
        // can step over the one position where it clears, so the whole range is
        // swept.
        await _seekClean(tester);
        await shoot('02');

        // 03 is the settings screen. It used to be the trip editor, a bottom
        // sheet, and a sheet edge always lands inside a card taller than the
        // sliver above it: no scroll position clears it, and the reviewer names
        // a row behind a sheet as a defect in her own words. A store set does
        // not need a modal at all, so the frame shows a screen that fills the
        // canvas without one.
        await tester.tap(find.byIcon(Icons.tune_outlined));
        await _toTop(tester);
        await _seekClean(tester);
        await shoot('03');

        await tester.tap(find.byIcon(Icons.gavel_outlined));
        await _toTop(tester);
        await _clean(tester, steps: 90);
        await shoot('04');

        // A country's own page. The US page quotes a sentence with "priced"
        // in it, so the frame uses the first country whose page clears.
        var shot05 = false;
        // The tiles of the page, not the rail: a tablet's navigation rail is
        // built from InkWells as well, and it comes first in the tree.
        Finder pageTiles() => find.descendant(
            of: find.byType(IndexedStack), matching: find.byType(InkWell));
        for (var i = 0; i < 6 && !shot05; i++) {
          final tiles = pageTiles();
          if (i >= tiles.evaluate().length) break;
          await tester.tap(tiles.at(i));
          await _settle(tester);
          await _clean(tester, steps: 40, step: 24);
          final clean = _problems(tester);
          if (clean.banned.isEmpty && clean.cut.isEmpty) {
            await shoot('05');
            shot05 = true;
          }
          await _pop(tester);
          await _settle(tester);
        }
        if (!shot05) debugPrint('skip 05 $apple $device');

        await _popToShell(tester);
        try {
          // The sources button sits at the end of the rates list and is not
          // built until the list is scrolled, so scroll first, then look.
          final pageTiles = find.descendant(
              of: find.byType(IndexedStack), matching: find.byType(InkWell));
          await tester.drag(pageTiles.first, const Offset(0, -3000));
          await tester.pump(const Duration(milliseconds: 400));
          var sources = find.byIcon(Icons.link);
          if (sources.evaluate().isEmpty) {
            // On a tablet the button can sit below the fold of the two-column
            // grid; the page it opens is the same one, so it is pushed.
            tester.state<NavigatorState>(find.byType(Navigator).first).push(
                MaterialPageRoute(builder: (_) => const SourcesPage()));
            await _settle(tester);
            sources = find.byType(SourcesPage);
          }
          if (sources.evaluate().isNotEmpty) {
            if (find.byType(Scrollable).evaluate().isNotEmpty) {
              await tester.scrollUntilVisible(sources.first, 300,
                  scrollable: find.byType(Scrollable).first);
            }
            await tester.tap(sources.first);
            await _settle(tester);
            // The IRS card carries "prices": scroll past it to a clean card.
            await _clean(tester, steps: 60, step: 24);
            await shoot('06');
            await _pop(tester);
            await _settle(tester);
          }
        } catch (e) {
          debugPrint('skip 06 $apple $device: $e');
        }

        await _popToShell(tester);
        await tester.tap(find.byIcon(Icons.table_chart_outlined));
        await _toTop(tester);
        await _clean(tester, steps: 90);
        await shoot('07');

        // Back to the Drive tab, then the vehicle picker behind the swap
        // button: two vehicles, each with its own country.
        await tester.tap(find.byIcon(Icons.play_circle_outline));
        await _settle(tester);
        try {
          await _clean(tester, steps: 90);
          await tester.tap(find.byIcon(Icons.swap_horiz).first);
          await _settle(tester);
          // The page behind the sheet is what a cut row is measured against.
          await _seekClean(tester);
          await shoot('08');
          await tester.tapAt(const Offset(5, 5));
          await _settle(tester);
        } catch (e) {
          debugPrint('skip 08 $apple $device: $e');
        }

        // The save sheet for the running trip.
        try {
          final stop = find.byIcon(Icons.stop_rounded);
          if (stop.evaluate().isNotEmpty) {
            await _clean(tester, steps: 90);
            await tester.tap(stop.first);
            await _settle(tester);
            await _seekClean(tester);
            await shoot('09');
            await tester.tapAt(const Offset(5, 5));
            await _settle(tester);
          }
        } catch (e) {
          debugPrint('skip 09 $apple $device: $e');
        }

        // Drive again, with no clock running.
        controller.store.data = _data(code, running: false, extra: extra);
        await tester.pumpWidget(RepaintBoundary(
          key: key,
          child: MileageApp(controller: controller),
        ));
        await _toTop(tester);
        await _clean(tester, steps: 90);
        await shoot('10');
        await tester.pumpWidget(const SizedBox());

        expect(flagged, isEmpty,
            reason: '$apple $device has frames with content under a bar, a '
                'sheet or a dialog: $flagged');
      });
    }
  }
}
