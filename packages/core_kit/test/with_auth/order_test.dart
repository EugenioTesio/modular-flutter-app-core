// Feature: Wiring order of .withAuth()
import 'package:core_kit/core_kit.dart';
import 'package:core_kit/src/core_kit_auth_lifecycle_watcher.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:switchable_state_riverpod/switchable_state_riverpod.dart';

import '../support/flaky_micro_app.dart';
import '../support/header_interceptor.dart';
import '../support/sample_host_screens.dart';
import '../support/sample_micro_app.dart';

void main() {
  group('Given a configuration with every field set but the session', () {
    late CoreConfiguration before;
    setUp(() {
      Widget firstWrapper(BuildContext context, Widget? child) => child!;
      Widget secondWrapper(BuildContext context, Widget? child) => child!;
      before = CoreConfiguration(
        hostType: CoreHostType.example,
        microApps: [SampleMicroApp(), FlakyMicroApp()],
        host: const ModularAppHost(storedKeys: {'host.key'}),
        stubs: [],
        environment: AppInfoEnvironment.development,
        environmentValues: {
          AppInfoEnvironment.development: CoreEnvironmentValues(
            baseUrl: Uri.parse('https://api.core-kit.invalid'),
          ),
        },
        overrides: (injector) {},
        apiHeaders: [],
        appWrappers: [firstWrapper, secondWrapper],
        apiInterceptors: [
          HeaderInterceptor(name: 'X-One', value: '1'),
          HeaderInterceptor(name: 'X-Two', value: '2'),
        ],
        stateAdapter: const RiverpodStateAdapter(),
        brand: ValueNotifier(DsBrand.whiteLabel),
        initialLocation: SampleMicroApp.homePath,
        supportedLocales: const [Locale('en'), Locale('es')],
        returnToRequestedLocation: false,
        notFoundBuilder: SampleHostScreens.notFound,
        startupExceptionBuilder: SampleHostScreens.startupFailed,
      );
    });

    test('When .withAuth() is called, '
        'Then the auth micro app comes first, with its session and path', () {
      // When
      final after = before.withAuth();
      // Then
      final auth = after.microApps.first as AuthMicroApp;
      expect(after.microApps, [auth, ...before.microApps]);
      expect(after.sessionChanges, auth.sessionChanges);
      expect(after.signInPath, '/auth/sign-in');
    });

    test('When .withAuth() is called, '
        "Then the auth micro app's interceptor comes last, as it is", () {
      // When
      final after = before.withAuth();
      // Then
      final auth = after.microApps.first as AuthMicroApp;
      expect(after.apiInterceptors, [
        ...before.apiInterceptors,
        same(auth.apiCallInterceptor),
      ]);
    });

    testWidgets('When .withAuth() is called, '
        'Then the lifecycle watcher is the outermost wrapper', (tester) async {
      // When
      final after = before.withAuth();
      // Then
      final auth = after.microApps.first as AuthMicroApp;
      const child = SizedBox.shrink();
      late Widget outermost;
      await tester.pumpWidget(
        Builder(
          builder: (context) =>
              outermost = after.appWrappers.first(context, child),
        ),
      );
      expect(after.appWrappers.skip(1), before.appWrappers);
      expect(
        outermost,
        isA<CoreKitAuthLifecycleWatcher>()
            .having((it) => it.child, 'child', same(child))
            .having((it) => it.onResume, 'onResume', auth.checkSessionExpiry),
      );
    });

    test('When .withAuth() is called, '
        'Then every other field is unchanged', () {
      // Given
      List<Object?> others(CoreConfiguration it) => [
        it.hostType,
        it.host,
        it.stubs,
        it.environment,
        it.environmentValues,
        it.analytics,
        it.crashReporter,
        it.logger,
        it.featureFlags,
        it.overrides,
        it.apiHeaders,
        it.stateAdapter,
        it.brand,
        it.initialLocation,
        it.supportedLocales,
        it.returnToRequestedLocation,
        it.notFoundBuilder,
        it.startupExceptionBuilder,
      ];
      // When
      final after = before.withAuth();
      // Then
      expect(others(after), others(before).map(same));
    });
  });
}
