import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/fix.dart';
import '../core/fuel/fuel_range.dart';
import '../core/geo.dart';
import '../core/ids.dart';
import '../core/safety/checkin.dart';
import '../core/safety/crash_detector.dart';
import '../core/safety/places.dart';
import '../core/safety/rest_stops.dart';
import '../core/safety/sos.dart';
import '../services/platform_bridge.dart';
import '../services/ride/ride_store.dart';

enum ContactGets { sos, checkIn, both }

/// Someone the rider chose to tell. Name and number only, kept on the phone
/// and used only for these texts (SDD, Security risk 10).
class EmergencyContact {
  EmergencyContact({
    required this.name,
    required this.number,
    this.gets = ContactGets.both,
  });
  String name, number;
  ContactGets gets;

  bool get sos => gets != ContactGets.checkIn;
  bool get checkIn => gets != ContactGets.sos;

  Map<String, dynamic> toJson() => {
    'name': name,
    'number': number,
    'gets': gets.name,
  };
  factory EmergencyContact.fromJson(Map<String, dynamic> j) => EmergencyContact(
    name: j['name'] as String? ?? '',
    number: j['number'] as String? ?? '',
    gets: ContactGets.values.asNameMap()[j['gets']] ?? ContactGets.both,
  );
}

/// Shown on the emergency screen, readable by a bystander.
class MedicalId {
  MedicalId({
    this.bloodGroup = '',
    this.allergies = '',
    this.conditions = '',
    this.emergencyContact = '',
    this.onLockScreen = true,
  });
  String bloodGroup, allergies, conditions, emergencyContact;
  bool onLockScreen;

  bool get isEmpty =>
      bloodGroup.isEmpty &&
      allergies.isEmpty &&
      conditions.isEmpty &&
      emergencyContact.isEmpty;

  Map<String, dynamic> toJson() => {
    'bloodGroup': bloodGroup,
    'allergies': allergies,
    'conditions': conditions,
    'emergencyContact': emergencyContact,
    'onLockScreen': onLockScreen,
  };
  factory MedicalId.fromJson(Map<String, dynamic> j) => MedicalId(
    bloodGroup: j['bloodGroup'] as String? ?? '',
    allergies: j['allergies'] as String? ?? '',
    conditions: j['conditions'] as String? ?? '',
    emergencyContact: j['emergencyContact'] as String? ?? '',
    onLockScreen: j['onLockScreen'] as bool? ?? true,
  );
}

enum CheckInMode { always, ask }

enum TextState { sending, sent, waiting, failed }

/// One SMS to one number. Android reports whether it reached the network;
/// with no service it fails and is tried again every minute for 2 hours.
class OutgoingText {
  OutgoingText(this.id, this.to, this.body, this.created);
  final String id, to, body;
  final DateTime created;
  DateTime? lastTry, sentAt;
  int attempts = 0;
  TextState state = TextState.sending;
}

/// One accelerometer reading, m/s² with gravity.
typedef AccelSample = ({DateTime t, double x, double y, double z});

/// What the riding screen's alert slot can show from the safety kit.
enum SafetyAlert { range, rest }

