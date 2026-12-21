import 'package:core_kit/core_kit.dart';
import 'package:flutter/widgets.dart';

/// Builders of the test host's own screens.
abstract final class SampleHostScreens {
  /// Returns the "not found" screen for [location].
  static Widget notFound(BuildContext context, Uri location) =>
      SampleHostScreen(title: 'Not found: $location');

  /// Returns the "startup failed" screen, whose button calls [retry].
  static Widget startupFailed(
    BuildContext context,
    String? details,
    VoidCallback retry,
  ) => SampleHostScreen(title: 'Startup failed', onRetry: retry);
}

/// Plain screen with a title, and an optional "Try again" button.
final class SampleHostScreen extends StatelessWidget {
  /// Creates the screen.
  ///
  /// Parameters:
  /// * [title] - Text the screen shows.
  /// * [onRetry] - Optional callback of "Try again"; no button when `null`.
  const SampleHostScreen({required this.title, this.onRetry, super.key});

  /// Text the screen shows.
  final String title;

  /// Optional callback of the "Try again" button.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final onRetry = this.onRetry;
    return DsPageScaffold(
      title: title,
      body: const SizedBox.shrink(),
      primaryAction: onRetry == null
          ? null
          : DsButton(label: 'Try again', onPressed: onRetry),
    );
  }
}
