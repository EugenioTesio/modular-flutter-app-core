// Feature: The host's app wrappers wrap every route inside localization,
// theme, and brand, the first outermost, and can drive the session.
import 'dart:async';

import 'package:core/core.dart';
import 'package:core/src/bootstrap/core_app.dart';
import 'package:core/src/implementations/routing/core_navigator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/core_test_host.dart';
import '../support/platform_fakes.dart';
import '../support/sample_micro_apps/accounts_sample.dart';

/// Wrapper that signs the user out when the app returns to the foreground.
final class _ForegroundCheck extends StatefulWidget {
  const _ForegroundCheck({required this.sessions, required this.child});

  final StreamController<SessionState> sessions;
  final Widget child;

  @override
  State<_ForegroundCheck> createState() => _ForegroundCheckState();
}

final class _ForegroundCheckState extends State<_ForegroundCheck>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.sessions.add(const Unauthenticated());
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

void main() {
  setUp(PlatformFakes.install);

  group('Given two wrappers', () {
    testWidgets('When the app runs, Then the first is outermost, inside '
        'the theme and localization', (tester) async {
      // When
      await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(microApps: [AccountsSample()]).copyWith(
          appWrappers: [
            (context, child) =>
                KeyedSubtree(key: const ValueKey('outer'), child: child!),
            (context, child) =>
                KeyedSubtree(key: const ValueKey('inner'), child: child!),
          ],
        ),
      );

      // Then
      final outer = tester.element(find.byKey(const ValueKey('outer')));
      expect(Theme.of(outer), isNotNull);
      expect(
        Localizations.of<WidgetsLocalizations>(outer, WidgetsLocalizations),
        isNotNull,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('inner')),
          matching: find.text('Home'),
        ),
        findsOneWidget,
      );
    });
  });

  group('Given a wrapper that checks the session on return to foreground', () {
    testWidgets('When the app returns to the foreground, Then the signed-out '
        'state it publishes sends the user to sign-in', (tester) async {
      // Given
      final sessions = StreamController<SessionState>()
        ..add(CoreTestHost.tester);
      addTearDown(sessions.close);
      final accounts = AccountsSample();
      await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(microApps: [accounts]).copyWith(
          sessionChanges: sessions.stream,
          appWrappers: [
            (context, child) =>
                _ForegroundCheck(sessions: sessions, child: child!),
          ],
        ),
      );
      accounts.context.navigator.go('/accounts/settings');
      await tester.pumpAndSettle();

      // When
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      // Then
      expect(Injector.I.get<CoreRouterNavigation>()!.locations, ['/sign-in']);
    });
  });

  group('Given no wrappers', () {
    testWidgets('When the app runs, Then the route sits directly in the app', (
      tester,
    ) async {
      // When
      await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(microApps: [AccountsSample()]),
      );

      // Then
      expect(tester.widget<CoreApp>(find.byType(CoreApp)).appWrappers, isEmpty);
      expect(find.text('Home'), findsOneWidget);
    });
  });
}
