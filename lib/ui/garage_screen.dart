import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/fuel/bike.dart';
import '../core/geo.dart';
import '../state/dashboard_state.dart';
import '../state/garage_state.dart';
import 'dashboard_screen.dart';
import 'theme.dart';
import 'widgets.dart';

/// A form on its own page, so every field stays reachable with the keyboard
/// up in landscape (dialogs with several fields overflowed there).
class FormScreen extends StatefulWidget {
  const FormScreen({
    super.key,
    required this.title,
    required this.fields,
    this.switchLabel,
    this.switchValue = false,
    this.choices,
    this.choice,
  });

  final String title;

  /// (label, initial text, number keyboard)
  final List<(String, String, bool)> fields;
  final String? switchLabel;
  final bool switchValue;
  final List<String>? choices;
  final String? choice;

  @override
  State<FormScreen> createState() => _FormScreenState();
}

/// What a [FormScreen] returns.
class FormResult {
  const FormResult(this.values, this.switchValue, this.choice);
  final List<String> values;
  final bool switchValue;
  final String? choice;

  double? number(int i) => double.tryParse(values[i].replaceAll(',', '.'));
}

class _FormScreenState extends State<FormScreen> {
  late final _ctl = [
    for (final f in widget.fields) TextEditingController(text: f.$2),
  ];
  late bool _switch = widget.switchValue;
  late String? _choice = widget.choice;

  @override
  void dispose() {
    for (final c in _ctl) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.title),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: FilledButton(
            key: const ValueKey('form-save'),
            onPressed: () => Navigator.pop(
              context,
              FormResult(
                [for (final c in _ctl) c.text.trim()],
                _switch,
                _choice,
              ),
            ),
            child: const Text('Save'),
          ),
        ),
      ],
    ),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (widget.choices != null)
          Wrap(
            spacing: 8,
            children: [
              for (final ch in widget.choices!)
                ChoiceChip(
                  label: Text(ch, style: const TextStyle(fontSize: 17)),
                  selected: _choice == ch,
                  onSelected: (_) => setState(() => _choice = ch),
                ),
            ],
          ),
        for (final (i, f) in widget.fields.indexed)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: TextField(
              key: ValueKey('form-field-$i'),
              controller: _ctl[i],
              keyboardType: f.$3
                  ? const TextInputType.numberWithOptions(decimal: true)
                  : TextInputType.text,
              decoration: InputDecoration(labelText: f.$1),
              style: const TextStyle(fontSize: 18),
            ),
          ),
        if (widget.switchLabel != null)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(widget.switchLabel!),
            value: _switch,
            onChanged: (v) => setState(() => _switch = v),
          ),
      ],
    ),
  );
}

/// Bike profile, fuel and mileage log, service reminders, parking spot.
class GarageScreen extends StatelessWidget {
  const GarageScreen({super.key});

  static Future<FormResult?> _form(BuildContext context, FormScreen f) =>
      Navigator.of(
        context,
      ).push<FormResult>(MaterialPageRoute(builder: (_) => f));

  static Future<void> editBike(BuildContext context) async {
    final g = context.read<GarageState>();
    final b = g.bike;
    final r = await _form(
      context,
      FormScreen(
        title: 'Your bike',
        choices: [for (final t in BikeType.values) t.label],
        choice: b.type.label,
        fields: [
          ('Name', b.name, false),
          ('Tank size (litres)', _n(b.tankL), true),
          ('Reserve (litres)', _n(b.reserveL), true),
          ('Odometer now (km)', b.odometerKm.round().toString(), true),
        ],
      ),
    );
    if (r == null) return;
    await g.saveBike(
      Bike(
        name: r.values[0].isEmpty ? 'My bike' : r.values[0],
        type: BikeType.values.firstWhere(
          (t) => t.label == r.choice,
          orElse: () => b.type,
        ),
        tankL: r.number(1) ?? b.tankL,
        reserveL: r.number(2) ?? b.reserveL,
        odometerKm: r.number(3) ?? b.odometerKm,
      ),
    );
  }

