/// Build-time settings, passed with `--dart-define-from-file=env/<name>.json`
/// (see env/example.json). Nothing here is a secret: provider keys live only
/// in the proxy. Firebase's own config values identify the project and are
/// safe to ship, but they still stay out of this public repository.
class AppConfig {
  /// Base URL of the search and routing proxy (a Cloud Function), e.g.
  /// `https://asia-south1-PROJECT.cloudfunctions.net/maps`
  static const proxyUrl = String.fromEnvironment('PROXY_URL');

  static const firebaseApiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const firebaseAppId = String.fromEnvironment('FIREBASE_APP_ID');
  static const firebaseSenderId = String.fromEnvironment('FIREBASE_SENDER_ID');
  static const firebaseProjectId = String.fromEnvironment(
    'FIREBASE_PROJECT_ID',
  );

  /// Use App Check's debug provider (emulator and debug builds). The debug
  /// token is printed in logcat on first run; register it in the Firebase
  /// console under App Check > Apps > Manage debug tokens.
  static const appCheckDebug = bool.fromEnvironment('APP_CHECK_DEBUG');

  static bool get hasFirebase =>
      firebaseApiKey.isNotEmpty &&
      firebaseAppId.isNotEmpty &&
      firebaseProjectId.isNotEmpty;
}
