import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/geo.dart';
import '../core/nav/route.dart';
import '../core/safety/places.dart';
import '../services/map/map_services.dart';
import '../services/navigation_launcher.dart';
import '../state/dashboard_state.dart';
import '../state/safety_state.dart';
import 'dashboard_screen.dart';

const _ink = Color(0xFF201A17);
const _red = Color(0xFFC62828);

/// Full-screen safety views over whatever screen is open: the crash
/// countdown, the check-in "Are you OK?" and the emergency screen.
class SafetyOverlay extends StatelessWidget {
  const SafetyOverlay({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SafetyController>();
    Widget? top;
    if (s.crashCounting) {
      top = const CrashCountdownView();
    } else if (s.checkInAsking) {
      top = const CheckInAskView();
    } else if (s.emergencyOpen || s.sosActive) {
      top = const EmergencyView();
    }
    return Stack(
      children: [
        child,
        // Above the Navigator, so these views bring their own Overlay
        // (tooltips, ink). Keyed by view so a new view gets a new entry.
        if (top != null)
          Positioned.fill(
            child: Overlay(
              key: ValueKey(top.runtimeType),
              initialEntries: [OverlayEntry(builder: (_) => top!)],
            ),
          ),
      ],
    );
  }
}

class _BigButton extends StatelessWidget {
  const _BigButton(
    this.label,
    this.onTap, {
    this.color = Colors.white,
    this.ink = _ink,
    this.height = 96,
    super.key,
  });
  final String label;
  final VoidCallback? onTap;
  final Color color, ink;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    width: double.infinity,
    child: FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: color,
        foregroundColor: ink,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        textStyle: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900),
      ),
      onPressed: onTap,
      child: FittedBox(child: Text(label)),
    ),
  );
}

/// "Crash detected" with a 30-second countdown and a huge Cancel.
class CrashCountdownView extends StatelessWidget {
  const CrashCountdownView({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SafetyController>();
    final left = s.crashSecondsLeft;
    return Material(
      key: const ValueKey('crash-countdown'),
      color: _red,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: LayoutBuilder(
            builder: (context, box) {
              final wide = box.maxWidth > box.maxHeight;
              final text = Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Crash detected',
                    style: TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                  Text(
                    '$left',
                    style: const TextStyle(
                      fontSize: 120,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      height: 1,
                    ),
                  ),
                  Text(
                    'Texting ${s.contacts.where((c) => c.sos).map((c) => c.name).join(', ')} '
                    'your location in $left s',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 18, color: Colors.white),
                  ),
                ],
              );
              final buttons = Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _BigButton(
                    "I'm OK · Cancel",
                    s.cancelCrash,
                    key: const ValueKey('crash-cancel'),
                    height: wide ? 110 : 140,
                  ),
                  const SizedBox(height: 12),
                  _BigButton(
                    'Send SOS now',
                    () => s.triggerSos(fromCrash: true),
                    color: _ink,
                    ink: Colors.white,
                    height: 64,
                  ),
                ],
              );
              return wide
                  ? Row(
                      children: [
                        Expanded(child: FittedBox(child: text)),
                        const SizedBox(width: 20),
                        Expanded(child: Center(child: buttons)),
                      ],
                    )
                  : Column(
                      children: [
                        Expanded(child: FittedBox(child: text)),
                        buttons,
                      ],
                    );
            },
          ),
        ),
      ),
    );
  }
}

