import 'dart:async';

import 'package:flutter/foundation.dart';

import 'startup_error_store.dart';
import 'startup_error_store_stub.dart'
    if (dart.library.io) 'startup_error_store_io.dart';

export 'startup_error_store.dart';

const int startupErrorLogMaxChars = 1200;

/// Records [FlutterError] and [PlatformDispatcher] failures for the next launch.
class StartupErrorLog {
  StartupErrorLog({StartupErrorStore? store})
    : store = store ?? createPlatformStartupErrorStore();

  final StartupErrorStore store;

  Future<String?> readLastStartError() => store.read();

  Future<void> clear() => store.clear();

  Future<void> record(Object error, [StackTrace? stack]) {
    return store.write(formatStartupError(error, stack));
  }

  /// Installs process-wide handlers. Safe to call more than once.
  void install() {
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      unawaited(record(details.exception, details.stack));
      if (previous != null) {
        previous(details);
      } else {
        FlutterError.presentError(details);
      }
    };
    final previousPlatform = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (error, stack) {
      unawaited(record(error, stack));
      return previousPlatform?.call(error, stack) ?? false;
    };
  }
}

String formatStartupError(Object error, [StackTrace? stack]) {
  final stamp = DateTime.now().toUtc().toIso8601String();
  final buffer = StringBuffer('$stamp\n$error');
  if (stack != null) {
    buffer.write('\n$stack');
  }
  final text = buffer.toString();
  if (text.length <= startupErrorLogMaxChars) return text;
  return text.substring(0, startupErrorLogMaxChars);
}

String clipStartupErrorForDisplay(String text) {
  final trimmed = text.trim();
  if (trimmed.length <= 400) return trimmed;
  return '${trimmed.substring(0, 400)}…';
}
