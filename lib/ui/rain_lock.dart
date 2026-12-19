import 'dart:async';

import 'package:flutter/material.dart';

/// Swallows every touch while on, so raindrops can't press tiles. Volume
/// buttons are hardware keys and are not affected. Unlock = hold the button
/// for 2 seconds (a water drop can't do that).
class RainLockOverlay extends StatefulWidget {
  const RainLockOverlay({super.key, required this.onUnlock, this.caption});
  final VoidCallback onUnlock;

  /// Small line under the unlock button, e.g. that the map stays live.
  final String? caption;

  @override
  State<RainLockOverlay> createState() => _RainLockOverlayState();
}

class _RainLockOverlayState extends State<RainLockOverlay> {
  static const holdTime = Duration(seconds: 2);
  Timer? _t;
  double _progress = 0;

  void _down(PointerDownEvent _) {
    var ticks = 0;
    _t = Timer.periodic(const Duration(milliseconds: 50), (t) {
      ticks++;
      final p = ticks * 50 / holdTime.inMilliseconds;
      if (p >= 1) {
        t.cancel();
        widget.onUnlock();
      } else {
        setState(() => _progress = p);
      }
    });
  }

  void _up([_]) {
    _t?.cancel();
    setState(() => _progress = 0);
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // Absorbs every touch that doesn't land on the unlock button.
        Positioned.fill(
          child: AbsorbPointer(
            child: Container(color: Colors.black.withValues(alpha: 0.8)),
          ),
        ),
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Listener(
                onPointerDown: _down,
                onPointerUp: _up,
                onPointerCancel: _up,
                child: Container(
                  width: 240,
                  height: 120,
                  decoration: BoxDecoration(
                    color: Colors.white12,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: Colors.white54, width: 3),
                  ),
                  child: Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(21),
                        child: LinearProgressIndicator(
                          value: _progress,
                          minHeight: 120,
                          backgroundColor: Colors.transparent,
                          color: Colors.orange.withValues(alpha: 0.6),
                        ),
                      ),
                      const Center(
                        child: Text(
                          'Rain lock\nHold 2 s to unlock',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (widget.caption != null)
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Text(
                    widget.caption!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFFE9DDD3),
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
