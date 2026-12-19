import 'package:flutter_test/flutter_test.dart';
import 'package:ridedeck/core/nav/banner_text.dart';
import 'package:ridedeck/core/nav/route.dart';

Maneuver m(
  TurnKind k, {
  String street = '',
  int exit = 0,
  List<Lane> lanes = const [],
}) => Maneuver(
  kind: k,
  instruction: '',
  street: street,
  lengthM: 0,
  timeS: 0,
  beginShapeIndex: 0,
  endShapeIndex: 0,
  roundaboutExit: exit,
  lanes: lanes,
);

void main() {
  test('distances read at a glance', () {
    expect(formatDistance(8), 'Now');
    expect(formatDistance(47), '50 m');
    expect(formatDistance(347), '350 m');
    expect(formatDistance(990), '1 km');
    expect(formatDistance(1240), '1.2 km');
    expect(formatDistance(2000), '2 km');
    expect(formatDistance(23400), '23 km');
  });

  test('durations', () {
    expect(formatDuration(38 * 60), '38 min');
    expect(formatDuration(80 * 60), '1 h 20');
    expect(formatDuration(180 * 60), '3 h');
    expect(formatDuration(65 * 60), '1 h 05');
  });

  test('maneuver to banner text', () {
    expect(
      bannerLine(m(TurnKind.left, street: '100 Ft Road')),
      'Left onto 100 Ft Road',
    );
    expect(bannerLine(m(TurnKind.right)), 'Right');
    expect(
      bannerLine(m(TurnKind.roundabout, street: 'MG Road', exit: 3)),
      'Roundabout, 3rd exit onto MG Road',
    );
    expect(
      bannerLine(m(TurnKind.straight, street: 'NH 44')),
      'Continue on NH 44',
    );
    expect(
      bannerLine(m(TurnKind.arrive), destinationName: 'Nandi Hills'),
      'Arrive at Nandi Hills',
    );
    expect(bannerLine(m(TurnKind.arrive)), 'Arrive at destination');
    expect(thenLine(m(TurnKind.right), 120), 'then right in 100 m');
    expect(thenLine(m(TurnKind.arrive), 300), 'then arrive in 300 m');
  });

  test('lane hints', () {
    expect(
      laneHint(
        m(
          TurnKind.keepLeft,
          lanes: const [
            Lane(directions: 16, active: 16),
            Lane(directions: 2),
            Lane(directions: 2),
          ],
        ),
      ),
      'Use the left lane',
    );
    expect(
      laneHint(
        m(
          TurnKind.right,
          lanes: const [
            Lane(directions: 2),
            Lane(directions: 64, valid: 64),
            Lane(directions: 64, valid: 64),
          ],
        ),
      ),
      'Keep to the right lanes',
    );
    expect(laneHint(m(TurnKind.left)), isNull);
    // All lanes fine: nothing to say.
    expect(
      laneHint(
        m(
          TurnKind.straight,
          lanes: const [
            Lane(directions: 2, active: 2),
            Lane(directions: 2, active: 2),
          ],
        ),
      ),
      isNull,
    );
  });
}
