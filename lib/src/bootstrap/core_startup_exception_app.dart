import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:foundations/foundations.dart';

import 'core_app.dart';
import 'core_builders.dart';

/// App that Core passes to the runner when startup fails.
///
/// Built-in: its only screen is the host's startup exception screen, with the
/// host's localization delegates, locales, light and dark themes, and
/// brand. Core shows no text of its own.
final class CoreStartupExceptionApp extends StatelessWidget {
  /// Creates the exception app.
  ///
  /// Parameters:
  /// * [builder] - The host's exception screen.
  /// * [details] - Optional scrubbed type and message of the error; `null`
  ///   in a release build.
  /// * [retry] - Action that starts Core again.
  /// * [brand] - The live brand.
  /// * [localizationsDelegates] - The host's delegates.
  /// * [supportedLocales] - The host's locales.
  const CoreStartupExceptionApp({
    required this.builder,
    required this.details,
    required this.retry,
    required this.brand,
    required this.localizationsDelegates,
    required this.supportedLocales,
    super.key,
  });

  /// Host's exception screen.
  final CoreStartupExceptionBuilder builder;

  /// Optional scrubbed type and message of the error.
  final String? details;

  /// Action that starts Core again.
  final VoidCallback retry;

  /// Live brand.
  final ValueListenable<DsBrand> brand;

  /// Host's localization delegates.
  final List<LocalizationsDelegate<Object?>> localizationsDelegates;

  /// Host's locales.
  final List<Locale> supportedLocales;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<DsBrand>(
    valueListenable: brand,
    builder: (context, current, _) => DsBrandScope(
      brand: current,
      child: MaterialApp(
        theme: DsTheme.fromBrand(current, Brightness.light),
        darkTheme: DsTheme.fromBrand(current, Brightness.dark),
        themeAnimationStyle: AnimationStyle.noAnimation,
        localizationsDelegates: [
          ...localizationsDelegates,
          ...CoreApp.flutterDelegates,
        ],
        supportedLocales: supportedLocales,
        home: Builder(builder: (context) => builder(context, details, retry)),
      ),
    ),
  );
}
