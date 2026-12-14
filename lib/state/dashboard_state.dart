import 'dart:async';

import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../core/heat_watchdog.dart';
import '../core/trip_meter.dart';
import '../services/navigation_launcher.dart';
import '../services/platform_bridge.dart';

enum GpsStatus { starting, ok, noPermission, deniedForever, serviceOff }

class DashboardState extends ChangeNotifier with WidgetsBindingObserver {
  DashboardState({PlatformBridge? bridge, Battery? battery})
    : bridge = bridge ?? PlatformBridge(),
      _battery = battery ?? Battery();

  final PlatformBridge bridge;
  final Battery _battery;
  final TripMeter trip = TripMeter();
  final HeatWatchdog _heat = HeatWatchdog();

  // Live values
  double speedKmh = 0;
  GpsStatus gps = GpsStatus.starting;
  DateTime now = DateTime.now();
  int batteryPercent = 100;
  bool charging = false;
  HeatLevel heat = HeatLevel.normal;
  MediaInfo? media;
  bool mediaAccess = false;

  // Settings (persisted)
  TravelMode travelMode = TravelMode.twoWheeler;
  bool nightMode = false;
  bool rainLock = false;

  /// Minimal riding view (gauge + essentials). Entered when moving or by
  /// tapping the speed tile; "More" returns to the tiles and stays there
  /// until the bike has been still for a minute.
  bool ridingView = false;
  bool _suppressAuto = false;
  DateTime? _stillSince;
  String homeNumber = '';
  String lastDestination = '';

  SharedPreferences? _prefs;
  StreamSubscription<Position>? _posSub;
  Timer? _clock, _slow;
  bool _slowGps = false;
  double? _lastBrightness;

  Future<void> start() async {
    WidgetsBinding.instance.addObserver(this);
    _prefs = await SharedPreferences.getInstance();
    travelMode = TravelMode.values[_prefs!.getInt('travelMode') ?? 0];
    nightMode = _prefs!.getBool('night') ?? false;
    homeNumber = _prefs!.getString('home') ?? '';
    lastDestination = _prefs!.getString('dest') ?? '';
    await WakelockPlus.enable();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      now = DateTime.now();
      notifyListeners();
    });
    _slow = Timer.periodic(const Duration(seconds: 5), (_) => _pollSlow());
    await _pollSlow();
    await _startGps();
    notifyListeners();
  }

  Future<void> _pollSlow() async {
    try {
      batteryPercent = await _battery.batteryLevel;
      charging = (await _battery.batteryState) == BatteryState.charging;
    } catch (_) {}
    final level = _heat.update(
      thermalStatus: await bridge.thermalStatus(),
      batteryTempC: await bridge.batteryTempC(),
    );
    if (level != heat) await _applyHeat(level);
    mediaAccess = await bridge.hasMediaAccess();
    media = mediaAccess ? await bridge.mediaInfo() : null;
    notifyListeners();
  }

  Future<void> _applyHeat(HeatLevel level) async {
    final rising = level.index > heat.index;
    heat = level;
    final brightness = switch (level) {
      HeatLevel.normal => -1.0,
      HeatLevel.warm || HeatLevel.hot => 0.4,
      HeatLevel.critical => 0.05,
    };
    if (brightness != _lastBrightness) {
      _lastBrightness = brightness;
      await bridge.setBrightness(brightness);
    }
    // Warm and above: GPS updates less often.
    final slow = level != HeatLevel.normal;
    if (slow != _slowGps) {
      _slowGps = slow;
      await _startGps();
    }
    if (rising && level.index >= HeatLevel.hot.index) {
      await bridge.speak(
        level == HeatLevel.critical
            ? 'Phone critically hot. Stop riding and let it cool.'
            : 'Phone is hot. Unplug the charger and shade the phone.',
      );
    }
  }

  Future<void> _startGps() async {
    await _startGpsInner();
    notifyListeners();
  }

  /// Called when the rider taps the GPS banner.
  Future<void> fixGps() async {
    switch (gps) {
      case GpsStatus.deniedForever:
        await Geolocator.openAppSettings();
      case GpsStatus.serviceOff:
        await Geolocator.openLocationSettings();
      default:
        await _startGps(); // asks for permission again
    }
  }

  /// Back from system settings or a permission dialog: retry if GPS isn't running.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && gps != GpsStatus.ok) {
      _startGps();
    }
  }

  Future<void> _startGpsInner() async {
    await _posSub?.cancel();
    if (!await Geolocator.isLocationServiceEnabled()) {
      gps = GpsStatus.serviceOff;
      notifyListeners();
      return;
    }
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.deniedForever) {
      gps = GpsStatus.deniedForever;
      return;
    }
    if (perm == LocationPermission.denied) {
      gps = GpsStatus.noPermission;
      return;
    }
    gps = GpsStatus.ok;
    _posSub =
        Geolocator.getPositionStream(
          locationSettings: AndroidSettings(
            accuracy: LocationAccuracy.best,
            distanceFilter: 0,
            intervalDuration: Duration(seconds: _slowGps ? 3 : 1),
          ),
        ).listen(
          _onPosition,
          onError: (_) {
            gps = GpsStatus.serviceOff;
            notifyListeners();
          },
        );
  }

  void _onPosition(Position p) {
    final ms = p.speed < 0 ? 0.0 : p.speed;
    speedKmh = ms * 3.6;
    trip.addFix(p.latitude, p.longitude, ms, p.accuracy);
    _updateRidingView();
    notifyListeners();
  }

  void _updateRidingView() {
    if (speedKmh > 5) {
      _stillSince = null;
      if (!ridingView && !_suppressAuto) ridingView = true;
    } else if (speedKmh < 1) {
      _stillSince ??= DateTime.now();
      if (DateTime.now().difference(_stillSince!) >
          const Duration(minutes: 1)) {
        ridingView = false;
        _suppressAuto = false;
      }
    }
  }

  // --- actions ---
  void enterRidingView() {
    ridingView = true;
    _suppressAuto = false;
    notifyListeners();
  }

  void exitRidingView() {
    ridingView = false;
    _suppressAuto = true;
    notifyListeners();
  }

  void resetTrip() {
    trip.reset();
    notifyListeners();
  }

  Future<void> setTravelMode(TravelMode m) async {
    travelMode = m;
    await _prefs?.setInt('travelMode', m.index);
    notifyListeners();
  }

  Future<void> toggleNight() async {
    nightMode = !nightMode;
    await _prefs?.setBool('night', nightMode);
    notifyListeners();
  }

  void setRainLock(bool v) {
    rainLock = v;
    notifyListeners();
  }

  Future<void> setHomeNumber(String v) async {
    homeNumber = v.trim();
    await _prefs?.setString('home', homeNumber);
    notifyListeners();
  }

  Future<bool> navigateTo(String dest) async {
    lastDestination = dest;
    await _prefs?.setString('dest', dest);
    return NavigationLauncher.navigate(dest, travelMode);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _posSub?.cancel();
    _clock?.cancel();
    _slow?.cancel();
    WakelockPlus.disable();
    bridge.setBrightness(-1);
    super.dispose();
  }
}
