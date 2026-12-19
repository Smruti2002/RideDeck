import 'package:connectivity_plus/connectivity_plus.dart';

import 'trip_pack.dart';

class ConnectivityNetwork implements NetworkInfo {
  final _c = Connectivity();

  @override
  Future<bool> isOnline() async => !(await _c.checkConnectivity()).every(
    (r) => r == ConnectivityResult.none,
  );

  @override
  Future<bool> isWifi() async {
    final r = await _c.checkConnectivity();
    return r.contains(ConnectivityResult.wifi) ||
        r.contains(ConnectivityResult.ethernet);
  }

  @override
  Stream<bool> get onlineChanges => _c.onConnectivityChanged.map(
    (r) => !r.every((x) => x == ConnectivityResult.none),
  );
}