  static Future<void> addFuel(BuildContext context) async {
    final g = context.read<GarageState>();
    final r = await _form(
      context,
      FormScreen(
        title: 'Fuel fill',
        fields: [
          ('Odometer (km)', g.bike.odometerKm.round().toString(), true),
          ('Litres', '', true),
          ('Cost (optional)', '', true),
        ],
        switchLabel: 'Filled the tank to full',
        switchValue: true,
      ),
    );
    final odo = r?.number(0), l = r?.number(1);
    if (r == null || odo == null || l == null || l <= 0) return;
    await g.addFuel(
      odometerKm: odo,
      litres: l,
      cost: r.number(2),
      fullTank: r.switchValue,
    );
  }

  /// "Tank is about …": Full, ¾, ½, ¼, Reserve. Corrects the fuel range
  /// when the rider knows better than the estimate.
  static Future<void> setTank(BuildContext context) async {
    final g = context.read<GarageState>();
    const options = [
      ('Full', 1.0),
      ('¾', 0.75),
      ('½', 0.5),
      ('¼', 0.25),
      ('Reserve', 0.12),
    ];
    final f = await showModalBottomSheet<double>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Tank is about',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (label, v) in options)
                    SizedBox(
                      height: 64,
                      child: FilledButton.tonal(
                        key: ValueKey('tank-$label'),
                        onPressed: () => Navigator.pop(sheet, v),
                        child: Text(
                          label,
                          style: const TextStyle(fontSize: 22),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (f != null) await g.setTankFraction(f);
  }

  static Future<void> addReminder(BuildContext context) async {
    final g = context.read<GarageState>();
    final r = await _form(
      context,
      const FormScreen(
        title: 'Service reminder',
        fields: [
          ('What (e.g. Engine oil)', '', false),
          ('Every … km (optional)', '', true),
          ('Every … days (optional)', '', true),
        ],
      ),
    );
    if (r == null || r.values[0].isEmpty) return;
    final k = r.number(1)?.round(), d = r.number(2)?.round();
    if (k == null && d == null) return;
    await g.addReminder(r.values[0], everyKm: k, everyDays: d);
  }

  static String _n(double v) =>
      v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    final g = context.watch<GarageState>();
    final s = context.watch<DashboardState>();
    final c = RideColors.of(context);
    final b = g.bike;
    final now = s.now;
    return Scaffold(
      appBar: AppBar(title: const Text('Bike and fuel')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          const SectionLabel('Bike'),
          CardBox(
            child: PlaceRow(
              key: const ValueKey('bike-row'),
              icon: b.type == BikeType.scooter
                  ? Icons.electric_moped
                  : Icons.two_wheeler,
              title: g.hasBike ? b.name : 'Set up your bike',
              subtitle: g.hasBike
                  ? '${b.type.label} · ${_n(b.tankL)} l tank · ${b.odometerKm.round()} km'
                  : 'Tank size and odometer, for fuel range and reminders',
              divider: false,
              onTap: () => editBike(context),
            ),
          ),
          const SectionLabel('Fuel and mileage'),
          CardBox(
            child: Column(
              children: [
                PlaceRow(
                  key: const ValueKey('tank-row'),
                  icon: Icons.speed,
                  title: g.rangeKm() == null
                      ? 'How full is the tank?'
                      : 'Range about ${g.rangeKm()!.round()} km',
                  subtitle: g.tank.leftL == null
                      ? 'Tap to set, so RideDeck can warn before you run dry'
                      : '${_n(g.tank.leftL!)} l of ${_n(b.tankL)} l left · tap to correct',
                  onTap: () => setTank(context),
                ),
                PlaceRow(
                  key: const ValueKey('add-fuel'),
                  icon: Icons.local_gas_station,
                  title: 'Add a fill',
                  subtitle: g.kmplLearned
                      ? 'Your bike does ${g.kmpl.toStringAsFixed(1)} km/l'
                      : 'Using ${g.kmpl.round()} km/l until 2 full-tank fills',
                  divider: g.fuelLog.isNotEmpty,
                  onTap: () => addFuel(context),
                ),
                for (final (i, e) in g.fuelLog.reversed.take(10).indexed)
                  PlaceRow(
                    icon: Icons.receipt_long,
                    title:
                        '${_n(e.litres)} l at ${e.odometerKm.round()} km${e.fullTank ? '' : ' (part fill)'}',
                    subtitle:
                        '${e.date.day}/${e.date.month}/${e.date.year}${e.cost == null ? '' : ' · ₹${e.cost!.round()}'} · hold to delete',
                    divider: i < g.fuelLog.take(10).length - 1,
                    onTap: () {},
                    onLongPress: () => g.removeFuel(e.id),
                  ),
              ],
            ),
          ),
          const SectionLabel('Service reminders'),
          CardBox(
            child: Column(
              children: [
                for (final r in g.reminders)
                  PlaceRow(
                    icon: r.isDue(b.odometerKm, now)
                        ? Icons.warning_amber
                        : Icons.build_outlined,
                    title: r.name,
                    subtitle:
                        '${r.status(b.odometerKm, now)} · tap when done, hold to remove',
                    onTap: () async {
                      await g.markServiced(r.id);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('${r.name} marked done')),
                        );
                      }
                    },
                    onLongPress: () => g.removeReminder(r.id),
                  ),
                PlaceRow(
                  icon: Icons.add,
                  title: 'Add a reminder',
                  divider: false,
                  onTap: () => addReminder(context),
                ),
              ],
            ),
          ),
          const SectionLabel('Parking spot'),
          CardBox(
            child: g.parking == null
                ? PlaceRow(
                    icon: Icons.local_parking,
                    title: 'Save parking spot here',
                    subtitle: 'Saved by itself when a ride ends',
                    divider: false,
                    onTap: () {
                      final f = s.lastFix;
                      if (f != null) g.park(f.point);
                    },
                  )
                : ParkingRow(spot: g.parking!, here: s.lastFix?.point),
          ),
          const SizedBox(height: 12),
          Text(
            'Odometer is an estimate: your last reading plus rides recorded '
            'since. Each fuel fill resets it to the reading you type.',
            style: TextStyle(color: c.sub),
          ),
        ],
      ),
    );
  }
}