/// The solo safety and range kit (SDD, M2b): home-safe check-in timer,
/// crash detection and SOS by SMS, manual SOS, emergency screen, fuel range
/// and next-pump warning, break reminders, Food + WC. Everything that texts
/// anyone is off until the rider adds contacts and turns it on.
class SafetyController extends ChangeNotifier {
  SafetyController({
    required this.store,
    required this.bridge,
    required Stream<Fix> fixes,
    this.accel,
    this.recording,
    this.currentStopStart,
    this.ridingSinceStopS,
    this.speak,
    DateTime Function()? clock,
    bool startTicker = true,
  }) : _clock = clock ?? DateTime.now {
    _fixSub = fixes.listen(onFix);
    bridge.onSmsResult(onSmsResult);
    if (startTicker) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) => tick());
    }
  }

  final RideStore store;
  final PlatformBridge bridge;

  /// Accelerometer stream, opened only while crash detection is armed-able.
  final Stream<AccelSample> Function()? accel;

  /// Whether a ride is recording (crash detection arms only then).
  final bool Function()? recording;

  /// Start of the stop the rider is in now, if any (check-in push-back).
  final DateTime? Function()? currentStopStart;

  /// Seconds ridden since the last stop (break reminders).
  final double Function()? ridingSinceStopS;
  final Future<void> Function(String text)? speak;
  final DateTime Function() _clock;
  late final StreamSubscription<Fix> _fixSub;
  Timer? _ticker;
  StreamSubscription<AccelSample>? _accelSub;

  // --- settings ---
  String riderName = '';
  List<EmergencyContact> contacts = [];
  MedicalId medical = MedicalId();
  bool checkInOn = false;
  CheckInMode checkInMode = CheckInMode.always;
  int bufferMin = 30;
  bool crashOn = false;
  bool reachedText = false;

  /// SEND_SMS granted; without it texts open a pre-filled SMS instead.
  bool smsAllowed = false;

  // --- live state ---
  Fix? lastFix;
  CheckIn? checkIn;
  final CrashDetector crash = CrashDetector();
  DateTime? crashCountdownUntil;
  static const crashCountdown = Duration(seconds: 30);
  final SosSchedule sos = SosSchedule();
  bool sosActive = false;
  String? sosKind;

  /// Shown on the emergency screen: what happened to the texts.
  String? sendStatus;

  /// Texts handed to Android, newest last; [_batch] is the latest send.
  final List<OutgoingText> outbox = [];
  List<OutgoingText> _batch = const [];
  static const retryEvery = Duration(minutes: 1);
  static const giveUpAfter = Duration(hours: 2);

  /// The emergency screen is open (SOS, crash, or the rider opened it).
  bool emergencyOpen = false;

  // Route context for fuel range, rest stops and breaks.
  List<CorridorPlace> _places = const [];
  List<RestStop> restStops = const [];
  double? _riderAlongM, _routeLengthM;
  RangeCheck? range;
  double? _rangeKm;
  bool _rangeDismissed = false;
  RangeLevel? _rangeWarnedAt;
  bool _rangeLow50Warned = false;
  bool breakDue = false;
  DateTime? _breakSnoozedUntil;
  static const breakAfter = Duration(hours: 2);

  DateTime? _stopSeen;

  String get name => riderName.trim().isEmpty ? 'The rider' : riderName.trim();
  List<String> get _sosNumbers => [
    for (final c in contacts)
      if (c.sos && c.number.trim().isNotEmpty) c.number.trim(),
  ];
  List<String> get _checkInNumbers => [
    for (final c in contacts)
      if (c.checkIn && c.number.trim().isNotEmpty) c.number.trim(),
  ];
  bool get canCheckIn => checkInOn && _checkInNumbers.isNotEmpty;
  bool get crashArmedSetting => crashOn && _sosNumbers.isNotEmpty;
  bool get crashCounting => crashCountdownUntil != null;
  int get crashSecondsLeft {
    final u = crashCountdownUntil;
    if (u == null) return 0;
    final ms = u.difference(_clock()).inMilliseconds;
    return (ms / 1000).ceil().clamp(0, crashCountdown.inSeconds);
  }

  bool get checkInAsking => checkIn?.status == CheckInStatus.asking;

  /// The one safety alert for the riding screen's slot, by priority (crash
  /// and SOS have their own full-screen views).
  SafetyAlert? get alert {
    if (range?.warning != null && !_rangeDismissed) return SafetyAlert.range;
    if (breakDue) return SafetyAlert.rest;
    return null;
  }

  Future<void> load() async {
    final j = await store.getJson('safety');
    if (j is Map) {
      final m = j.cast<String, dynamic>();
      riderName = m['riderName'] as String? ?? '';
      contacts = [
        for (final c in (m['contacts'] as List?) ?? const [])
          EmergencyContact.fromJson((c as Map).cast<String, dynamic>()),
      ];
      if (m['medical'] is Map) {
        medical = MedicalId.fromJson(
          (m['medical'] as Map).cast<String, dynamic>(),
        );
      }
      checkInOn = m['checkInOn'] as bool? ?? false;
      checkInMode =
          CheckInMode.values.asNameMap()[m['checkInMode']] ??
          CheckInMode.always;
      bufferMin = (m['bufferMin'] as num?)?.toInt() ?? 30;
      crashOn = m['crashOn'] as bool? ?? false;
      reachedText = m['reachedText'] as bool? ?? false;
    }
    final c = await store.getJson('checkIn');
    if (c is Map) {
      final ci = CheckIn.fromJson(c.cast<String, dynamic>());
      if (ci.active) checkIn = ci;
    }
    smsAllowed = await bridge.hasSmsPermission();
    _syncSensors();
    notifyListeners();
  }

  Future<void> save() async {
    await store.putJson('safety', {
      'riderName': riderName,
      'contacts': [for (final c in contacts) c.toJson()],
      'medical': medical.toJson(),
      'checkInOn': checkInOn,
      'checkInMode': checkInMode.name,
      'bufferMin': bufferMin,
      'crashOn': crashOn,
      'reachedText': reachedText,
    });
    _syncSensors();
    notifyListeners();
  }

  Future<void> _saveCheckIn() => store.putJson('checkIn', checkIn?.toJson());

  /// Turning on anything that texts asks for SEND_SMS once.
  Future<void> askSms() async {
    smsAllowed = await bridge.askSmsPermission();
    notifyListeners();
  }

  Future<void> setCheckInOn(bool v) async {
    checkInOn = v;
    if (v && !smsAllowed) await askSms();
    await save();
  }

  Future<void> setCrashOn(bool v) async {
    crashOn = v;
    if (v && !smsAllowed) await askSms();
    await save();
  }

  // --- texting ---

  Future<void> _text(List<String> to, String body) async {
    if (to.isEmpty) {
      sendStatus = 'No emergency contacts set up';
      notifyListeners();
      return;
    }
    if (smsAllowed || await bridge.hasSmsPermission()) {
      smsAllowed = true;
      final now = _clock();
      _batch = [for (final n in to) OutgoingText(newId(), n, body, now)];
      outbox
        ..addAll(_batch)
        ..removeWhere(
          (o) =>
              o.state == TextState.sent &&
              now.difference(o.created).inHours >= 24,
        );
      _updateStatus();
      await Future.wait(_batch.map(_send));
    } else {
      final opened = await bridge.openSmsComposer(to, body);
      sendStatus = opened
          ? 'Tap Send in your SMS app (RideDeck has no SMS permission).'
          : 'Could not open SMS. Call 112 if you can.';
    }
    debugPrint('safety text: $sendStatus');
    notifyListeners();
  }

  Future<void> _send(OutgoingText o) async {
    o
      ..lastTry = _clock()
      ..attempts += 1
      ..state = TextState.sending;
    final n = await bridge.sendSms([o.to], o.body, id: o.id);
    // Not even handed to Android (no SIM, an error): try again later.
    if (n == 0 && o.state == TextState.sending) o.state = TextState.waiting;
    _updateStatus();
    notifyListeners();
  }

  /// Android's verdict on one part of a text.
  void onSmsResult(String id, String to, int part, int parts, bool ok) {
    final i = outbox.indexWhere((o) => o.id == id && o.to == to);
    if (i < 0) return;
    final o = outbox[i];
    if (!ok) {
      if (o.state != TextState.failed) o.state = TextState.waiting;
    } else if (part >= parts - 1 && o.state == TextState.sending) {
      o
        ..state = TextState.sent
        ..sentAt = _clock();
    }
    _updateStatus();
    debugPrint('safety text: $sendStatus');
    notifyListeners();
  }

  void _updateStatus() {
    final b = _batch;
    if (b.isEmpty) return;
    int count(TextState s) => b.where((o) => o.state == s).length;
    String texts(int n) => '$n text${n == 1 ? '' : 's'}';
    final sent = count(TextState.sent),
        waiting = count(TextState.waiting),
        failed = count(TextState.failed),
        sending = count(TextState.sending);
    if (failed > 0) {
      sendStatus =
          'Could not send ${texts(failed)} in 2 hours. Call 112 if you can.';
    } else if (waiting > 0) {
      sendStatus =
          'No signal: ${texts(waiting)} waiting${sent > 0 ? ', $sent sent' : ''}. '
          'Trying again every minute. Call 112 if you can.';
    } else if (sending > 0) {
      sendStatus = 'Sending to ${b.length} contact${b.length == 1 ? '' : 's'}…';
    } else {
      final at = b.map((o) => o.sentAt!).reduce((a, c) => a.isAfter(c) ? a : c);
      sendStatus =
          'Text sent to $sent contact${sent == 1 ? '' : 's'} at ${_hhmm(at)}.';
    }
  }

  /// Texts that failed for lack of signal go again every minute.
  void _retryTexts(DateTime now) {
    for (final o in outbox) {
      if (o.state != TextState.waiting) continue;
      if (now.difference(o.created) >= giveUpAfter) {
        o.state = TextState.failed;
        _updateStatus();
        notifyListeners();
      } else if (now.difference(o.lastTry ?? o.created) >= retryEvery) {
        unawaited(_send(o));
      }
    }
  }

  static String _hhmm(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  /// A test text, from Settings, so the rider knows it works.
  Future<void> sendTest() => _text(
    [..._sosNumbers, ..._checkInNumbers].toSet().toList(),
    'RideDeck test from $name: you are an emergency contact. Nothing has happened.',
  );

  // --- check-in ---

  void startCheckIn({
    required String destinationName,
    required GeoPoint destination,
    required double etaS,
  }) {
    if (!canCheckIn) return;
    checkIn = CheckIn(
      destinationName: destinationName,
      destination: destination,
      start: _clock(),
      etaS: etaS,
      buffer: Duration(minutes: bufferMin),
    );
    unawaited(_saveCheckIn());
    notifyListeners();
  }

  void extendCheckIn(Duration d) {
    final c = checkIn;
    if (c == null) return;
    c.extend(d, _clock());
    unawaited(bridge.stopAlarm());
    unawaited(_saveCheckIn());
    notifyListeners();
  }

  Future<void> imSafe() async {
    final c = checkIn;
    if (c == null) return;
    c.imSafe();
    await bridge.stopAlarm();
    checkIn = null;
    await _saveCheckIn();
    notifyListeners();
  }

  /// The ride ended at [at]. Returns true if the check-in is still running
  /// (ended away from the destination): the app then asks the rider.
  Future<bool> onRideEnded(GeoPoint? at) async {
    crash.recording = false;
    _syncSensors();
    final c = checkIn;
    if (c == null || !c.active) return false;
    if (c.endRideAt(at)) {
      if (reachedText) {
        await _text(
          _checkInNumbers,
          SosText.reached(name, c.destinationName, _clock()),
        );
      }
      checkIn = null;
      await _saveCheckIn();
      notifyListeners();
      return false;
    }
    return true;
  }

  // --- crash and SOS ---

  void _syncSensors() {
    final want = crashArmedSetting && (recording?.call() ?? false);
    crash.recording = recording?.call() ?? false;
    if (want && _accelSub == null && accel != null) {
      _accelSub = accel!().listen((s) {
        if (crash.onAccel(s.t, s.x, s.y, s.z)) _startCrashCountdown();
      });
    } else if (!want && _accelSub != null) {
      _accelSub!.cancel();
      _accelSub = null;
    }
  }

  /// The ride started or stopped recording.
  void onRecordingChanged() => _syncSensors();

  void _startCrashCountdown() {
    if (crashCounting || sosActive) return;
    crashCountdownUntil = _clock().add(crashCountdown);
    unawaited(bridge.startAlarm());
    unawaited(bridge.setShowWhenLocked(true));
    unawaited(speak?.call('Crash detected. Tap cancel if you are OK.'));
    notifyListeners();
  }

  /// For tests and the emulator gate: what the detector would do.
  void simulateCrash() => _startCrashCountdown();

  Future<void> cancelCrash() async {
    crashCountdownUntil = null;
    crash.reset();
    await bridge.stopAlarm();
    if (!emergencyOpen) await bridge.setShowWhenLocked(false);
    notifyListeners();
  }

  /// Manual SOS (after the 3-second hold) or an unanswered crash alarm.
  Future<void> triggerSos({bool fromCrash = false}) async {
    final now = _clock();
    crashCountdownUntil = null;
    emergencyOpen = true;
    await bridge.setShowWhenLocked(true);
    if (!sos.start(now)) {
      sendStatus =
          'SOS was sent at ${_hhmm(sos.burstAt!)}. Location updates keep going every 5 minutes.';
      sosActive = true;
      notifyListeners();
      return;
    }
    sosActive = true;
    sosKind = fromCrash ? 'crash' : 'manual';
    notifyListeners();
    final at = lastFix?.point;
    await _text(
      _sosNumbers,
      fromCrash ? SosText.crash(name, at, now) : SosText.manual(name, at, now),
    );
  }

  /// "I'm OK": stops the alarm and the updates, and tells contacts.
  Future<void> imOk() async {
    final wasSos = sosActive;
    sosActive = false;
    sos.stop();
    crashCountdownUntil = null;
    crash.reset();
    await bridge.stopAlarm();
    if (wasSos) await _text(_sosNumbers, SosText.ok(name, _clock()));
    notifyListeners();
  }

  void openEmergency() {
    emergencyOpen = true;
    if (medical.onLockScreen) unawaited(bridge.setShowWhenLocked(true));
    notifyListeners();
  }

  void closeEmergency() {
    emergencyOpen = false;
    if (!sosActive) unawaited(bridge.setShowWhenLocked(false));
    notifyListeners();
  }

  // --- route context: fuel range, rest stops, breaks ---

  /// Called by the app whenever the route, pack or position changes.
  void updateRoute({
    List<CorridorPlace>? places,
    double? riderAlongM,
    double? routeLengthM,
    double? rangeKm,
  }) {
    final changedPlaces = !identical(places, _places) && places != null;
    if (changedPlaces) {
      _places = places;
      restStops = pickRestStops(places);
    }
    if (places == null && _places.isNotEmpty) {
      _places = const [];
      restStops = const [];
    }
    _riderAlongM = riderAlongM;
    _routeLengthM = routeLengthM;
    _rangeKm = rangeKm;
    _checkRange();
  }

  List<CorridorPlace> get places => _places;

  void _checkRange() {
    final along = _riderAlongM;
    final r = along == null && _places.isEmpty
        ? checkRange(rangeKm: _rangeKm, placesAlong: const [], riderAlongM: 0)
        : checkRange(
            rangeKm: _rangeKm,
            placesAlong: _places,
            riderAlongM: along ?? 0,
            routeLengthM: _routeLengthM,
          );
    final prev = range;
    range = r;
    // Speak a new warning once; warn again when range drops under 50 km.
    final low50 = (r.rangeKm ?? 999) < 50;
    final newLevel = r.warning != null && _rangeWarnedAt != r.level;
    final again = low50 && !_rangeLow50Warned;
    if (r.warning != null && (newLevel || again)) {
      _rangeDismissed = false;
      _rangeWarnedAt = r.level;
      if (low50) _rangeLow50Warned = true;
      unawaited(speak?.call(r.warning!));
    }
    if (r.warning == null) _rangeWarnedAt = null;
    if (prev?.level != r.level) notifyListeners();
  }

  void dismissRange() {
    _rangeDismissed = true;
    notifyListeners();
  }

  /// The next good rest stop ahead, for the break reminder.
  FoodStopPick? get nextRest {
    final along = _riderAlongM;
    if (along == null || restStops.isEmpty) return null;
    final p = pickFoodStop(restStops, along);
    return p.stop == null ? null : p;
  }

  void snoozeBreak() {
    breakDue = false;
    _breakSnoozedUntil = _clock().add(const Duration(minutes: 30));
    notifyListeners();
  }

  // --- ticking ---

  void onFix(Fix f) {
    lastFix = f;
    crash.onSpeed(_clock(), f.speedKmh);
  }

  /// Once a second: check-in deadline, crash countdown, SOS updates, break.
  void tick() {
    final now = _clock();
    _retryTexts(now);
    final c = checkIn;
    if (c != null) {
      // A stop that just ended pushes the deadline back by its length.
      final stopStart = currentStopStart?.call();
      if (stopStart == null && _stopSeen != null) {
        c.pushBack(now.difference(_stopSeen!));
        unawaited(_saveCheckIn());
      }
      _stopSeen = stopStart;
      switch (c.tick(now)) {
        case CheckInAction.ask:
          unawaited(bridge.startAlarm());
          unawaited(bridge.setShowWhenLocked(true));
          unawaited(speak?.call('Are you OK? Tap I am safe, or extend.'));
          notifyListeners();
        case CheckInAction.text:
          unawaited(bridge.stopAlarm());
          unawaited(
            _text(
              _checkInNumbers,
              SosText.checkIn(
                name,
                c.destinationName,
                lastFix?.point,
                lastFix?.time.toLocal() ?? now,
              ),
            ),
          );
          unawaited(_saveCheckIn());
          notifyListeners();
        case CheckInAction.none:
          break;
      }
    }
    final until = crashCountdownUntil;
    if (until != null) {
      if (!now.isBefore(until)) {
        unawaited(triggerSos(fromCrash: true));
      } else {
        notifyListeners(); // the countdown number
      }
    }
    if (sosActive && sos.updateDue(now)) {
      unawaited(_text(_sosNumbers, SosText.update(name, lastFix?.point, now)));
    }
    final ridden = ridingSinceStopS?.call() ?? 0;
    final snoozed =
        _breakSnoozedUntil != null && now.isBefore(_breakSnoozedUntil!);
    final due = ridden >= breakAfter.inSeconds && !snoozed;
    if (due != breakDue) {
      breakDue = due;
      if (due) {
        final r = nextRest;
        unawaited(
          speak?.call(
            r == null
                ? 'Two hours without a break. Time for a stop.'
                : 'Two hours without a break. ${r.stop!.place.displayName} in ${(r.aheadM / 1000).round()} kilometres.',
          ),
        );
      }
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _accelSub?.cancel();
    _fixSub.cancel();
    super.dispose();
  }
}
