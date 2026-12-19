import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ridedeck/core/geo.dart';
import 'package:ridedeck/core/nav/route.dart';
import 'package:ridedeck/dev/fixture_route.dart';
import 'package:ridedeck/services/map/map_services.dart';
import 'package:ridedeck/services/map/proxy_client.dart';

void main() {
  late List<http.Request> seen;

  ProxyClient client(
    http.Response Function(http.Request) handler, {
    String base = 'https://x.cloudfunctions.net/maps',
  }) {
    seen = [];
    return ProxyClient(
      baseUrl: base,
      appCheckToken: () async => 'token-123',
      client: MockClient((r) async {
        seen.add(r);
        return handler(r);
      }),
    );
  }

  test('sends the App Check token and no key', () async {
    final p = client(
      (_) => http.Response(
        jsonEncode({
          'results': [
            {
              'name': 'Nandi Hills',
              'detail': 'Chikkaballapur',
              'lat': 13.37,
              'lng': 77.68,
              'id': 'g:1',
            },
          ],
        }),
        200,
      ),
    );
    final r = await ProxySearchService(
      p,
    ).suggest('nandi', near: const GeoPoint(12.971634, 77.594612));
    expect(r.single.name, 'Nandi Hills');
    final req = seen.single;
    expect(req.headers['X-Firebase-AppCheck'], 'token-123');
    expect(req.url.path, '/maps/suggest');
    // Location bias is rounded to about 1 km before it leaves the phone.
    expect(req.url.queryParameters['lat'], '12.97');
    expect(req.url.queryParameters['lng'], '77.59');
    expect(req.url.toString().toLowerCase(), isNot(contains('key')));
  });

  test('route request carries the styles and profile', () async {
    final p = client(
      (_) => http.Response(
        jsonEncode({
          'routes': {
            'fastest': {'trip': FixtureRoute.valhallaTrip()},
          },
        }),
        200,
      ),
    );
    final r = await ProxyRoutingService(p).routes(
      from: const GeoPoint(12.97, 77.64),
      to: const GeoPoint(13.01, 77.64),
      profile: RouteProfile.motorcycle,
    );
    expect(r.keys, [RouteStyle.fastest]);
    final body = jsonDecode(seen.single.body) as Map<String, dynamic>;
    expect(body['profile'], 'motorcycle');
    expect(body['styles'], ['fastest', 'fun', 'simple']);
  });

  test('errors map to what the rider is told', () async {
    Future<ProxyFailure> failWith(
      http.Response Function(http.Request) h,
    ) async {
      try {
        await client(h).get('suggest', {'q': 'x'});
      } on ProxyException catch (e) {
        return e.kind;
      }
      fail('no exception');
    }

    expect(
      await failWith((_) => http.Response('', 429)),
      ProxyFailure.rateLimited,
    );
    expect(
      await failWith((_) => http.Response('', 401)),
      ProxyFailure.rejected,
    );
    expect(await failWith((_) => http.Response('', 502)), ProxyFailure.server);
    expect(
      await failWith((_) => throw const SocketException('no route to host')),
      ProxyFailure.offline,
    );
  });

  test('no proxy URL: says search is not set up', () async {
    final p = client((_) => http.Response('{}', 200), base: '');
    expect(
      () => p.get('suggest', {}),
      throwsA(
        isA<ProxyException>().having(
          (e) => e.kind,
          'kind',
          ProxyFailure.notConfigured,
        ),
      ),
    );
  });
}