/// "Bike parked 2 h ago · 350 m away", tap to walk there.
class ParkingRow extends StatelessWidget {
  const ParkingRow({super.key, required this.spot, this.here});
  final ParkingSpot spot;
  final GeoPoint? here;

  static Uri walkUri(GeoPoint p) => Uri.https('www.google.com', '/maps/dir/', {
    'api': '1',
    'destination': '${p.lat},${p.lng}',
    'travelmode': 'walking',
  });

  @override
  Widget build(BuildContext context) {
    final ago = DateTime.now().difference(spot.time);
    final agoText = ago.inMinutes < 60
        ? '${ago.inMinutes} min ago'
        : ago.inHours < 48
        ? '${ago.inHours} h ago'
        : '${ago.inDays} days ago';
    final away = here == null
        ? ''
        : ' · ${_dist(distanceM(here!, spot.point))}';
    return PlaceRow(
      key: const ValueKey('parking-row'),
      icon: Icons.local_parking,
      title: 'Bike parked $agoText',
      subtitle:
          'at ${DashboardScreen.hhmm(spot.time)}$away · tap to walk there, hold to clear',
      divider: false,
      onTap: () =>
          launchUrl(walkUri(spot.point), mode: LaunchMode.externalApplication),
      onLongPress: () => context.read<GarageState>().clearParking(),
    );
  }

  static String _dist(double m) => m < 1000
      ? '${(m / 10).round() * 10} m away'
      : '${(m / 1000).toStringAsFixed(1)} km away';
}
