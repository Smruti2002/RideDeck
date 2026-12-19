import 'package:flutter_test/flutter_test.dart';
import 'package:ridedeck/core/sun.dart';

void main() {
  test('Bengaluru sunrise and sunset on 20 Dec', () {
    final t = sunTimes(DateTime.utc(2026, 12, 20), 12.97, 77.59);
    // About 06:39 and 17:58 IST (UTC+5:30).
    final ist = const Duration(hours: 5, minutes: 30);
    final rise = t.sunrise!.add(ist), set = t.sunset!.add(ist);
    expect(rise.hour * 60 + rise.minute, closeTo(6 * 60 + 39, 8));
    expect(set.hour * 60 + set.minute, closeTo(17 * 60 + 58, 8));
  });

  test('dark at night, light at noon', () {
    expect(isDark(DateTime.utc(2026, 12, 20, 6, 30), 12.97, 77.59), isFalse);
    expect(isDark(DateTime.utc(2026, 12, 20, 15), 12.97, 77.59), isTrue);
    expect(isDark(DateTime.utc(2026, 12, 20, 0, 30), 12.97, 77.59), isTrue);
  });
}
