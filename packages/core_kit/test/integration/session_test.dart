// Feature: Session of every micro app with .withAuth()
import 'package:core_kit/core_kit.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/core_kit_test_host.dart';
import '../support/sample_micro_app.dart';
import '../support/sample_screen.dart';

void main() {
  group('Given a host with two micro apps', () {
    testWidgets('When ada signs in and out, '
        "Then both micro apps' sessions follow", (tester) async {
      // Given
      final sample = SampleMicroApp();
      final second = SecondSampleMicroApp();
      await CoreKitTestHost.start(tester, microApps: [sample, second]);
      List<SessionState> current() => [
        sample.context.session.current,
        second.context.session.current,
      ];
      final isAda = isA<Authenticated>().having(
        (it) => it.identity.displayName,
        'displayName',
        'Ada Demo',
      );
      expect(current(), everyElement(const Unauthenticated()));
      second.changes.clear();
      // When
      await CoreKitTestHost.signIn(tester);
      // Then
      expect(current(), everyElement(isAda));
      // When
      await tester.tap(find.text(SampleScreen.signOutLabel));
      await tester.pumpAndSettle();
      // Then
      expect(current(), everyElement(const Unauthenticated()));
      expect(second.changes, [isAda, const Unauthenticated()]);
    });
  });
}
