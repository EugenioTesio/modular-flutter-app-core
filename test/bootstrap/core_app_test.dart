// Feature: The running app's tree: the host's state adapter, a live brand,
// no theme animation, the delegates in order, and the host's wrappers.
import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:core/src/bootstrap/core_app.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:switchable_state_riverpod/switchable_state_riverpod.dart';

import '../support/core_test_host.dart';
import '../support/platform_fakes.dart';
import '../support/sample_micro_apps/accounts_sample.dart';

void main() {
  setUp(PlatformFakes.install);

  group('Given a host with a state adapter and a live brand', () {
    testWidgets('When the app runs, '
        "Then the root StateScope uses the host's adapter", (tester) async {
      // Given
      const adapter = RiverpodStateAdapter();

      // When
      await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(microApps: [AccountsSample()])
            .copyWith(stateAdapter: adapter),
      );

      // Then
      final scope = tester.widget<StateScope>(find.byType(StateScope).first);
      expect(scope.adapter, same(adapter));
    });

    testWidgets('When the host gives no brand, '
        'Then the white label shows', (tester) async {
      // When
      await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(microApps: [AccountsSample()]),
      );

      // Then
      final scope = tester.widget<DsBrandScope>(find.byType(DsBrandScope));
      expect(scope.brand, DsBrand.whiteLabel);
    });

    testWidgets('When the brand changes, '
        'Then the new brand shows on the next frame', (tester) async {
      // Given
      final brand = ValueNotifier(DsBrand.whiteLabel);
      addTearDown(brand.dispose);
      await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(microApps: [AccountsSample()])
            .copyWith(brand: brand),
      );
      final other = DsBrand.whiteLabel.copyWith(name: 'Other');

      // When
      brand.value = other;
      await tester.pump();

      // Then
      final scope = tester.widget<DsBrandScope>(find.byType(DsBrandScope));
      expect(scope.brand, other);
    });
  });

  group('Given the host delegates, locales, and wrappers', () {
    testWidgets('When the app runs, '
        "Then theme animation is off, the host's delegates come first, "
        "and Flutter's follow", (tester) async {
      // Given
      const delegate = DefaultWidgetsLocalizations.delegate;

      // When
      await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(microApps: [AccountsSample()]).copyWith(
          host: ModularAppHost(
            routes: [CoreTestHost.home, CoreTestHost.signIn],
            localizationsDelegates: const [delegate],
          ),
          supportedLocales: const [Locale('es'), Locale('en')],
        ),
      );

      // Then
      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.themeAnimationStyle, AnimationStyle.noAnimation);
      expect(app.localizationsDelegates, [
        delegate,
        ...CoreApp.flutterDelegates,
      ]);
      expect(app.supportedLocales, const [Locale('es'), Locale('en')]);
    });

    testWidgets('When the host gives two wrappers, '
        'Then the first is outermost around every route', (tester) async {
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
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('outer')),
          matching: find.byKey(const ValueKey('inner')),
        ),
        findsOneWidget,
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
}
