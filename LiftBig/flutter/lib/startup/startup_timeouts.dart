/// Hard caps so a hung plugin cannot keep the navy launch screen up.
const Duration startupFirebaseTimeout = Duration(seconds: 8);
const Duration startupStoreKitTimeout = Duration(seconds: 8);
const Duration startupNotificationsTimeout = Duration(seconds: 8);
const Duration startupSqliteTimeout = Duration(seconds: 8);

/// Waits for [future], or throws [TimeoutException] after [timeout].
Future<T> completeWithin<T>(Future<T> future, Duration timeout) {
  return future.timeout(timeout);
}

/// Waits for [future]. Timeout and other errors return [fallback].
Future<T> completeWithinOr<T>(
  Future<T> future,
  Duration timeout,
  T fallback,
) async {
  try {
    return await future.timeout(timeout);
  } catch (_) {
    return fallback;
  }
}
