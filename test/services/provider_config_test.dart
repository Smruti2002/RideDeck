import 'package:flutter_test/flutter_test.dart';
import 'package:ridedeck/services/map/provider_config.dart';

void main() {
  test('only allow-listed https hosts are used', () {
    final c = MapProviderConfig.fromMap({
      'dayStyleUrl': 'https://evil.example.com/style.json',
      'nightStyleUrl': 'http://tiles.openfreemap.org/styles/dark',
      'proxyUrl': 'https://asia-south1-ridedeck-dev.cloudfunctions.net/maps',
    });
    expect(c.dayStyleUrl, MapProviderConfig.defaults.dayStyleUrl);
    expect(c.nightStyleUrl, MapProviderConfig.defaults.nightStyleUrl);
    expect(
      c.proxyUrl,
      'https://asia-south1-ridedeck-dev.cloudfunctions.net/maps',
    );
  });

  test('look-alike hosts are refused', () {
    expect(
      MapProviderConfig.isAllowed('https://cloudfunctions.net.evil.com/x'),
      isFalse,
    );
    expect(
      MapProviderConfig.isAllowed('https://xcloudfunctions.net/x'),
      isFalse,
    );
    expect(MapProviderConfig.isAllowed('https://maps-abc.a.run.app'), isTrue);
  });

  test("the emulator's host machine only in debug", () {
    const url = 'http://10.0.2.2:5001/ridedeck-dev/asia-south1/maps';
    expect(MapProviderConfig.isAllowed(url), isFalse);
    expect(MapProviderConfig.isAllowed(url, allowDebugHosts: true), isTrue);
  });
}
