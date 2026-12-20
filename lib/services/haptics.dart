import 'native_bridge.dart';

class AppHaptics {
  AppHaptics._();

  static bool enabled = true;

  static Future<void> trigger(AppHapticType type) async {
    if (!enabled) return;
    await NativeBridge.instance.performHaptic(type);
  }

  static void light() => trigger(AppHapticType.light);
  static void medium() => trigger(AppHapticType.medium);
  static void heavy() => trigger(AppHapticType.heavy);
  static void selection() => trigger(AppHapticType.selection);
  static void success() => trigger(AppHapticType.success);
  static void warning() => trigger(AppHapticType.warning);
  static void error() => trigger(AppHapticType.error);
}
