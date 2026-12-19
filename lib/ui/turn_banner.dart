import 'package:flutter/material.dart';

import '../core/nav/banner_text.dart';
import '../core/nav/route.dart';
import '../core/nav/route_progress.dart';
import 'theme.dart';
import 'widgets.dart';

/// The next-turn banner: arrow, distance, road, an emptying bar, the turn
/// after it, and lane hints where OpenStreetMap has them.
class TurnBanner extends StatelessWidget {
  const TurnBanner({
    super.key,
    required this.snap,
    required this.destinationName,
    this.compact = false,
    this.note = '',
  });

  final NavSnapshot snap;
  final String destinationName;
  final bool compact;

  /// Right side of the bottom line, e.g. "23 km · 10:42".
  final String note;

  @override
  Widget build(BuildContext context) {
    final c = RideColors.of(context);
    final m = snap.next;
    final arrow = compact ? 56.0 : 80.0;
    final lane = laneHint(m);
    final then = snap.then;
    return Semantics(
      liveRegion: true,
      label:
          '${formatDistance(snap.distanceToNextM)}, ${bannerLine(m, destinationName: destinationName)}',
      child: Container(
        key: const ValueKey('turn-banner'),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: c.banner,
          borderRadius: BorderRadius.circular(24),
          boxShadow: const [
            BoxShadow(
              color: Color(0x40000000),
              blurRadius: 20,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: arrow,
                  height: arrow,
                  decoration: BoxDecoration(
                    color: c.route,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Icon(
                    turnIcon(m.kind),
                    key: ValueKey('turn-icon-${m.kind.name}'),
                    color: Colors.white,
                    size: arrow * 0.72,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          formatDistance(snap.distanceToNextM),
                          key: const ValueKey('turn-distance'),
                          style: TextStyle(
                            fontSize: compact ? 40 : 54,
                            fontWeight: FontWeight.w900,
                            height: 1,
                            letterSpacing: -1,
                            color: c.bannerInk,
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        bannerLine(m, destinationName: destinationName),
                        key: const ValueKey('turn-text'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: compact ? 17 : 21,
                          fontWeight: FontWeight.w700,
                          height: 1.2,
                          color: c.bannerInk,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: 1 - snap.barFraction,
                minHeight: 6,
                backgroundColor: c.bannerTrack,
                color: c.route,
              ),
            ),
            if (lane != null || m.lanes.length > 1) ...[
              const SizedBox(height: 8),
              _Lanes(m, hint: lane),
            ],
            if (then != null || note.isNotEmpty) ...[
              const SizedBox(height: 8),
              DefaultTextStyle(
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: c.bannerSub,
                ),
                child: Row(
                  children: [
                    if (then != null) ...[
                      Icon(turnIcon(then.kind), size: 22, color: c.bannerSub),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          thenLine(then, snap.thenDistanceM),
                          key: const ValueKey('turn-then'),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                    const Spacer(),
                    if (note.isNotEmpty) Text(note),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Lanes extends StatelessWidget {
  const _Lanes(this.m, {this.hint});
  final Maneuver m;
  final String? hint;

  static IconData _laneIcon(int d) {
    if (d & (Lane.left | Lane.sharpLeft) != 0) return Icons.turn_left;
    if (d & Lane.slightLeft != 0) return Icons.turn_slight_left;
    if (d & (Lane.right | Lane.sharpRight) != 0) return Icons.turn_right;
    if (d & Lane.slightRight != 0) return Icons.turn_slight_right;
    if (d & Lane.reverse != 0) return Icons.u_turn_left;
    return Icons.straight;
  }

  @override
  Widget build(BuildContext context) {
    final c = RideColors.of(context);
    return Row(
      children: [
        for (final l in m.lanes)
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Icon(
              _laneIcon(l.directions),
              size: 26,
              color: l.recommended ? c.bannerInk : c.bannerTrack,
            ),
          ),
        if (hint != null) ...[
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              hint!,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: c.bannerInk,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