/// Check-in deadline passed: "Are you OK?" for 2 minutes before any text.
class CheckInAskView extends StatelessWidget {
  const CheckInAskView({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SafetyController>();
    final c = s.checkIn;
    final since = c?.askingSince;
    final left = since == null
        ? 120
        : (120 - DateTime.now().difference(since).inSeconds).clamp(0, 120);
    final names = s.contacts.where((x) => x.checkIn).map((x) => x.name);
    return Material(
      key: const ValueKey('checkin-ask'),
      color: const Color(0xFFF9A825),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Are you OK?',
                style: TextStyle(fontSize: 40, fontWeight: FontWeight.w900),
              ),
              Text(
                "You haven't reached ${c?.destinationName ?? 'your destination'} yet. "
                'In ${left ~/ 60}:${(left % 60).toString().padLeft(2, '0')} '
                'RideDeck texts ${names.join(', ')} your last location.',
                style: const TextStyle(fontSize: 18, color: _ink),
              ),
              const SizedBox(height: 16),
              _BigButton(
                "I'm safe",
                s.imSafe,
                key: const ValueKey('checkin-safe'),
                height: 100,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (final m in const [15, 30, 60]) ...[
                    if (m != 15) const SizedBox(width: 10),
                    Expanded(
                      child: _BigButton(
                        '+$m min',
                        () => s.extendCheckIn(Duration(minutes: m)),
                        color: _ink,
                        ink: Colors.white,
                        height: 72,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One tap to call 112, the nearest hospital, police and mechanic (from the
/// trip pack, or nearby search when online), the medical ID, and the SOS
/// state with "I'm OK".
class EmergencyView extends StatefulWidget {
  const EmergencyView({super.key});

  @override
  State<EmergencyView> createState() => _EmergencyViewState();
}

class _EmergencyViewState extends State<EmergencyView> {
  final Map<CorridorKind, ({String name, GeoPoint point, String? phone})>
  _nearby = {};
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    _find();
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  Future<void> _find() async {
    final s = context.read<SafetyController>();
    final here = context.read<DashboardState>().lastFix?.point;
    if (here == null) return;
    for (final k in const [
      CorridorKind.hospital,
      CorridorKind.police,
      CorridorKind.mechanic,
    ]) {
      final p = nearestOf(s.places, k, here);
      if (p != null) {
        _nearby[k] = (
          name: p.displayName,
          point: p.point,
          phone: p.tags['phone'],
        );
      }
    }
    if (mounted) setState(() {});
    // Not riding a route with a saved pack: ask search when online.
    final search = context.read<SearchService>();
    for (final (k, pk) in const [
      (CorridorKind.hospital, PlaceKind.hospital),
      (CorridorKind.police, PlaceKind.police),
      (CorridorKind.mechanic, PlaceKind.mechanic),
    ]) {
      if (_nearby.containsKey(k)) continue;
      try {
        final l = await search.nearby(pk, here);
        if (l.isEmpty) continue;
        l.sort(
          (a, b) =>
              distanceM(here, a.point).compareTo(distanceM(here, b.point)),
        );
        _nearby[k] = (name: l.first.name, point: l.first.point, phone: null);
        if (mounted) setState(() {});
      } catch (_) {
        // Offline and no pack: the row says so.
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SafetyController>();
    final dash = context.watch<DashboardState>();
    final here = dash.lastFix?.point;
    final m = s.medical;

    Widget place(CorridorKind k, String label, IconData icon) {
      final p = _nearby[k];
      final d = p == null || here == null ? null : distanceM(here, p.point);
      return _EmergencyRow(
        icon: icon,
        title: p == null ? label : p.name,
        subtitle: p == null
            ? 'Not found nearby (needs a saved route or a signal)'
            : '$label · ${d == null ? '' : '${(d / 1000).toStringAsFixed(1)} km'}'
                  '${p.phone == null ? ' · tap for directions' : ' · tap to call'}',
        onTap: p == null
            ? null
            : () => p.phone != null
                  ? NavigationLauncher.call(p.phone!)
                  : NavigationLauncher.navigate(
                      '${p.point.lat},${p.point.lng}',
                      dash.travelMode,
                    ),
      );
    }

    return Material(
      key: const ValueKey('emergency-screen'),
      color: const Color(0xFFFFF3F0),
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Emergency',
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w900,
                      color: _ink,
                    ),
                  ),
                ),
                if (!s.sosActive)
                  IconButton.filledTonal(
                    key: const ValueKey('emergency-close'),
                    tooltip: 'Close',
                    iconSize: 30,
                    style: IconButton.styleFrom(
                      minimumSize: const Size(56, 56),
                    ),
                    onPressed: s.closeEmergency,
                    icon: const Icon(Icons.close),
                  ),
              ],
            ),
            if (s.sosActive) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: _red,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      s.sosKind == 'crash' ? 'Crash SOS sent' : 'SOS sent',
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      s.sendStatus ?? 'Sending…',
                      key: const ValueKey('sos-status'),
                      style: const TextStyle(fontSize: 16, color: Colors.white),
                    ),
                    const Text(
                      'Your location is texted again every 5 minutes for 30 minutes.',
                      style: TextStyle(fontSize: 15, color: Colors.white),
                    ),
                    const SizedBox(height: 10),
                    _BigButton(
                      "I'm OK",
                      s.imOk,
                      key: const ValueKey('sos-ok'),
                      height: 64,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            _EmergencyRow(
              key: const ValueKey('call-112'),
              icon: Icons.phone_in_talk,
              title: 'Call 112',
              subtitle: 'Police, ambulance, fire',
              big: true,
              onTap: () => launchUrl(Uri(scheme: 'tel', path: '112')),
            ),
            place(CorridorKind.hospital, 'Hospital', Icons.local_hospital),
            place(CorridorKind.police, 'Police station', Icons.local_police),
            place(CorridorKind.mechanic, 'Bike mechanic', Icons.build),
            const SizedBox(height: 12),
            Container(
              key: const ValueKey('medical-id'),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _red, width: 2),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Medical ID',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: _red,
                    ),
                  ),
                  if (m.isEmpty)
                    const Text(
                      'Not filled in. Add it in Settings → Safety.',
                      style: TextStyle(fontSize: 16, color: _ink),
                    )
                  else ...[
                    for (final (k, v) in [
                      ('Name', s.riderName),
                      ('Blood group', m.bloodGroup),
                      ('Allergies', m.allergies),
                      ('Conditions', m.conditions),
                      ('Emergency contact', m.emergencyContact),
                    ])
                      if (v.trim().isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: '$k: ',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                TextSpan(text: v),
                              ],
                            ),
                            style: const TextStyle(fontSize: 18, color: _ink),
                          ),
                        ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (here != null)
              Text(
                'Your location: ${here.lat.toStringAsFixed(5)}, ${here.lng.toStringAsFixed(5)} '
                '· ${DashboardScreen.hhmm(DateTime.now())}',
                style: const TextStyle(fontSize: 15, color: _ink),
              ),
          ],
        ),
      ),
    );
  }
}

