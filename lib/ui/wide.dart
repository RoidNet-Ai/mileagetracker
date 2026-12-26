import 'package:material_ui/material_ui.dart';

/// Where the app stops being a phone column.
///
/// An iPad in portrait is 1024 logical pixels wide and in landscape 1366.
/// 840 is the Material breakpoint between a medium and an expanded window:
/// below it the pages keep their single column, above it there is room for a
/// rail and for two panes side by side.
class Wide {
  const Wide._();

  static const double breakpoint = 840;

  /// A reading column never runs the full width of a tablet: past this the
  /// eye loses the line it is on.
  static const double page = 1000;

  static bool of(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= breakpoint;

  /// The page's own column, centred, for the screens that stay one column on a
  /// tablet. It is a no-op on a phone.
  static Widget pageColumn(BuildContext context, {required Widget child}) {
    if (!of(context)) return child;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: page),
        child: child,
      ),
    );
  }
}

/// A sheet on a phone, a dialog on a tablet. A form that arrives as a bottom
/// sheet spanning 1024 points reads as a phone stretched, which is what the
/// sheets were doing on iPad.
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool isScrollControlled = false,
}) {
  if (!Wide.of(context)) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: isScrollControlled,
      backgroundColor: Colors.transparent,
      builder: builder,
    );
  }
  final height = MediaQuery.sizeOf(context).height;
  return showDialog<T>(
    context: context,
    builder: (dialogContext) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 48, vertical: 32),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 560, maxHeight: height * 0.86),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: builder(dialogContext),
        ),
      ),
    ),
  );
}
