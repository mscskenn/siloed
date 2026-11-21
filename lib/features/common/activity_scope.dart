import 'package:material_ui/material_ui.dart';

/// Lets inputs report "the user is active" to the app shell. Soft-keyboard
/// typing makes no pointer events, so without this a long typing session
/// would run into the auto-lock.
class ActivityScope extends InheritedWidget {
  const ActivityScope({
    super.key,
    required this.onActivity,
    required super.child,
  });

  final VoidCallback onActivity;

  /// Reports activity if a scope is above [context]; does nothing otherwise.
  static void report(BuildContext context) {
    context
        .getInheritedWidgetOfExactType<ActivityScope>()
        ?.onActivity();
  }

  @override
  bool updateShouldNotify(ActivityScope old) => false;
}
