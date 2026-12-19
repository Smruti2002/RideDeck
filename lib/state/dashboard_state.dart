import 'dart:async';

import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../core/fix.dart';
import '../core/geo.dart';
import '../core/heat_watchdog.dart';
import '../core/sun.dart';
import '../core/trip_meter.dart';
import '../services/navigation_launcher.dart';
import '../services/platform_bridge.dart';

enum GpsStatus { starting, ok, noPermission, deniedForever, serviceOff }

class DashboardState extends ChangeNotifier with WidgetsBindingObserver {
  DashboardState({
    PlatformBridge? bridge,
    Battery? battery,
    this.positionOverride,
  }) : bridge = bridge ?? PlatformBridge(),
       _battery = battery ?? Battery();

  /// Replaces the GPS with another source of fixes (simulated rides in
  /// integration tests). Permission checks are skipped.
  final Stream<Fix>? positionOverride;

  final PlatformBridge bridge;
  final Battery _battery;
  final TripMeter trip = TripMeter();
  final HeatWatchdog _heat = HeatWatchdog();

  // Live values
  double speedKmh = 0;

  /// Last good fix, or null before the first one.
  Fix? lastFix;
  final _fixes = StreamController<Fix>.broadcast();

  /// Every GPS fix, for the navigation controller.
  Stream<Fix> get fixes => _fixes.stream;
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

  /// Switch to the night theme by itself at sunset and back at sunrise.
  bool autoNight = true;
  bool rainLock = false;

  /// Minimal riding view (gauge + essentials). Entered when moving or by
  /// tapping the speed tile; "More" returns to the tiles and stays there
  /// until the bike has been still for a minute.
  bool ridingView = false;
  bool _suppressAuto = false;
  DateTime? _stillSince;
  String homeNumber = '';

  /// The phone has no screen lock and the rider hasn't dismissed the hint.
  bool screenLockHint = false;
  String lastDestination = '';

  SharedPreferences? _prefs;
  StreamSubscription<dynamic>? _posSub;
  Timer? _clock, _slow;
  bool _slowGps = false;
  bool _lowBatteryGps = false;

  /// A ride is recording: GPS runs in a foreground service with a
  /// notification, so it keeps going with the screen locked (SDD: no
  /// background location permission).
  bool recording = false;
  double? _lastBrightness;

  Future<void> start() async {
    WidgetsBinding.instance.addObserver(this);
    _prefs = await SharedPreferences.getInstance();
    travelMode = TravelMode.values[_prefs!.getInt('travelMode') ?? 0];
    nightMode = _prefs!.getBool('night') ?? false;
    autoNight = _prefs!.getBool('autoNight') ?? true;
    homeNumber = _prefs!.getString('home') ?? '';
    lastDestination = _prefs!.getString('dest') ?? '';
    if (!(_prefs!.getBool('screenLockHintDone') ?? false)) {
      screenLockHint = (await bridge.isDeviceSecure()) == false;
    }
    await WakelockPlus.enable();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      now = DateTime.now();
      if (now.second == 0) _applyAutoNight();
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
    // Battery under 15%: GPS every 2 s instead of every second.
    final low = batteryPercent < 15 && !charging;
    if (low != _lowBatteryGps) {
      _lowBatteryGps = low;
      if (gps == GpsStatus.ok) await _startGps();
    }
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
    if (positionOverride != null) {
      gps = GpsStatus.ok;
      _posSub = positionOverride!.listen(onFix);
      return;
    }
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
            intervalDuration: Duration(
              seconds: _slowGps ? 3 : (_lowBatteryGps ? 2 : 1),
            ),
            foregroundNotificationConfig: recording
                ? const ForegroundNotificationConfig(
                    notificationTitle: 'RideDeck is recording your ride',
                    notificationText:
                        'Location is used only while this ride records.',
                    notificationChannelName: 'Ride recording',
                    setOngoing: true,
                    enableWakeLock: true,
                  )
                : null,
          ),
        ).listen(
          _onPosition,
          onError: (_) {
            gps = GpsStatus.serviceOff;
            notifyListeners();
          },
        );
  }

  void _onPosition(Position p) => onFix(
    Fix(
      point: GeoPoint(p.latitude, p.longitude),
      time: p.timestamp,
      speedMs: p.speed < 0 ? 0.0 : p.speed,
      headingDeg: p.heading < 0 ? (lastFix?.headingDeg ?? 0) : p.heading,
      accuracyM: p.accuracy,
      altitudeM: p.altitude == 0 && p.altitudeAccuracy == 0 ? null : p.altitude,
      mocked: p.isMocked,
    ),
  );

  /// Takes one fix from the GPS or a simulated source.
  void onFix(Fix f) {
    // Below walking pace the GPS heading is noise; keep the last one.
    final heading = f.speedMs < 1.5 && lastFix != null
        ? lastFix!.headingDeg
        : f.headingDeg;
    final first = lastFix == null;
    lastFix = Fix(
      point: f.point,
      time: f.time,
      speedMs: f.speedMs,
      headingDeg: heading,
      accuracyM: f.accuracyM,
      altitudeM: f.altitudeM,
      mocked: f.mocked,
    );
    speedKmh = f.speedKmh;
    trip.addFix(f.point.lat, f.point.lng, f.speedMs, f.accuracyM);
    _updateRidingView();
    if (first) _applyAutoNight();
    _fixes.add(lastFix!);
    notifyListeners();
  }

  void _applyAutoNight() {
    final f = lastFix;
    if (!autoNight || f == null) return;
    final dark = isDark(now, f.point.lat, f.point.lng);
    if (dark != nightMode) nightMode = dark;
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

  /// Moves GPS into (or out of) the recording foreground service.
  Future<void> setRecording(bool on) async {
    if (recording == on) return;
    recording = on;
    if (on) await bridge.askNotificationPermission();
    if (gps == GpsStatus.ok && positionOverride == null) await _startGps();
    notifyListeners();
  }

  Future<void> dismissScreenLockHint() async {
    screenLockHint = false;
    await _prefs?.setBool('screenLockHintDone', true);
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
    // Choosing a theme by hand turns the sunset switch off.
    autoNight = false;
    await _prefs?.setBool('night', nightMode);
    await _prefs?.setBool('autoNight', false);
    notifyListeners();
  }

  Future<void> setAutoNight(bool v) async {
    autoNight = v;
    await _prefs?.setBool('autoNight', v);
    _applyAutoNight();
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
    _fixes.close();
    WakelockPlus.disable();
    bridge.setBrightness(-1);
    super.dispose();
  }
}
