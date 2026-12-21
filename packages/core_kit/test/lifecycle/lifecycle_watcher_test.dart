// Feature: Check the session on each return to the foreground
import 'package:core_kit/src/core_kit_auth_lifecycle_watcher.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// A child that counts its builds.
final class _CountingChild extends StatelessWidget {
  const _CountingChild(this.builds);

  final List<int> builds;

  @override
  Widget build(BuildContext context) {
    builds.add(builds.length + 1);
    return const SizedBox.shrink();
  }
}

void main() {
  group('Given the lifecycle watcher around the app', () {
    late int resumes;
    late List<int> builds;

    Future<void> pumpWatcher(WidgetTester tester) async {
      resumes = 0;
      builds = [];
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(
        CoreKitAuthLifecycleWatcher(
          onResume: () async => resumes++,
          child: _CountingChild(builds),
        ),
      );
    }

    void change(WidgetTester tester, AppLifecycleState state) =>
        tester.binding.handleAppLifecycleStateChanged(state);

    testWidgets('When the app goes from paused back to resumed, '
        'Then onResume runs once, and the child is not rebuilt', (
      tester,
    ) async {
      // Given
      await pumpWatcher(tester);
      // When
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        change(tester, state);
      }
      await tester.pump();
      // Then
      expect(resumes, 1);
      expect(builds, [1]);
    });

    testWidgets('When the app only goes inactive, hidden and paused, '
        'Then onResume never runs', (tester) async {
      // Given
      await pumpWatcher(tester);
      // When
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        change(tester, state);
      }
      await tester.pump();
      // Then
      expect(resumes, 0);
    });

    testWidgets('When the watcher is removed, '
        'Then its listener is disposed, and a later resume runs nothing', (
      tester,
    ) async {
      // Given
      await pumpWatcher(tester);
      // When
      await tester.pumpWidget(const SizedBox.shrink());
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        change(tester, state);
      }
      await tester.pump();
      // Then
      expect(resumes, 0);
    });
  });
}
