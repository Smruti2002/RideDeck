/// Heat levels from the SDD ("Heat watchdog").
enum HeatLevel { normal, warm, hot, critical }

/// Combines Android's thermal status with battery temperature and acts on
/// whichever is worse. Battery-temperature levels clear only once the reading
/// is [hysteresisC] below the threshold that raised them, so they don't flicker.
class HeatWatchdog {
  HeatWatchdog({
    this.warmC = 40,
    this.hotC = 45,
    this.criticalC = 50,
    this.hysteresisC = 2,
  });

  final double warmC, hotC, criticalC, hysteresisC;
  HeatLevel _tempLevel = HeatLevel.normal;

  double _threshold(HeatLevel l) => switch (l) {
    HeatLevel.normal => double.negativeInfinity,
    HeatLevel.warm => warmC,
    HeatLevel.hot => hotC,
    HeatLevel.critical => criticalC,
  };

  /// Maps android.os.PowerManager THERMAL_STATUS_* (0..6) to a level.
  static HeatLevel fromThermalStatus(int status) {
    if (status <= 1) return HeatLevel.normal; // none, light
    if (status == 2) return HeatLevel.warm; // moderate
    if (status == 3) return HeatLevel.hot; // severe
    return HeatLevel.critical; // critical, emergency, shutdown
  }

  HeatLevel _rawTempLevel(double c) {
    if (c >= criticalC) return HeatLevel.critical;
    if (c >= hotC) return HeatLevel.hot;
    if (c >= warmC) return HeatLevel.warm;
    return HeatLevel.normal;
  }

  HeatLevel _updateTemp(double? c) {
    if (c == null) return _tempLevel;
    final raw = _rawTempLevel(c);
    if (raw.index >= _tempLevel.index) {
      _tempLevel = raw;
    } else if (c < _threshold(_tempLevel) - hysteresisC) {
      _tempLevel = raw; // dropped far enough below the current level's line
    }
    return _tempLevel;
  }

  /// [thermalStatus] null when unavailable; [batteryTempC] null when unknown.
  HeatLevel update({int? thermalStatus, double? batteryTempC}) {
    final t = _updateTemp(batteryTempC);
    final s = thermalStatus == null
        ? HeatLevel.normal
        : fromThermalStatus(thermalStatus);
    return s.index > t.index ? s : t;
  }
}
