import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/services.dart';

/// True when the device reports any network path other than none.
///
/// An empty list is treated as online so a missing reading does not block
/// sync. Actual reachability is still checked by the sync request itself.
bool connectivityLooksOnline(List<ConnectivityResult> results) {
  if (results.isEmpty) return true;
  return results.any((result) => result != ConnectivityResult.none);
}

/// Current device connectivity. Plugin or platform failures count as online
/// so tests and unsupported platforms still attempt sync.
Future<bool> deviceNetworkOnline() async {
  try {
    return connectivityLooksOnline(await Connectivity().checkConnectivity());
  } on MissingPluginException {
    return true;
  } on PlatformException {
    return true;
  } catch (_) {
    return true;
  }
}

/// Connectivity changes, starting with the current reading.
///
/// A missing plugin yields a single online event and then stays quiet.
Stream<bool> watchDeviceNetwork() {
  late final StreamController<bool> controller;
  StreamSubscription<List<ConnectivityResult>>? subscription;
  controller = StreamController<bool>(
    onListen: () async {
      controller.add(await deviceNetworkOnline());
      try {
        subscription = Connectivity().onConnectivityChanged.listen(
          (results) {
            if (!controller.isClosed) {
              controller.add(connectivityLooksOnline(results));
            }
          },
          onError: (_) {},
        );
      } on MissingPluginException {
        return;
      } catch (_) {
        return;
      }
    },
    onCancel: () => subscription?.cancel(),
  );
  return controller.stream;
}

/// Short copy for Settings and a failed or skipped sync.
const kOfflineSyncStatus =
    'No service is fine. The journal stays on this phone. Sync catches up later.';

/// Short copy when sync fails for a reason other than the network.
const kFailedSyncStatus =
    'Sync could not finish. The journal on this phone is unchanged.';

bool looksLikeOfflineError(Object error) {
  final text = error.toString().toLowerCase();
  return text.contains('socket') ||
      text.contains('network') ||
      text.contains('unavailable') ||
      text.contains('failed host lookup') ||
      text.contains('connection') ||
      text.contains('offline') ||
      text.contains('timed out') ||
      text.contains('timeout') ||
      text.contains('unreachable');
}
