import 'package:flutter_test/flutter_test.dart';
import 'package:ridedeck/core/heat_watchdog.dart';

void main() {
  test('thermal status mapping', () {
    expect(HeatWatchdog.fromThermalStatus(0), HeatLevel.normal);
    expect(HeatWatchdog.fromThermalStatus(1), HeatLevel.normal);
    expect(HeatWatchdog.fromThermalStatus(2), HeatLevel.warm);
    expect(HeatWatchdog.fromThermalStatus(3), HeatLevel.hot);
    expect(HeatWatchdog.fromThermalStatus(4), HeatLevel.critical);
    expect(HeatWatchdog.fromThermalStatus(6), HeatLevel.critical);
  });

  test('battery temperature thresholds', () {
    final w = HeatWatchdog();
    expect(w.update(batteryTempC: 39.9), HeatLevel.normal);
    expect(w.update(batteryTempC: 40), HeatLevel.warm);
    expect(w.update(batteryTempC: 45), HeatLevel.hot);
    expect(w.update(batteryTempC: 50.1), HeatLevel.critical);
  });

  test('levels clear only 2C below the threshold', () {
    final w = HeatWatchdog();
    w.update(batteryTempC: 46);
    expect(w.update(batteryTempC: 44), HeatLevel.hot); // not yet < 43
    expect(w.update(batteryTempC: 42.9), HeatLevel.warm);
    expect(w.update(batteryTempC: 38.5), HeatLevel.warm); // not yet < 38
    expect(w.update(batteryTempC: 37.9), HeatLevel.normal);
  });

  test('acts on the worse of the two signals', () {
    final w = HeatWatchdog();
    expect(w.update(thermalStatus: 3, batteryTempC: 30), HeatLevel.hot);
    expect(w.update(thermalStatus: 0, batteryTempC: 52), HeatLevel.critical);
  });

  test('missing readings are tolerated', () {
    expect(HeatWatchdog().update(), HeatLevel.normal);
  });
}
