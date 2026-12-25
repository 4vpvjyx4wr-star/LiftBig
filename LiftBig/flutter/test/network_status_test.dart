import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liftbig/sync/network_status.dart';

void main() {
  test('none is offline and any other path is online', () {
    expect(connectivityLooksOnline(const [ConnectivityResult.none]), isFalse);
    expect(connectivityLooksOnline(const [ConnectivityResult.wifi]), isTrue);
    expect(
      connectivityLooksOnline(const [
        ConnectivityResult.none,
        ConnectivityResult.mobile,
      ]),
      isTrue,
    );
    expect(connectivityLooksOnline(const []), isTrue);
  });

  test('offline errors stay short and do not need the raw exception', () {
    expect(
      looksLikeOfflineError(Exception('SocketException: Failed host lookup')),
      isTrue,
    );
    expect(looksLikeOfflineError(Exception('permission-denied')), isFalse);
    expect(kOfflineSyncStatus, contains('No service is fine'));
    expect(kOfflineSyncStatus, contains('Sync catches up later'));
    expect(kOfflineSyncStatus, isNot(contains('Exception')));
  });
}
