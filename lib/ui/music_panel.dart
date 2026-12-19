import 'package:flutter/material.dart';

import '../state/dashboard_state.dart';
import 'theme.dart';
import 'widgets.dart';

/// Track name and previous / play-pause / next, for any player.
class MusicPanel extends StatelessWidget {
  const MusicPanel(this.s, {super.key});
  final DashboardState s;

  @override
  Widget build(BuildContext context) {
    final c = RideColors.of(context);
    if (!s.mediaAccess) {
      return PanelButton(
        semanticLabel: 'Enable music controls',
        onTap: s.bridge.openMediaAccessSettings,
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.music_note, size: 32, color: c.ink),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Enable music',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                    color: c.ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    final m = s.media;
    final title = m == null
        ? 'Nothing playing'
        : [m.title, m.artist].whereType<String>().join(' · ');
    Widget btn(IconData i, String label, String cmd, {bool main = false}) =>
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: Material(
              color: main ? c.ink : c.btn,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => s.bridge.mediaCommand(cmd),
                child: SizedBox(
                  height: 52,
                  child: Icon(
                    i,
                    size: 28,
                    semanticLabel: label,
                    color: main ? c.tile : c.ink,
                  ),
                ),
              ),
            ),
          ),
        );
    return Container(
      decoration: BoxDecoration(
        color: c.tile,
        borderRadius: BorderRadius.circular(20),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            title.isEmpty ? 'Playing' : title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: c.ink,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              btn(Icons.skip_previous, 'Previous track', 'previous'),
              btn(
                m?.playing == true ? Icons.pause : Icons.play_arrow,
                m?.playing == true ? 'Pause' : 'Play',
                'playPause',
                main: true,
              ),
              btn(Icons.skip_next, 'Next track', 'next'),
            ],
          ),
        ],
      ),
    );
  }
}
