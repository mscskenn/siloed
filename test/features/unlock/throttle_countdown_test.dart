import 'package:dockeeper/core/security/app_lock_controller.dart';
import 'package:dockeeper/features/unlock/throttle_countdown.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('refresh after dispose starts no timer', (tester) async {
    final lock = AppLockController(
      nowMs: () => 1000,
      autoLockSeconds: () => 90,
    );
    for (var i = 0; i < 5; i++) {
      lock.recordFailure();
    }
    final c = ThrottleCountdown(lock);
    expect(c.waiting, isTrue);
    c.dispose();
    c.refresh(); // like a `finally` that runs after the screen is gone
    // A timer left running would make this test fail at its end.
  });
}
