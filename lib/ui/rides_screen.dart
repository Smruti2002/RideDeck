import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/geo.dart';
import '../core/nav/banner_text.dart';
import '../core/nav/route.dart';
import '../core/ride/gpx.dart';
import '../core/ride/track.dart';
import '../services/ride/ride_store.dart';
import '../state/dashboard_state.dart';
import '../state/ride_state.dart';
import 'app_lock.dart';
import 'dashboard_screen.dart';
import 'map/map_scene.dart';
import 'theme.dart';
import 'widgets.dart';

String _date(DateTime t) {
  const m = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${t.day} ${m[t.month - 1]} ${t.year}, ${DashboardScreen.hhmm(t)}';
}

String km(double m) => (m / 1000).toStringAsFixed(m < 100000 ? 1 : 0);

/// "1 h 05 min", or "12 min", or "40 s" for very short spans.
String span(double s) {
  if (s < 60) return '${s.round()} s';
  return formatDuration(s);
}

/// Every ride on the phone, newest first. Loads 30 at a time.
class RideHistoryScreen extends StatefulWidget {
  const RideHistoryScreen({super.key});

  static Future<void> open(BuildContext context) async {
    if (!await AppLock.check(context) || !context.mounted) return;
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const RideHistoryScreen()));
  }

  @override
  State<RideHistoryScreen> createState() => _RideHistoryScreenState();
}

