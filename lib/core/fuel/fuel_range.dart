import '../safety/places.dart';

/// Fuel left in the tank, tracked from fills and ridden distance (SDD,
/// Key algorithms > Fuel range).
class FuelTank {
  FuelTank({required this.tankL, this.leftL});

  double tankL;

  /// Unknown until the first fill or "tank is about …" tap.
  double? leftL;

  /// A fill: full tank means the tank is full, else the litres are added.
  void fill(double litres, {required bool full}) {
    leftL = full ? tankL : ((leftL ?? 0) + litres).clamp(0, tankL).toDouble();
  }

  /// "Tank is about half": [fraction] of the tank.
  void setFraction(double fraction) =>
      leftL = (tankL * fraction).clamp(0, tankL).toDouble();

  void ride(double km, double kmpl) {
    final l = leftL;
    if (l == null || kmpl <= 0) return;
    leftL = (l - km / kmpl).clamp(0, tankL).toDouble();
  }

  /// Range with a 10% margin for hills, traffic and load.
  double? rangeKm(double kmpl) => leftL == null ? null : leftL! * kmpl * 0.9;

  Map<String, dynamic> toJson() => {'tankL': tankL, 'leftL': leftL};
  factory FuelTank.fromJson(Map<String, dynamic> j) => FuelTank(
    tankL: (j['tankL'] as num?)?.toDouble() ?? 12,
    leftL: (j['leftL'] as num?)?.toDouble(),
  );
}

enum RangeLevel { ok, low, beyond }

/// What the fuel tile and the range alert say.
class RangeCheck {
  const RangeCheck({
    required this.level,
    this.rangeKm,
    this.nextPump,
    this.nextPumpKm,
    this.pumpAfterKm,
    this.warning,
    this.sparseData = false,
  });

  final RangeLevel level;
  final double? rangeKm;

  /// The nearest pump ahead on the route and the one after it.
  final CorridorPlace? nextPump;
  final double? nextPumpKm, pumpAfterKm;

  /// Text for the alert slot, when there is something to warn about.
  final String? warning;

  /// Few pumps known on this route: "pump data may be incomplete".
  final bool sparseData;
}

/// Pumps within 500 m of the line, ahead of the rider, decide the warning:
/// - the pump after the next one is out of range → fill up at the next one;
/// - the next pump itself is out of range → red;
/// - under 50 km of range → amber, warn again.
RangeCheck checkRange({
  required double? rangeKm,
  required List<CorridorPlace> placesAlong,
  required double riderAlongM,
  double? routeLengthM,
}) {
  if (rangeKm == null) return const RangeCheck(level: RangeLevel.ok);
  final pumps = [
    for (final p in placesAlong)
      if (p.kind == CorridorKind.fuel &&
          p.offsetM <= 500 &&
          p.alongM > riderAlongM)
        p,
  ]..sort((a, b) => a.alongM.compareTo(b.alongM));
  final next = pumps.isEmpty ? null : pumps.first;
  final after = pumps.length < 2 ? null : pumps[1];
  final nextKm = next == null ? null : (next.alongM - riderAlongM) / 1000;
  final afterKm = after == null ? null : (after.alongM - riderAlongM) / 1000;
  // Under one known pump per 40 km of route left is "sparse".
  final leftKm = routeLengthM == null
      ? null
      : (routeLengthM - riderAlongM) / 1000;
  final sparse = leftKm != null && leftKm > 40 && pumps.length < leftKm / 40;
  final r = rangeKm.round();

  if (next != null && nextKm! > rangeKm) {
    return RangeCheck(
      level: RangeLevel.beyond,
      rangeKm: rangeKm,
      nextPump: next,
      nextPumpKm: nextKm,
      pumpAfterKm: afterKm,
      sparseData: sparse,
      warning:
          'Next pump is ${nextKm.round()} km away; range about $r km. '
          'Look for fuel now.',
    );
  }
  if (next == null && leftKm != null && leftKm > rangeKm) {
    return RangeCheck(
      level: RangeLevel.beyond,
      rangeKm: rangeKm,
      sparseData: true,
      warning:
          'No pump known on the next ${leftKm.round()} km; range about $r km. '
          'Pump data may be incomplete.',
    );
  }
  if (next != null && (afterKm == null || afterKm > rangeKm)) {
    final beyond = afterKm == null
        ? (leftKm != null && leftKm > rangeKm)
        : true;
    if (beyond) {
      final name = next.displayName;
      final gap = afterKm == null
          ? 'No pump known after $name'
          : 'Next pump after $name is ${(afterKm - nextKm!).round()} km away';
      return RangeCheck(
        level: rangeKm < 50 ? RangeLevel.low : RangeLevel.ok,
        rangeKm: rangeKm,
        nextPump: next,
        nextPumpKm: nextKm,
        pumpAfterKm: afterKm,
        sparseData: sparse,
        warning:
            '$gap; range about $r km. Fill up at $name (${nextKm!.round()} km).',
      );
    }
  }
  return RangeCheck(
    level: rangeKm < 50 ? RangeLevel.low : RangeLevel.ok,
    rangeKm: rangeKm,
    nextPump: next,
    nextPumpKm: nextKm,
    pumpAfterKm: afterKm,
    sparseData: sparse,
    warning: rangeKm < 50 ? 'Fuel low: range about $r km.' : null,
  );
}
