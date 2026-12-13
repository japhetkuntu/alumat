import 'package:alumunion_app/app/routes.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Opens an app address worked out at run time (a notification's or calendar entry's link).
///
/// A tab's address switches to that tab. Pushing it would put the whole tab shell on the stack a
/// second time, with the same page key as the one already showing, and the navigator fails.
/// Every other address opens above what is showing, so Back returns here.
void openRoute(BuildContext context, String location) {
  if (Routes.isTab(location)) {
    context.go(location);
  } else {
    context.push(location).ignore();
  }
}
