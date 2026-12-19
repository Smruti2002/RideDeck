import 'dart:math' as math;

/// A random 16-character hex id for records kept on the phone.
String newId() {
  final r = math.Random.secure();
  return List.generate(16, (_) => r.nextInt(16).toRadixString(16)).join();
}
