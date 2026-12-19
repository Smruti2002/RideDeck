import 'package:flutter/material.dart';

/// RideDeck colours from the riding screen and app screen designs.
@immutable
class RideColors extends ThemeExtension<RideColors> {
  const RideColors({
    required this.panel,
    required this.tile,
    required this.ink,
    required this.sub,
    required this.btn,
    required this.handle,
    required this.chip,
    required this.card,
    required this.banner,
    required this.bannerInk,
    required this.bannerSub,
    required this.bannerTrack,
    required this.route,
    required this.routeCase,
    required this.routeDone,
    required this.alt,
    required this.puck,
    required this.alert,
    required this.ok,
    required this.night,
  });

  final Color panel, tile, ink, sub, btn, handle, chip, card;
  final Color banner, bannerInk, bannerSub, bannerTrack;
  final Color route, routeCase, routeDone, alt, puck, alert, ok;
  final bool night;

  static const day = RideColors(
    panel: Color(0xFFF4EFE8),
    tile: Color(0xFFEDE0D6),
    ink: Color(0xFF201A17),
    sub: Color(0xFF594C44),
    btn: Color(0xFFE0D0C3),
    handle: Color(0xFFCDBFB3),
    chip: Color(0xFFFFFFFF),
    card: Color(0xFFFFFFFF),
    banner: Color(0xFF201A17),
    bannerInk: Color(0xFFFFFFFF),
    bannerSub: Color(0xFFE9DDD3),
    bannerTrack: Color(0xFF4A403A),
    route: Color(0xFFE8501E),
    routeCase: Color(0xFF9A2E0C),
    routeDone: Color(0xFFA9A29A),
    alt: Color(0xFF9C9287),
    puck: Color(0xFF1E3A8A),
    alert: Color(0xFFFFC94A),
    ok: Color(0xFF2E7D32),
    night: false,
  );

  static const dark = RideColors(
    panel: Color(0xFF000000),
    tile: Color(0xFF2B2622),
    ink: Color(0xFFEDE0D6),
    sub: Color(0xFFBFB1A5),
    btn: Color(0xFF3D3631),
    handle: Color(0xFF4A423C),
    chip: Color(0xFF2B2622),
    card: Color(0xFF1A1714),
    banner: Color(0xFF1A1714),
    bannerInk: Color(0xFFEDE0D6),
    bannerSub: Color(0xFFBFB1A5),
    bannerTrack: Color(0xFF3A332D),
    route: Color(0xFFFF6A33),
    routeCase: Color(0xFF5A1A05),
    routeDone: Color(0xFF5C554F),
    alt: Color(0xFF6E655D),
    puck: Color(0xFF4F8DFF),
    alert: Color(0xFFFFC94A),
    ok: Color(0xFF66BB6A),
    night: true,
  );

  static RideColors of(BuildContext context) =>
      Theme.of(context).extension<RideColors>() ?? day;

  @override
  RideColors copyWith() => this;

  @override
  RideColors lerp(RideColors? other, double t) =>
      t < 0.5 ? this : (other ?? this);
}

ThemeData rideTheme(bool night) {
  final c = night ? RideColors.dark : RideColors.day;
  return ThemeData(
    useMaterial3: true,
    brightness: night ? Brightness.dark : Brightness.light,
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFFE8501E),
      brightness: night ? Brightness.dark : Brightness.light,
      surface: c.panel,
    ),
    scaffoldBackgroundColor: c.panel,
    extensions: [c],
  );
}
