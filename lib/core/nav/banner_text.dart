import 'route.dart';

/// Distance as riders read it: "Now", "80 m", "350 m", "1.2 km", "12 km".
String formatDistance(double m) {
  if (m < 15) return 'Now';
  if (m < 100) return '${(m / 10).round() * 10} m';
  if (m < 1000) {
    final r = (m / 50).round() * 50;
    return r >= 1000 ? '1 km' : '$r m';
  }
  if (m < 10000) {
    final km = (m / 100).round() / 10;
    return km == km.roundToDouble()
        ? '${km.toInt()} km'
        : '${km.toStringAsFixed(1)} km';
  }
  return '${(m / 1000).round()} km';
}

/// "38 min", "1 h 20", "3 h".
String formatDuration(double s) {
  final min = (s / 60).round();
  if (min < 60) return '$min min';
  final h = min ~/ 60, rem = min % 60;
  return rem == 0 ? '$h h' : '$h h ${rem.toString().padLeft(2, '0')}';
}

String _ordinal(int n) => switch (n % 100) {
  11 || 12 || 13 => '${n}th',
  _ => switch (n % 10) {
    1 => '${n}st',
    2 => '${n}nd',
    3 => '${n}rd',
    _ => '${n}th',
  },
};

/// Short verb for a maneuver: "Left", "Keep right", "Take the ramp left".
String turnVerb(TurnKind k) => switch (k) {
  TurnKind.depart => 'Head out',
  TurnKind.straight => 'Continue',
  TurnKind.slightLeft => 'Bear left',
  TurnKind.left => 'Left',
  TurnKind.sharpLeft => 'Sharp left',
  TurnKind.slightRight => 'Bear right',
  TurnKind.right => 'Right',
  TurnKind.sharpRight => 'Sharp right',
  TurnKind.uTurnLeft || TurnKind.uTurnRight => 'U-turn',
  TurnKind.keepLeft => 'Keep left',
  TurnKind.keepRight => 'Keep right',
  TurnKind.rampLeft => 'Ramp on the left',
  TurnKind.rampRight => 'Ramp on the right',
  TurnKind.exitLeft => 'Exit left',
  TurnKind.exitRight => 'Exit right',
  TurnKind.mergeLeft => 'Merge left',
  TurnKind.mergeRight => 'Merge right',
  TurnKind.merge => 'Merge',
  TurnKind.roundabout => 'Roundabout',
  TurnKind.roundaboutExit => 'Exit the roundabout',
  TurnKind.ferry => 'Take the ferry',
  TurnKind.arrive => 'Arrive',
};

/// The banner's main line: "Left onto 100 Ft Road",
/// "Roundabout, 2nd exit onto MG Road", "Arrive at Nandi Hills".
String bannerLine(Maneuver m, {String destinationName = ''}) {
  if (m.kind == TurnKind.arrive) {
    return destinationName.isEmpty
        ? 'Arrive at destination'
        : 'Arrive at $destinationName';
  }
  var verb = turnVerb(m.kind);
  if (m.kind == TurnKind.roundabout && m.roundaboutExit > 0) {
    verb = 'Roundabout, ${_ordinal(m.roundaboutExit)} exit';
  }
  if (m.street.isEmpty) return verb;
  final joiner = switch (m.kind) {
    TurnKind.straight || TurnKind.depart => 'on',
    _ => 'onto',
  };
  return '$verb $joiner ${m.street}';
}

/// The banner's small second line: "then right in 120 m".
String thenLine(Maneuver then, double distanceM) {
  final v = turnVerb(then.kind).toLowerCase();
  if (then.kind == TurnKind.arrive) {
    return 'then arrive in ${formatDistance(distanceM)}';
  }
  return 'then $v in ${formatDistance(distanceM)}';
}

/// "Keep left" style hint from the lane data, or null when there is none or
/// the recommended lanes don't sit to one side.
String? laneHint(Maneuver m) {
  final lanes = m.lanes;
  if (lanes.length < 2) return null;
  final best = [
    for (var i = 0; i < lanes.length; i++)
      if (lanes[i].active != 0) i,
  ];
  final use = best.isNotEmpty
      ? best
      : [
          for (var i = 0; i < lanes.length; i++)
            if (lanes[i].valid != 0) i,
        ];
  if (use.isEmpty || use.length == lanes.length) return null;
  final leftOk = use.contains(0), rightOk = use.contains(lanes.length - 1);
  if (use.length == 1) {
    if (leftOk) return 'Use the left lane';
    if (rightOk) return 'Use the right lane';
    return null;
  }
  if (leftOk && !rightOk) return 'Keep to the left lanes';
  if (rightOk && !leftOk) return 'Keep to the right lanes';
  return null;
}
