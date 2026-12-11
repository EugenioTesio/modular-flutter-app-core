import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:foundations/foundations.dart';
import 'package:go_router/go_router.dart';

/// Root widget of a running app that Core passes to the runner.
///
/// Built-in: the tree is the root [StateScope] with the host's adapter, a
/// listener on the live brand, [DsBrandScope], and [MaterialApp.router]
/// with Core's router, the brand's light and dark themes, no theme
/// animation, the gathered localization delegates followed by Flutter's,
/// and the host's locales. The host's wrappers go around every route, the
/// first outermost.
final class CoreApp extends StatelessWidget {
  /// Creates the app.
  ///
  /// Parameters:
  /// * [router] - Core's router.
  /// * [stateAdapter] - The root state scope's adapter.
  /// * [brand] - The live brand.
  /// * [localizationsDelegates] - The gathered delegates, the host's first.
  /// * [supportedLocales] - The host's locales.
  /// * [appWrappers] - The host's wrappers, the first outermost.
  const CoreApp({
    required this.router,
    required this.stateAdapter,
    required this.brand,
    required this.localizationsDelegates,
    required this.supportedLocales,
    required this.appWrappers,
    super.key,
  });

  /// Core's router.
  final GoRouter router;

  /// Root state scope's adapter.
  final StateAdapter stateAdapter;

  /// Live brand.
  final ValueListenable<DsBrand> brand;

  /// Gathered localization delegates, the host's first.
  final List<LocalizationsDelegate<Object?>> localizationsDelegates;

  /// Host's locales.
  final List<Locale> supportedLocales;

  /// Host's wrappers, the first outermost.
  final List<TransitionBuilder> appWrappers;

  /// Flutter's own delegates, after the gathered ones.
  static const flutterDelegates = <LocalizationsDelegate<Object?>>[
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  @override
  Widget build(BuildContext context) => StateScope(
    adapter: stateAdapter,
    child: ValueListenableBuilder<DsBrand>(
      valueListenable: brand,
      builder: (context, current, _) => DsBrandScope(
        brand: current,
        child: MaterialApp.router(
          routerConfig: router,
          theme: DsTheme.fromBrand(current, Brightness.light),
          darkTheme: DsTheme.fromBrand(current, Brightness.dark),
          themeAnimationStyle: AnimationStyle.noAnimation,
          localizationsDelegates: [
            ...localizationsDelegates,
            ...flutterDelegates,
          ],
          supportedLocales: supportedLocales,
          builder: appWrappers.isEmpty
              ? null
              : (context, child) => _CoreAppWrappers(
                  wrappers: appWrappers,
                  child: child ?? const SizedBox.shrink(),
                ),
        ),
      ),
    ),
  );
}

/// Widget that puts the host's wrappers around a route, the first
/// outermost.
final class _CoreAppWrappers extends StatelessWidget {
  const _CoreAppWrappers({required this.wrappers, required this.child});

  final List<TransitionBuilder> wrappers;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    var wrapped = child;
    for (final wrapper in wrappers.reversed) {
      wrapped = wrapper(context, wrapped);
    }
    return wrapped;
  }
}
