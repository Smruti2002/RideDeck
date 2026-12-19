/// Where map tiles and the proxy live. Values can later come from remote
/// config; any URL outside [allowedHosts] is refused, so a hijacked config
/// can't send riders' positions to another server (SDD risk 15).
class MapProviderConfig {
  const MapProviderConfig({
    required this.dayStyleUrl,
    required this.nightStyleUrl,
    required this.proxyUrl,
  });

  final String dayStyleUrl, nightStyleUrl, proxyUrl;

  static const defaults = MapProviderConfig(
    dayStyleUrl: 'https://tiles.openfreemap.org/styles/liberty',
    nightStyleUrl: 'https://tiles.openfreemap.org/styles/dark',
    proxyUrl: '',
  );

  /// Host suffixes we accept. `10.0.2.2` is the Android emulator's address
  /// for the developer's machine (Firebase emulator), debug use only.
  static const allowedHosts = [
    'tiles.openfreemap.org',
    '.cloudfunctions.net',
    '.a.run.app',
  ];
  static const debugHosts = ['10.0.2.2', 'localhost', '127.0.0.1'];

  static bool isAllowed(String url, {bool allowDebugHosts = false}) {
    final u = Uri.tryParse(url);
    if (u == null || u.host.isEmpty) return false;
    if (allowDebugHosts && debugHosts.contains(u.host)) {
      return u.scheme == 'http' || u.scheme == 'https';
    }
    if (u.scheme != 'https') return false;
    for (final h in allowedHosts) {
      if (h.startsWith('.') ? u.host.endsWith(h) : u.host == h) return true;
    }
    return false;
  }

  /// Builds a config from untrusted values, falling back to the default for
  /// any URL that isn't allowed.
  factory MapProviderConfig.fromMap(
    Map<String, dynamic> m, {
    bool allowDebugHosts = false,
  }) {
    String pick(String key, String fallback) {
      final v = m[key];
      return v is String && isAllowed(v, allowDebugHosts: allowDebugHosts)
          ? v
          : fallback;
    }

    return MapProviderConfig(
      dayStyleUrl: pick('dayStyleUrl', defaults.dayStyleUrl),
      nightStyleUrl: pick('nightStyleUrl', defaults.nightStyleUrl),
      proxyUrl: pick('proxyUrl', defaults.proxyUrl),
    );
  }
}
