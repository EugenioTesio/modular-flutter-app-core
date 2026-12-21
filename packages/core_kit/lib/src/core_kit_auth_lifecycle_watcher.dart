/// @docImport 'core_kit_auth.dart';
library;

import 'dart:async';

import 'package:auth_microapp/auth_microapp.dart';
import 'package:flutter/widgets.dart';

/// Widget that runs the auth micro app's expiry check each time the app
/// returns to the foreground.
///
/// Use this through [wrapperFor], as an app wrapper of Core.
///
/// This is **not** the rule itself: [AuthMicroApp.checkSessionExpiry] decides
/// whether the session has ended, and this widget only decides when to ask.
///
/// Built-in: [CoreKitAuth.withAuth] puts it first among the app wrappers, so
/// it's the outermost widget around every route.
///
/// Rules:
/// * Each change to `resumed` calls [onResume] once, without waiting for it.
///   No other lifecycle state calls it.
/// * It adds nothing to the screen, and a lifecycle change never rebuilds
///   [child].
/// * Its listener is disposed with it.
///
/// Usage from a host's wiring:
/// ```dart
/// configuration.copyWith(
///   appWrappers: [CoreKitAuthLifecycleWatcher.wrapperFor(auth)],
/// );
/// ```
final class CoreKitAuthLifecycleWatcher extends StatefulWidget {
  /// Creates a lifecycle watcher.
  ///
  /// Parameters:
  /// * [onResume] - Runs on each return to the foreground.
  /// * [child] - The app below the watcher.
  const CoreKitAuthLifecycleWatcher({
    required this.onResume,
    required this.child,
    super.key,
  });

  /// Function that runs on each return to the foreground.
  final Future<void> Function() onResume;

  /// Widget below the watcher.
  final Widget child;

  /// Returns an app wrapper that runs [AuthMicroApp.checkSessionExpiry] of
  /// [auth] on each return to the foreground.
  ///
  /// Parameters:
  /// * [auth] - The auth micro app whose session is checked.
  static TransitionBuilder wrapperFor(AuthMicroApp auth) =>
      (context, child) => CoreKitAuthLifecycleWatcher(
        onResume: auth.checkSessionExpiry,
        child: child ?? const SizedBox.shrink(),
      );

  @override
  State<CoreKitAuthLifecycleWatcher> createState() =>
      _CoreKitAuthLifecycleWatcherState();
}

final class _CoreKitAuthLifecycleWatcherState
    extends State<CoreKitAuthLifecycleWatcher> {
  late final AppLifecycleListener _listener;

  @override
  void initState() {
    super.initState();
    _listener = AppLifecycleListener(
      onResume: () => unawaited(widget.onResume()),
    );
  }

  @override
  void dispose() {
    _listener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
