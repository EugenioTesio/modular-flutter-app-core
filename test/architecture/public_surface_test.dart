// Feature: Core's public surface is exactly the contract's list, clashes
// with no Foundations name, adds no capability to MicroAppContext, and
// exports no mocked backend responses (FR-006, FR-079;
// contracts/public-surface.md).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Reads the public type names that a library exports, following `export`
/// directives across packages through `.dart_tool/package_config.json`.
abstract final class PublicSurfaceReader {
  /// Types `core/lib/core.dart` must export, apart from what it re-exports
  /// from Foundations (contracts/public-surface.md "`core`: public types").
  static const coreTypes = {
    // Bootstrap.
    'CoreBootstrap',
    'CoreRuntime',
    'CoreRuntimeState',
    'CoreConfiguration',
    'CoreEnvironmentValues',
    'CoreStartupExceptionBuilder',
    'CoreNotFoundBuilder',
    // Dependency injection.
    'CoreHostType',
    'CoreInjectorOverrides',
    // Startup errors.
    'CoreStartupException',
    'CoreStartupProblem',
    'CoreStartupProblemType',
    // Core's defaults of the cross-cutting concerns, and their keys.
    'CoreAnalytics',
    'CoreAnalyticsEvent',
    'CoreCrashReporter',
    'CoreCrashReport',
    'CoreAppLogger',
    'CoreLogEntry',
    'CoreFeatureFlags',
    'CoreTelemetryKeys',
    // Stand-ins and stubs.
    'DevicePermissionsStandIn',
    'CoreInterModuleStubEndpoint',
    'CoreInterModuleStubDataEndpoint',
    'CoreInterModuleStubWidgetEndpoint',
    // Backend calls.
    'CoreApiHeader',
    'CoreApiInterceptor',
    'CoreApiCall',
    // Inter-module errors.
    'CoreEndpointRegistrationClosedException',
    'CoreInvalidEndpointPayloadException',
  };

  static final _declaration = RegExp(
    r'^(?:(?:abstract|sealed|final|base|interface|mixin)\s+)*'
    r'(?:class|enum|typedef|mixin|extension(?:\s+type)?)\s+([A-Za-z_]\w*)',
    multiLine: true,
  );

  static final _export = RegExp(
    r"^export\s+'([^']+)'\s*((?:show|hide)\s+[^;]+)?;",
    multiLine: true,
  );

  /// Returns the root `lib/` folder of each package in the package config.
  static Map<String, Directory> packageRoots() {
    final configFile = File('.dart_tool/package_config.json');
    final config = jsonDecode(configFile.readAsStringSync()) as Map;
    return {
      for (final package in config['packages'] as List)
        (package as Map)['name'] as String: Directory.fromUri(
          configFile.parent.uri
              .resolve('${package['rootUri']}/')
              .resolve(package['packageUri'] as String),
        ),
    };
  }

  /// Returns the public type names [file] declares and exports.
  ///
  /// Parameters:
  /// * [file] - The library to read.
  /// * [roots] - Each package's `lib/` folder, from [packageRoots].
  /// * [follow] - Whether to follow an export into package [follow] only;
  ///   `null` follows every export.
  static Set<String> exportedNames(
    File file,
    Map<String, Directory> roots, {
    String? follow,
  }) {
    final source = file.readAsStringSync();
    final names = {
      for (final match in _declaration.allMatches(source))
        if (!match.group(1)!.startsWith('_')) match.group(1)!,
    };
    for (final match in _export.allMatches(source)) {
      final uri = match.group(1)!;
      final File target;
      if (uri.startsWith('package:')) {
        final package = uri.substring(8).split('/').first;
        if (follow != null && package != follow) continue;
        target = File(
          '${roots[package]!.path}${uri.substring(8 + package.length + 1)}',
        );
      } else {
        target = File.fromUri(file.uri.resolve(uri));
      }
      var exported = exportedNames(target, roots, follow: follow);
      final combinator = match.group(2);
      if (combinator != null) {
        final listed = combinator
            .substring(4)
            .split(',')
            .map((name) => name.trim())
            .toSet();
        exported = combinator.startsWith('show')
            ? exported.intersection(listed)
            : exported.difference(listed);
      }
      names.addAll(exported);
    }
    return names;
  }

  /// Returns the code of [file], without its comments.
  static String codeOf(File file) => file
      .readAsLinesSync()
      .where((line) => !line.trimLeft().startsWith('//'))
      .join('\n');

  /// Returns every Dart file under `lib/`.
  static Iterable<File> libFiles() =>
      Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'));
}

void main() {
  final roots = PublicSurfaceReader.packageRoots();
  final coreLibrary = File('lib/core.dart');

  group("Given Core's library", () {
    test('When its own exports are read, '
        'Then they are exactly the types in the contract', () {
      // When
      final names = PublicSurfaceReader.exportedNames(
        coreLibrary,
        roots,
        follow: 'core',
      );

      // Then
      expect(names, PublicSurfaceReader.coreTypes);
    });

    test('When its names are compared with Foundations\' names, '
        'Then none clashes', () {
      // Given
      final foundations = PublicSurfaceReader.exportedNames(
        File('${roots['foundations']!.path}foundations.dart'),
        roots,
      );

      // Then
      expect(foundations, contains('MicroAppContext'));
      expect(foundations.intersection(PublicSurfaceReader.coreTypes), isEmpty);
    });

    test('When lib/ is scanned, '
        'Then no code adds a capability to MicroAppContext', () {
      // Given
      final addsCapability = RegExp(
        r'extension\s+\w*\s*on\s+MicroAppContext\b|'
        r'class\s+\w+[^{;]*\b(?:extends|implements|with)\s+[^{;]*\bMicroAppContext\b',
      );

      // Then
      for (final file in PublicSurfaceReader.libFiles()) {
        expect(
          addsCapability.hasMatch(PublicSurfaceReader.codeOf(file)),
          isFalse,
          reason: file.path,
        );
      }
    });

    test('When its exports are read, '
        'Then none is a mocked backend response', () {
      // Given
      final mocked = RegExp('Mock|Fake|Canned|Fixture|Recorded|Replay');
      final apiClientImplementation = RegExp(
        r'class\s+\w+[^{;]*\b(?:extends|implements|with)\s+[^{;]*\bApiClient\b',
      );
      final exportedFiles = RegExp(
        "^export '(src/[^']+)'",
        multiLine: true,
      ).allMatches(coreLibrary.readAsStringSync()).map((m) => m.group(1)!);

      // Then
      for (final name in PublicSurfaceReader.coreTypes) {
        expect(mocked.hasMatch(name), isFalse, reason: name);
      }
      for (final path in exportedFiles) {
        expect(
          apiClientImplementation.hasMatch(
            PublicSurfaceReader.codeOf(File('lib/$path')),
          ),
          isFalse,
          reason: path,
        );
      }
    });
  });
}
