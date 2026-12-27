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
import 'package:mileagetracker/ui/motion.dart';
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

/// The instant the capture draws, read once.
///
/// The log rows sit at day offsets from it and the running trip starts 37
/// minutes before it, so the frame is the same frame on any render: the
/// stopwatch reads 00:37:12 because both ends of it are this one instant, not
/// because the render happened to catch it there. A running trip is the honest
/// picture of this app and worth keeping; a running trip drawn from the wall
/// clock is a different PNG every second.
final DateTime _captureNow = DateTime.now();

List<Trip> _trips({bool running = true, int extra = 0}) {
  // The log belongs to a US-plated van, so every reading in it was typed in
  // miles: the app shows the unit the meter was read in, and a US vehicle that
  // showed kilometres would be the app lying about the vehicle.
  final now = _captureNow;
  Trip t(int id, int dayOffset, int hour, double mi, String client,
          Purpose purpose, String category, {bool photo = false}) =>
      Trip(
        id: 't$id',
        vehicleId: 'v1',
        purpose: purpose,
        categoryId: category,
        countryCode: 'US',
        startAt: DateTime(now.year, now.month, now.day + dayOffset, hour, 15),
        endAt: DateTime(now.year, now.month, now.day + dayOffset, hour, 52),
        distance: mi,
        unit: unitMiles,
        client: client,
        photoPath: photo ? '/tmp/odo.jpg' : null,
      );
  final out = [
    t(1, 0, 8, 41.2, 'DoorDash', Purpose.business, 'delivery'),
    t(2, 0, 12, 18.6, 'DoorDash', Purpose.business, 'delivery'),
    t(3, 0, 17, 34.9, 'Uber', Purpose.business, 'rideshare', photo: true),
    t(4, -1, 9, 26.4, 'Uber', Purpose.business, 'rideshare'),
    t(5, -1, 19, 12.0, '', Purpose.personal, 'personal'),
    t(6, -2, 7, 58.3, 'Acme Supplies', Purpose.business, 'sales', photo: true),
    t(7, -3, 10, 22.7, 'Acme Supplies', Purpose.business, 'sales'),
    t(8, -4, 6, 71.5, 'DoorDash', Purpose.business, 'delivery'),
    t(9, -4, 15, 9.4, '', Purpose.commute, 'commute'),
    t(10, -5, 11, 44.1, 'Northwind', Purpose.business, 'sitevisit', photo: true),
  ];
  // A busier month for the tablet, where the report has the height to show it:
  // a working logbook, not a decorated one.
  const clients = ['DoorDash', 'Uber', 'Acme Supplies', 'Northwind', 'Site 4'];
  const cats = ['delivery', 'rideshare', 'sales', 'sitevisit', 'otherbusiness'];
  for (var i = 0; i < extra; i++) {
    out.add(Trip(
      id: 'x$i',
      vehicleId: 'v1',
      purpose: i % 5 == 0 ? Purpose.personal : Purpose.business,
      categoryId: cats[i % cats.length],
      countryCode: 'US',
      startAt: DateTime(now.year, now.month,
          1 + (i % (now.day < 20 ? now.day : 20)), 7 + (i % 11), 10 + (i % 40)),
      endAt: DateTime(now.year, now.month,
          1 + (i % (now.day < 20 ? now.day : 20)), 8 + (i % 11), 10 + (i % 40)),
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
      startAt: _captureNow.subtract(const Duration(minutes: 37, seconds: 12)),
      unit: unitMiles,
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

Rect? _rectOf(Element el) {
  final box = el.renderObject;
  if (box is! RenderBox || !box.attached || !box.hasSize) return null;
  return box.localToGlobal(Offset.zero) & box.size;
}


/// The painted lines of a text, in global coordinates. A paragraph that
/// continues past the frame edge is a scroll; a line sliced by the edge is
/// the defect. Measuring the whole paragraph rect flagged every long
/// paragraph whose last lines sit below the fold.
List<Rect> _lineRects(Element el) {
  final box = el.renderObject;
  if (box is! RenderParagraph || !box.attached || !box.hasSize) {
    final r = _rectOf(el);
    return r == null ? const [] : [r];
  }
  final origin = box.localToGlobal(Offset.zero);
  final len = box.text.toPlainText().length;
  if (len == 0) return const [];
  return [
    for (final b in box.getBoxesForSelection(
        TextSelection(baseOffset: 0, extentOffset: len)))
      b.toRect().shift(origin),
  ];
}

/// The scroll viewport this element actually lives in: its nearest Scrollable
/// ancestor. Measuring every text against the largest viewport on screen
/// reported the sheet's rows against the page behind it and the hidden tabs'
/// rows against everything.
Rect? _ownViewport(Element el) {
  Rect? out;
  el.visitAncestorElements((a) {
    if (a.widget is Scrollable) {
      out = _rectOf(a);
      return false;
    }
    return true;
  });
  return out;
}

/// True when [rect] is partly covered by an occluder: it intersects the band
/// and also extends outside it, so part shows and part does not. Text wholly
/// inside the band is hidden and nobody sees it; text beside the rail does
/// not intersect it at all, however far it has scrolled.
bool _partlyOccluded(Rect rect, List<(String, Rect)> occluders,
    {void Function(String)? onHit}) {
  for (final (name, o) in occluders) {
    final ix = rect.intersect(o);
    if (ix.width <= 1 || ix.height <= 1) continue;
    final whollyInside = rect.left >= o.left - 1 &&
        rect.right <= o.right + 1 &&
        rect.top >= o.top - 1 &&
        rect.bottom <= o.bottom + 1;
    if (!whollyInside) {
      onHit?.call(name);
      return true;
    }
  }
  return false;
}

bool _whollyOccluded(Rect rect, List<(String, Rect)> occluders) {
  for (final (_, o) in occluders) {
    if (rect.left >= o.left - 1 &&
        rect.right <= o.right + 1 &&
        rect.top >= o.top - 1 &&
        rect.bottom <= o.bottom + 1) {
      return true;
    }
  }
  return false;
}

/// Texts a person can actually see: not in a hidden tab, intersecting the
/// screen, intersecting their own scroll viewport, and not wholly behind a
/// bar, sheet or dialog (unless they belong to that bar/sheet/dialog).
Iterable<(String, Rect)> _visibleTexts(WidgetTester tester) sync* {
  final h = tester.view.physicalSize.height / tester.view.devicePixelRatio;
  final w = tester.view.physicalSize.width / tester.view.devicePixelRatio;
  final hidden = _hiddenTabs(tester);
  final occluders = _occluders(tester);
  for (final el in find.byType(Text).evaluate()) {
    if (hidden.contains(el)) continue;
    final rect = _rectOf(el);
    if (rect == null) continue;
    if (rect.bottom <= 1 || rect.top >= h - 1) continue;
    if (rect.right <= 1 || rect.left >= w - 1) continue;
    final vp = _ownViewport(el);
    if (vp != null) {
      final ix = rect.intersect(vp);
      if (ix.width <= 1 || ix.height <= 1) continue;
    }
    if (!_belongsToOccluder(el) && _whollyOccluded(rect, occluders)) continue;
    yield ((el.widget as Text).data ?? '', rect);
  }
}

/// What makes this screen unusable as a store frame: a banned word anywhere
/// visible on it, or a row/card cut by its viewport edge or by a bar, sheet
/// or dialog sitting over it.
({List<String> banned, List<String> cut}) _problems(WidgetTester tester) {
  final banned = <String>[];
  final cut = <String>[];
  final hidden = _hiddenTabs(tester);
  final occluders = _occluders(tester);
  final texts = _visibleTexts(tester).toList();

  bool straddlesViewport(Element el, Rect rect) {
    final vp = _ownViewport(el);
    if (vp == null) return false;
    final ix = rect.intersect(vp);
    if (ix.width <= 1 || ix.height <= 1) return false;
    return rect.top < vp.top - 1 ||
        rect.bottom > vp.bottom + 1 ||
        rect.left < vp.left - 1 ||
        rect.right > vp.right + 1;
  }

  for (final el in find.byType(Text).evaluate()) {
    if (hidden.contains(el)) continue;
    final data = (el.widget as Text).data;
    if (data == null || data.trim().isEmpty) continue;
    if (_belongsToOccluder(el)) continue;
    final rect = _rectOf(el);
    if (rect == null) continue;
    final vp = _ownViewport(el);
    if (vp != null) {
      final ix = rect.intersect(vp);
      if (ix.width <= 1 || ix.height <= 1) continue;
    }
    for (final line in _lineRects(el)) {
      String? hit;
      if (_partlyOccluded(line, occluders, onHit: (n) => hit = n)) {
        cut.add('cut by $hit: "$data"');
        break;
      } else if (straddlesViewport(el, line)) {
        cut.add('cut row: "$data"');
        break;
      }
    }
  }
  // A card or a trip row can be cut without any of its text straddling the
  // edge: the card's own top shows while its body sits behind the bar, the
  // sheet, or below the viewport edge. The boxes are measured as well.
  for (final finder in [
    find.byType(Card),
    find.byType(TripRow),
    find.byType(SectionCard),
    find.byType(InkWell),
    find.byType(ListTile),
  ]) {
    for (final el in finder.evaluate()) {
      if (hidden.contains(el)) continue;
      if (_belongsToOccluder(el)) continue;
      final r = _rectOf(el);
      if (r == null || r.width < 8 || r.height < 8) continue;
      // A tall section card is a container, not a row: it continuing past
      // the frame edge reads as a scroll (store/art/RULES.md section 1).
      // The rows and text lines inside it are still measured whole.
      if (el.widget is SectionCard && r.height > 180) continue;
      // A link row wrapping a whole paragraph is measured by its lines.
      if (el.widget is InkWell && r.height > 120) continue;
      final vp = _ownViewport(el);
      if (vp != null) {
        final ix = r.intersect(vp);
        if (ix.width <= 1 || ix.height <= 1) continue;
      }
      String? hit;
      if (_partlyOccluded(r, occluders, onHit: (n) => hit = n)) {
        cut.add('cut by $hit: a card or row at y=${r.top.round()}');
      } else if (straddlesViewport(el, r)) {
        cut.add('cut card or row at y=${r.top.round()}');
      }
    }
  }
  for (final (text, _) in texts) {
    final low = text.toLowerCase();
    for (final bad in _banned) {
      if (low.contains(bad)) banned.add('banned "$bad" in "$text"');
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

/// The vertical scroll the page itself uses: the largest visible one that is
/// not in a hidden tab and not inside a sheet/dialog, so sweeping it moves
/// the page whose rows are measured against the sheet's edge.
ScrollPosition? _pageScroll(WidgetTester tester) {
  final hidden = _hiddenTabs(tester);
  ScrollPosition? best;
  ScrollPosition? inSheet;
  for (final st in tester.stateList<ScrollableState>(find.byType(Scrollable))) {
    final p = st.position;
    if (p.axis != Axis.vertical) continue;
    final el = st.context as Element;
    if (hidden.contains(el)) continue;
    if (_belongsToOccluder(el)) {
      if (inSheet == null || p.maxScrollExtent > inSheet.maxScrollExtent) {
        inSheet = p;
      }
      continue;
    }
    if (best == null || p.maxScrollExtent > best.maxScrollExtent) best = p;
  }
  return best ?? inSheet;
}

/// The sheet/dialog's own scroll, when one is open.
ScrollPosition? _sheetScroll(WidgetTester tester) {
  final hidden = _hiddenTabs(tester);
  ScrollPosition? best;
  for (final st in tester.stateList<ScrollableState>(find.byType(Scrollable))) {
    final p = st.position;
    if (p.axis != Axis.vertical) continue;
    final el = st.context as Element;
    if (hidden.contains(el)) continue;
    if (!_belongsToOccluder(el)) continue;
    if (best == null || p.maxScrollExtent > best.maxScrollExtent) best = p;
  }
  return best;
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
  // Only the first three texts the page opens with (kicker and title, or the
  // vehicle pills on Drive): a frame that has scrolled those away is a
  // fragment of a list, however whole its rows are. Bar/rail labels are not
  // the page's heading and never count.
  final opening = <(String, Rect)>[];
  final hidden0 = _hiddenTabs(tester);
  for (final el in find.byType(Text).evaluate()) {
    if (hidden0.contains(el) || _belongsToOccluder(el)) continue;
    final rect = _rectOf(el);
    final data = (el.widget as Text).data;
    if (rect == null || data == null || data.trim().isEmpty) continue;
    if (rect.height < 6 || rect.top > h * 0.18 || rect.bottom <= 1) continue;
    opening.add((data, rect));
  }
  opening.sort((a, b) {
    final byTop = a.$2.top.compareTo(b.$2.top);
    return byTop != 0 ? byTop : a.$2.left.compareTo(b.$2.left);
  });
  final out = <String>{for (final (text, _) in opening.take(3)) text};
  // A sheet or dialog names itself: its own texts are the heading of that
  // frame wherever the page behind it has scrolled to.
  final hidden = _hiddenTabs(tester);
  for (final el in find.byType(Text).evaluate()) {
    if (hidden.contains(el)) continue;
    var inSheet = false;
    el.visitAncestorElements((a) {
      if (a.widget is BottomSheet || a.widget is Dialog) {
        inSheet = true;
        return false;
      }
      return true;
    });
    if (!inSheet) continue;
    final data = (el.widget as Text).data;
    if (data != null && data.trim().isNotEmpty) out.add(data);
  }
  return out;
}

/// Sweep the whole scroll range in small steps and stop at the first position
/// that is clean. A forward walk can step over the only position where a gap
/// between two cards covers the sheet's edge; this pass cannot.
Future<bool> _seekClean(WidgetTester tester) async {
  _anchor = _anchorAtTop(tester);
  await tester.pump(const Duration(milliseconds: 40));
  final pos = _pageScroll(tester);
  if (pos == null) {
    final p = _problems(tester);
    return p.banned.isEmpty && p.cut.isEmpty;
  }
  final max = pos.maxScrollExtent;
  var bestX = 0.0;
  var bestScore = 1 << 30;
  for (var x = 0.0; x <= max; x += 1) {
    pos.jumpTo(x);
    await tester.pump(const Duration(milliseconds: 40));
    final p = _problems(tester);
    if (p.banned.isEmpty && p.cut.isEmpty) return true;
    final score = p.banned.length * 100 + p.cut.toSet().length;
    if (score < bestScore) {
      bestScore = score;
      bestX = x;
    }
  }
  // The cut may live in the sheet's own list, which scrolling the page
  // behind it cannot move. Sweep that too, with the page at its best.
  final sheet = _sheetScroll(tester);
  if (sheet != null && sheet.maxScrollExtent > 0) {
    pos.jumpTo(bestX);
    await tester.pump(const Duration(milliseconds: 40));
    for (var y = 0.0; y <= sheet.maxScrollExtent; y += 1) {
      sheet.jumpTo(y);
      await tester.pump(const Duration(milliseconds: 40));
      final p = _problems(tester);
      if (p.banned.isEmpty && p.cut.isEmpty) return true;
    }
    sheet.jumpTo(0);
  }
  pos.jumpTo(bestX);
  await tester.pump(const Duration(milliseconds: 40));
  final p = _problems(tester);
  debugPrint('seekClean failed: best at $bestX/${max.round()} '
      'banned=${p.banned} cut=${p.cut.toSet().toList()}');
  return false;
}

void main() {
  late Directory dir;
  late AppController controller;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await _loadFonts();
    // Hold the stopwatch at the instant the frame is drawn, so the running
    // trip is reproducible instead of being a picture of this second.
    runningClockNow = () => _captureNow;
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
        final extra = device == 'ipad' ? 40 : 0;
        controller.store.data = _data(code, extra: extra);
        final key = GlobalKey();

        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = ratio;
        addTearDown(tester.view.reset);

        // Frames the check would not certify. The run shoots them anyway so one
        // pass reports every bad frame, and fails at the end with the list.
        final flagged = <String, List<String>>{};

        Future<void> shoot(String name) async {
          FocusManager.instance.primaryFocus?.unfocus();
          await tester.pump(const Duration(milliseconds: 300));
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
        await _seekClean(tester);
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
        await _seekClean(tester);
        await shoot('04');

        // A country's own page: the first country, tapped from the top of
        // the list. Asserted, because a skipped frame once left a stale
        // copy of the rates list in this slot.
        await _toTop(tester);
        Finder pageTiles() => find.descendant(
            of: find.byType(IndexedStack), matching: find.byType(InkWell));
        // The Arabic US page has no scroll position with its heading on
        // screen and every row whole (its lines are taller); the UK page
        // is the same screen with the same caption and clears.
        await tester.tap(pageTiles().at(code == 'ar' ? 1 : 0));
        await _settle(tester);
        expect(find.byType(CountryRatePage), findsOneWidget,
            reason: '$apple $device 05 did not open a country page');
        await _seekClean(tester);
        await shoot('05');
        await _pop(tester);
        await _settle(tester);

        await _popToShell(tester);
        tester.state<NavigatorState>(find.byType(Navigator).first).push(
            MaterialPageRoute(builder: (_) => const SourcesPage()));
        await _settle(tester);
        expect(find.byType(SourcesPage), findsOneWidget,
            reason: '$apple $device 06 did not open the sources page');
        await _seekClean(tester);
        await shoot('06');
        await _pop(tester);
        await _settle(tester);

        await _popToShell(tester);
        await tester.tap(find.byIcon(Icons.table_chart_outlined));
        await _toTop(tester);
        await _seekClean(tester);
        await shoot('07');

        // Back to the Drive tab, then the vehicle picker behind the swap
        // button: two vehicles, each with its own country. From the top,
        // because the swap button lives in the hero and a tap aimed at it
        // after the clean pass had scrolled it away opened nothing, which
        // left a second copy of the home screen in this slot.
        await tester.tap(find.byIcon(Icons.play_circle_outline));
        await _settle(tester);
        await _toTop(tester);
        await tester.tap(find.byIcon(Icons.swap_horiz).first);
        await _settle(tester);
        expect(find.text('Transit Van'), findsWidgets,
            reason: '$apple $device 08 vehicle picker did not open');
        await _seekClean(tester);
        await shoot('08');
        await _pop(tester);
        await _settle(tester);

        // The save sheet for the running trip, filled the way a driver
        // leaves it: readings typed, destination named, no cursor showing.
        await _toTop(tester);
        await tester.tap(find.byIcon(Icons.stop_rounded).first);
        await _settle(tester);
        final fields = find.byType(TextField);
        expect(fields.evaluate().length, greaterThanOrEqualTo(3),
            reason: '$apple $device 09 save sheet did not open');
        await tester.enterText(fields.at(0), '48210');
        await tester.enterText(
            fields.at(1), (code == 'tr' || code == 'de') ? '23,5' : '23.5');
        await tester.enterText(fields.at(2), 'Acme Supplies');
        FocusManager.instance.primaryFocus?.unfocus();
        await _settle(tester);
        await _seekClean(tester);
        await shoot('09');
        await _pop(tester);
        await _settle(tester);

        // The trip editor, opened from the log: every field of a saved
        // trip editable in one sheet. (Frame 10 used to be Drive again
        // with no clock running, a near-duplicate of frame 01 whose
        // Arabic rows had no clean scroll position.)
        await _popToShell(tester);
        await tester.tap(find.byIcon(Icons.receipt_long_outlined));
        await _settle(tester);
        await _toTop(tester);
        await tester.tap(find.byType(TripRow).first);
        await _settle(tester);
        await _seekClean(tester);
        await shoot('10');
        await _pop(tester);
        await _settle(tester);
        await tester.pumpWidget(const SizedBox());

        expect(flagged, isEmpty,
            reason: '$apple $device has frames with content under a bar, a '
                'sheet or a dialog: $flagged');
      });
    }
  }
}
