# The width rule

Nothing in this app may demand more width than the screen has. A button style,
a row, a pill or a card gets the width its parent gives it and adapts: text
wraps or ellipsizes, children that must fit are `Flexible` or `Expanded`, and
anything that should span the screen says so itself with
`SizedBox(width: double.infinity)` at the point where it is placed, never in a
shared theme. A theme that forces `Size.fromHeight(...)` or any infinite
minimum width on every button makes each of those buttons claim the full screen
wherever it is used, which breaks in a dialog's action row, in a `Row`, in an
`Align`, and in the trip sheet, and it breaks silently in release builds where
the assertion is gone. The rule that follows: shared styles set height, colour
and shape only; width is decided where the widget is placed. `test/layout_test.dart`
renders every screen on a 320-pixel-wide phone and fails on any overflow, so a
regression is caught in CI instead of on his phone.