class _EmergencyRow extends StatelessWidget {
  const _EmergencyRow({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.big = false,
  });
  final IconData icon;
  final String title, subtitle;
  final VoidCallback? onTap;
  final bool big;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Material(
      color: big ? _red : Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          constraints: BoxConstraints(minHeight: big ? 84 : 72),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Icon(icon, size: 36, color: big ? Colors.white : _red),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: big ? 26 : 20,
                        fontWeight: FontWeight.w900,
                        color: big ? Colors.white : _ink,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 15,
                        color: big ? Colors.white : const Color(0xFF5D4E46),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// SOS: tap opens the emergency screen; hold 3 seconds sends SOS (a wet
/// glove can't send it by accident).
class SosButton extends StatefulWidget {
  const SosButton({super.key, this.size = 64});
  final double size;

  @override
  State<SosButton> createState() => _SosButtonState();
}

class _SosButtonState extends State<SosButton> {
  Timer? _t;
  double _p = 0;

  /// Time held, counted in timer steps (so it also runs under a test clock).
  int _heldMs = 0;
  bool _down = false;

  static const hold = Duration(seconds: 3);
  static const _step = 50;

  void _start(_) {
    _down = true;
    _heldMs = 0;
    _t?.cancel();
    _t = Timer.periodic(const Duration(milliseconds: _step), (t) {
      _heldMs += _step;
      if (_heldMs >= hold.inMilliseconds) {
        t.cancel();
        _down = false;
        setState(() => _p = 0);
        context.read<SafetyController>().triggerSos();
      } else {
        setState(() => _p = _heldMs / hold.inMilliseconds);
      }
    });
  }

  void _end([_]) {
    final wasDown = _down;
    _t?.cancel();
    _down = false;
    setState(() => _p = 0);
    // A short tap opens the emergency screen.
    if (wasDown && _heldMs < 600) {
      context.read<SafetyController>().openEmergency();
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label:
        'SOS. Hold 3 seconds to text your emergency contacts. Tap for the emergency screen',
    child: Listener(
      key: const ValueKey('sos-button'),
      onPointerDown: _start,
      onPointerUp: _end,
      onPointerCancel: (_) {
        _t?.cancel();
        _down = false;
        setState(() => _p = 0);
      },
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              decoration: const BoxDecoration(
                color: _red,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: Color(0x4D000000), blurRadius: 8)],
              ),
            ),
            SizedBox(
              width: widget.size - 6,
              height: widget.size - 6,
              child: CircularProgressIndicator(
                value: _p,
                strokeWidth: 5,
                color: Colors.white,
                backgroundColor: Colors.transparent,
              ),
            ),
            const Text(
              'SOS',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