class _RideHistoryScreenState extends State<RideHistoryScreen> {
  static const _page = 30;
  final List<RideRecord> _rides = [];
  bool _more = true, _loading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool reset = false}) async {
    if (_loading) return;
    _loading = true;
    final c = context.read<RideController>();
    if (reset) {
      _rides.clear();
      _more = true;
    }
    final next = await c.history(limit: _page, offset: _rides.length);
    if (!mounted) return;
    setState(() {
      _rides.addAll(next.where((r) => r.status == RideStatus.done));
      _more = next.length == _page;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final total = _rides.fold(0.0, (a, r) => a + r.stats.distanceM);
    return Scaffold(
      appBar: AppBar(title: const Text('Rides')),
      body: _rides.isEmpty && !_loading
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Your rides show up here. Start one with Just ride or a '
                  'planned route; it records by itself.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 17),
                ),
              ),
            )
          : NotificationListener<ScrollNotification>(
              onNotification: (n) {
                if (_more && n.metrics.extentAfter < 400) _load();
                return false;
              },
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  SectionLabel(
                    '${_rides.length}${_more ? '+' : ''} rides · ${km(total)} km',
                  ),
                  CardBox(
                    child: Column(
                      children: [
                        for (final (i, r) in _rides.indexed)
                          PlaceRow(
                            key: ValueKey('ride-${r.id}'),
                            icon: Icons.two_wheeler,
                            title: r.title,
                            subtitle:
                                '${_date(r.start)} · ${span(r.stats.totalS)}',
                            trailing: '${km(r.stats.distanceM)} km',
                            divider: i < _rides.length - 1,
                            onTap: () async {
                              await Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => RideDetailScreen(ride: r),
                                ),
                              );
                              _load(reset: true);
                            },
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// One ride: stats, stops, map replay, GPX export. Also the summary shown
/// right after a ride ends ([justEnded]).
class RideDetailScreen extends StatefulWidget {
  const RideDetailScreen({
    super.key,
    required this.ride,
    this.justEnded = false,
  });
  final RideRecord ride;
  final bool justEnded;

  @override
  State<RideDetailScreen> createState() => _RideDetailScreenState();
}

class _RideDetailScreenState extends State<RideDetailScreen> {
  List<TrackPoint>? _track;
  PlannedRoute? _line;
  List<double> _along = const [];
  List<MapPin> _pins = const [];
  double _pos = 1;

  RideRecord get r => widget.ride;

  @override
  void initState() {
    super.initState();
    _loadTrack();
  }

  Future<void> _loadTrack() async {
    final pts = await context.read<RideController>().track(r.id);
    if (!mounted) return;
    // At most ~2,000 points on the map; the full track stays for GPX.
    final step = (pts.length / 2000).ceil().clamp(1, 1 << 20);
    final shape = <GeoPoint>[
      for (var i = 0; i < pts.length; i += step) pts[i].point,
      if (pts.isNotEmpty && (pts.length - 1) % step != 0) pts.last.point,
    ];
    final along = <double>[0];
    for (var i = 1; i < shape.length; i++) {
      along.add(along.last + distanceM(shape[i - 1], shape[i]));
    }
    setState(() {
      _track = pts;
      _along = along;
      _line = shape.length < 2
          ? null
          : PlannedRoute(
              style: RouteStyle.fastest,
              profile: RouteProfile.motorcycle,
              shape: shape,
              maneuvers: const [],
              distanceM: along.last,
              durationS: r.stats.totalS,
            );
      _pins = [
        if (shape.isNotEmpty) MapPin(shape.first, PinKind.start),
        for (final s in r.stops) MapPin(s.point, PinKind.pin),
        if (shape.isNotEmpty) MapPin(shape.last, PinKind.destination),
      ];
    });
  }

  Future<void> _exportGpx() async {
    final pts = _track ?? await context.read<RideController>().track(r.id);
    final gpx = buildGpx(name: r.title, points: pts, stops: r.stops);
    final dir = await getTemporaryDirectory();
    final d = r.start;
    final name =
        'ridedeck-${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}-${d.hour.toString().padLeft(2, '0')}${d.minute.toString().padLeft(2, '0')}.gpx';
    final f = File('${dir.path}/$name');
    await f.writeAsString(gpx);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(f.path, mimeType: 'application/gpx+xml')],
        subject: r.title,
      ),
    );
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Delete this ride?'),
        content: const Text('Its track, stats and stops are removed.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await context.read<RideController>().delete(r.id);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _relabel(int i) async {
    final s = r.stops[i];
    final v = await DashboardScreen.prompt(
      context,
      'Name this stop',
      'Tea, fuel, lunch…',
      initial: s.label ?? s.placeName ?? '',
    );
    if (v == null || !mounted) return;
    await context.read<RideController>().relabelStop(r, i, v);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = RideColors.of(context);
    final night = context.select<DashboardState, bool>((s) => s.nightMode);
    final st = r.stats;
    final line = _line;
    final at = line == null ? 0.0 : _pos * line.distanceM;
    GeoPoint? bike;
    if (line != null) {
      var i = 0;
      while (i < _along.length - 1 && _along[i + 1] < at) {
        i++;
      }
      bike = line.shape[i];
    }
    final map = line == null
        ? Container(
            color: c.tile,
            alignment: Alignment.center,
            child: Text(
              _track == null ? 'Loading track…' : 'No track saved',
              style: TextStyle(color: c.sub, fontSize: 16),
            ),
          )
        : context.read<MapViewBuilder>()(
            context,
            MapScene(
              night: night,
              camera: FitCamera(GeoBounds.around(line.shape).expand(200)),
              route: line,
              doneAlongM: at,
              bike: bike,
              pins: _pins,
            ),
          );

    Widget stat(String value, String label) => Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
      decoration: BoxDecoration(
        color: c.tile,
        borderRadius: BorderRadius.circular(16),
      ),
      child: FitHeight(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w900,
                color: c.ink,
              ),
            ),
            Text(label, style: TextStyle(fontSize: 14, color: c.sub)),
          ],
        ),
      ),
    );

    final stats = [
      stat('${km(st.distanceM)} km', 'distance'),
      stat(span(st.totalS), 'total time'),
      stat(span(st.movingS), 'moving'),
      stat(span(st.trafficS), 'traffic'),
      stat(span(st.stoppedS), 'stopped'),
      stat('${st.avgKmh.round()} km/h', 'average'),
      stat('${st.movingAvgKmh.round()} km/h', 'moving average'),
      stat('${st.maxSpeedKmh.round()} km/h', 'max speed'),
      stat('${st.elevationGainM.round()} m', 'climbed'),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.justEnded ? 'Ride saved' : r.title),
        actions: [
          IconButton(
            tooltip: 'Export GPX',
            icon: const Icon(Icons.ios_share),
            onPressed: _exportGpx,
          ),
          IconButton(
            tooltip: 'Delete ride',
            icon: const Icon(Icons.delete_outline),
            onPressed: _delete,
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth > box.maxHeight;
          final replay = Column(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: map,
                ),
              ),
              if (line != null)
                Row(
                  children: [
                    const Icon(Icons.replay),
                    Expanded(
                      child: Slider(
                        key: const ValueKey('replay-slider'),
                        value: _pos,
                        onChanged: (v) => setState(() => _pos = v),
                      ),
                    ),
                    Text(
                      '${km(at)} km',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: c.ink,
                      ),
                    ),
                  ],
                ),
            ],
          );
          final details = [
            Text(_date(r.start), style: TextStyle(fontSize: 16, color: c.sub)),
            if (r.mockLocation)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(
                  'Recorded with a mock-location app',
                  style: TextStyle(color: Color(0xFFC62828)),
                ),
              ),
            if (r.pointsDropped)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(
                  'Phone storage was nearly full: part of the track was not saved.',
                  style: TextStyle(color: Color(0xFFC62828)),
                ),
              ),
            const SizedBox(height: 8),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: wide ? 3 : 2,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 2.2,
              children: stats,
            ),
            const SizedBox(height: 8),
            SectionLabel(
              r.stops.isEmpty ? 'No stops' : '${r.stops.length} stops',
            ),
            if (r.stops.isNotEmpty)
              CardBox(
                child: Column(
                  children: [
                    for (final (i, s) in r.stops.indexed)
                      PlaceRow(
                        icon: Icons.local_cafe_outlined,
                        title: s.label ?? s.placeName ?? 'Stop ${i + 1}',
                        subtitle:
                            '${DashboardScreen.hhmm(s.start)} · tap to rename',
                        trailing: span(s.duration.inSeconds.toDouble()),
                        divider: i < r.stops.length - 1,
                        onTap: () => _relabel(i),
                      ),
                  ],
                ),
              ),
          ];
          if (wide) {
            return Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: replay,
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(12),
                    children: details,
                  ),
                ),
              ],
            );
          }
          return ListView(
            padding: const EdgeInsets.all(12),
            children: [
              SizedBox(height: box.maxHeight * 0.42, child: replay),
              const SizedBox(height: 8),
              ...details,
            ],
          );
        },
      ),
    );
  }
}
