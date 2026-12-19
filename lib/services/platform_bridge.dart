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
