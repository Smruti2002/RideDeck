import 'package:flutter/services.dart';

class MediaInfo {
  const MediaInfo({this.title, this.artist, required this.playing});
  final String? title, artist;
  final bool playing;
}

/// Thin wrapper over the Kotlin side (MainActivity). Every call is safe to
/// make on a platform without the native half: it just returns a fallback.
class PlatformBridge {
  static const _ch = MethodChannel('ridedeck/platform');

  Future<T?> _call<T>(String m, [Map<String, dynamic>? args]) async {
    try {
      return await _ch.invokeMethod<T>(m, args);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<int?> thermalStatus() => _call<int>('getThermalStatus');
  Future<double?> batteryTempC() => _call<double>('getBatteryTempC');
  Future<void> setBrightness(double v) => _call('setBrightness', {'value': v});
  Future<void> speak(String text) => _call('speak', {'text': text});
  Future<bool> hasMediaAccess() async =>
      await _call<bool>('hasMediaAccess') ?? false;
  Future<void> openMediaAccessSettings() => _call('openMediaAccessSettings');
  Future<void> mediaCommand(String c) => _call('mediaCommand', {'command': c});

  /// Android 13+: the recording notification needs this, asked when a ride
  /// first starts.
  Future<void> askNotificationPermission() =>
      _call('askNotificationPermission');

  /// Whether the phone has a screen lock (PIN, pattern, password).
  Future<bool?> isDeviceSecure() => _call<bool>('isDeviceSecure');
  Future<void> openSecuritySettings() => _call('openSecuritySettings');

  // --- safety kit (M2b) ---
  Future<bool> hasSmsPermission() async =>
      await _call<bool>('hasSmsPermission') ?? false;
  Future<bool> askSmsPermission() async =>
      await _call<bool>('askSmsPermission') ?? false;

  /// Sends [text] to each number through the phone's SMS. Returns how many
  /// went to Android (it queues them with no signal).
  Future<int> sendSms(List<String> to, String text, {String id = ''}) async {
    final r = await _call<Map<Object?, Object?>>('sendSms', {
      'to': to,
      'text': text,
      'id': id,
    });
    return (r?['sent'] as int?) ?? 0;
  }

  /// Android's verdict on each SMS part: sent to the network, or failed
  /// (no service, radio off, …).
  void onSmsResult(
    void Function(String id, String to, int part, int parts, bool ok) handle,
  ) {
    _ch.setMethodCallHandler((call) async {
      if (call.method != 'smsResult') return null;
      final a = (call.arguments as Map).cast<String, Object?>();
      handle(
        a['id'] as String? ?? '',
        a['to'] as String? ?? '',
        a['part'] as int? ?? 0,
        a['parts'] as int? ?? 1,
        a['ok'] as bool? ?? false,
      );
      return null;
    });
  }

  /// Fallback without the permission: a pre-filled SMS the rider sends.
  Future<bool> openSmsComposer(List<String> to, String text) async =>
      await _call<bool>('openSmsComposer', {'to': to, 'text': text}) ?? false;

  Future<void> startAlarm() => _call('startAlarm');
  Future<void> stopAlarm() => _call('stopAlarm');

  /// Show the app over the lock screen (emergency screen, medical ID).
  Future<void> setShowWhenLocked(bool on) =>
      _call('setShowWhenLocked', {'on': on});

  /// Android's contact picker; no contacts permission.
  Future<({String name, String number})?> pickContact() async {
    final m = await _call<Map<Object?, Object?>>('pickContact');
    if (m == null) return null;
    return (
      name: m['name'] as String? ?? '',
      number: m['number'] as String? ?? '',
    );
  }

  /// Free bytes in the app's storage, for the trip pack's low-space warning.
  Future<int?> freeBytes() => _call<int>('getFreeBytes');

  Future<MediaInfo?> mediaInfo() async {
    final m = await _call<Map<Object?, Object?>>('getMediaInfo');
    if (m == null) return null;
    return MediaInfo(
      title: m['title'] as String?,
      artist: m['artist'] as String?,
      playing: m['playing'] as bool? ?? false,
    );
  }
}
