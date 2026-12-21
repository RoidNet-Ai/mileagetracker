# iPad: there is no tablet layout

Status: not started. Written while shooting the store set, where the iPad
frames showed the app rendering its phone layout on a 1024x1366 canvas.

## What is wrong

mileagetracker targets iPad (`TARGETED_DEVICE_FAMILY = "1,2"` in `ios/Runner.xcodeproj/project.pbxproj`, lines 372, 499 and 553) and ships there with no tablet layout at all. There is no width breakpoint anywhere in `lib/ui`: the only `LayoutBuilder` in the app is in `intro.dart:236`. Every screen is a single column built for a phone, so on a 1024×1366 iPad it renders as a phone layout stretched to the canvas: the content is short, the page ends halfway down, and the rest is empty background. The store screenshots show it plainly: the Reports page ends under its export buttons, and the trip editor, save sheet and vehicle picker all arrive as bottom sheets stretched across the full width.

This is not a store-image problem. Anyone using the app on an iPad sees it.

## What it would take

A real layout pass, not a one-line breakpoint. Roughly:

1. **A width decision in one place.** A single breakpoint helper (compact under ~600pt, medium 600–840, expanded above 840) exposed through the app shell, so pages do not each invent their own threshold.
2. **A wide shell.** Above the breakpoint, the bottom `NavigationBar` (`lib/app.dart:156`) becomes a `NavigationRail` on the left and the body fills the remaining width. The banner bar has to move with it.
3. **Pages that use the width.** Drive: the year card and the log side by side instead of stacked. Trips and Reports: list on one side, the selected trip or report on the other. Rates: the country list beside the country page it opens, instead of pushing a route. Settings: two columns of cards.
4. **Sheets become dialogs when there is room.** The trip editor (`trips_page.dart`), the save sheet (`home_page.dart:480`) and the vehicle picker (`trips_page.dart:566`) should open as centred dialogs with a maximum width above the breakpoint, not as full-width bottom sheets.
5. **A line-length cap.** Body text pages need a maximum content width (~900pt) so sentences do not run the width of the canvas.
6. **Tests.** `test/layout_test.dart` enforces the 320-pixel phone rule today; it needs a second pass at 1024×1366 asserting the rail is present, the pages fill the height, and nothing overflows. The store capture harness (`tool/store_shots_test.dart`) already shoots at that size, so the frames become the visual check.

## Effort

The shell and the three pushed pages are the bulk of it. I would not call it a tonight job: it touches `app.dart`, five pages and three sheets, and it needs a pass on a real iPad or simulator before it is called done, because text scaling and the Arabic right-to-left layout both behave differently at that width.

Once it lands, the iPad store frames are one recapture run of `flutter test tool/store_shots_test.dart` plus the compose script, and they will show a real tablet layout instead of the phone one.
