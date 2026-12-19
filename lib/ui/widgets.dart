import 'package:flutter/material.dart';

import '../core/nav/route.dart';
import 'theme.dart';

/// Material icon for a maneuver.
IconData turnIcon(TurnKind k) => switch (k) {
  TurnKind.depart => Icons.navigation,
  TurnKind.straight => Icons.straight,
  TurnKind.slightLeft => Icons.turn_slight_left,
  TurnKind.left => Icons.turn_left,
  TurnKind.sharpLeft => Icons.turn_sharp_left,
  TurnKind.slightRight => Icons.turn_slight_right,
  TurnKind.right => Icons.turn_right,
  TurnKind.sharpRight => Icons.turn_sharp_right,
  TurnKind.uTurnLeft => Icons.u_turn_left,
  TurnKind.uTurnRight => Icons.u_turn_right,
  TurnKind.keepLeft => Icons.fork_left,
  TurnKind.keepRight => Icons.fork_right,
  TurnKind.rampLeft => Icons.ramp_left,
  TurnKind.rampRight => Icons.ramp_right,
  TurnKind.exitLeft => Icons.ramp_left,
  TurnKind.exitRight => Icons.ramp_right,
  TurnKind.mergeLeft || TurnKind.mergeRight || TurnKind.merge => Icons.merge,
  // India drives on the left, so roundabouts go clockwise.
  TurnKind.roundabout || TurnKind.roundaboutExit => Icons.roundabout_left,
  TurnKind.ferry => Icons.directions_boat,
  TurnKind.arrive => Icons.sports_score,
};

/// Round red-ringed speed limit sign.
class SpeedLimitSign extends StatelessWidget {
  const SpeedLimitSign(this.kmh, {super.key, this.size = 40});
  final int kmh;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Speed limit $kmh',
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFFD32F2F), width: size / 10),
      ),
      alignment: Alignment.center,
      child: FittedBox(
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: Text(
            '$kmh',
            style: const TextStyle(
              fontWeight: FontWeight.w900,
              color: Color(0xFF201A17),
            ),
          ),
        ),
      ),
    ),
  );
}

/// A big rounded button tile in the design's style.
class PanelButton extends StatelessWidget {
  const PanelButton({
    super.key,
    required this.child,
    required this.onTap,
    this.onLongPress,
    this.color,
    this.semanticLabel,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Color? color;
  final String? semanticLabel;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final c = RideColors.of(context);
    return Semantics(
      button: true,
      label: semanticLabel,
      child: Material(
        color: color ?? c.tile,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// White rounded card (Home, Search, Route preview).
class CardBox extends StatelessWidget {
  const CardBox({super.key, required this.child, this.padding});
  final Widget child;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    final c = RideColors.of(context);
    return Container(
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1F000000),
            blurRadius: 3,
            offset: Offset(0, 1),
          ),
        ],
      ),
      padding:
          padding ?? const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: child,
    );
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6, bottom: 2),
    child: Text(
      text.toUpperCase(),
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.5,
        color: RideColors.of(context).sub,
      ),
    ),
  );
}

/// Pill-shaped chip button (saved places, categories).
class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.onLongPress,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final c = RideColors.of(context);
    return Material(
      color: c.card,
      elevation: 1,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: c.ink),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: c.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A row in a list of places.
class PlaceRow extends StatelessWidget {
  const PlaceRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    required this.onTap,
    this.onLongPress,
    this.divider = true,
  });

  final IconData icon;
  final String title;
  final String? subtitle, trailing;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final c = RideColors.of(context);
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        decoration: BoxDecoration(
          border: divider ? Border(bottom: BorderSide(color: c.tile)) : null,
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: c.tile,
              child: Icon(icon, size: 22, color: c.ink),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: c.ink,
                    ),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty)
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14, color: c.sub),
                    ),
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 8),
              Text(
                trailing!,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: c.sub,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

IconData placeIcon(PlaceKind k) => switch (k) {
  PlaceKind.fuel => Icons.local_gas_station,
  PlaceKind.food => Icons.restaurant,
  PlaceKind.hospital => Icons.local_hospital,
  PlaceKind.police => Icons.local_police,
  PlaceKind.mechanic => Icons.build,
  PlaceKind.pin => Icons.push_pin,
  PlaceKind.place => Icons.place,
};

/// Keeps the full width (so long lines still end in "…") but scales the
/// content down when a short screen leaves too little height for it.
class FitHeight extends StatelessWidget {
  const FitHeight({
    super.key,
    required this.child,
    this.alignment = Alignment.centerLeft,
  });
  final Widget child;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: alignment,
        child: SizedBox(
          width: box.maxWidth.isFinite ? box.maxWidth : null,
          child: child,
        ),
      ),
    );
  }
}
