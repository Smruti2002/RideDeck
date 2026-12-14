import 'package:url_launcher/url_launcher.dart';

enum TravelMode { twoWheeler, car }

/// Hands off to the Google Maps app. Turn-by-turn is not built in.
class NavigationLauncher {
  /// https://developers.google.com/maps/documentation/urls/get-started
  /// `google.navigation:` with mode l = two-wheeler, d = driving.
  static Uri navigationUri(String destination, TravelMode mode) => Uri(
    scheme: 'google.navigation',
    queryParameters: {
      'q': destination,
      'mode': mode == TravelMode.twoWheeler ? 'l' : 'd',
    },
  );

  static Uri nearestFuelUri() => Uri.parse('geo:0,0?q=petrol+pump');

  static Uri webFallback(String destination, TravelMode mode) =>
      Uri.https('www.google.com', '/maps/dir/', {
        'api': '1',
        'destination': destination,
        'travelmode': mode == TravelMode.twoWheeler ? 'two-wheeler' : 'driving',
      });

  static Future<bool> navigate(String destination, TravelMode mode) async {
    final nav = navigationUri(destination, mode);
    if (await launchUrl(nav)) return true;
    return launchUrl(
      webFallback(destination, mode),
      mode: LaunchMode.externalApplication,
    );
  }

  static Future<bool> nearestFuel() => launchUrl(nearestFuelUri());
  static Future<bool> call(String number) =>
      launchUrl(Uri(scheme: 'tel', path: number));
}
