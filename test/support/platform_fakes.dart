// In-memory doubles of the plugins Core uses, installed through their
// platform interfaces (research R24). No device or platform channel is
// involved.
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/test/test_flutter_secure_storage_platform.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart'
    as geo;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:permission_handler_platform_interface/permission_handler_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

/// Plugin that a test makes throw.
enum PlatformFakeTarget {
  /// The general store: every read and write throws.
  generalStore,

  /// The secure store: every read and write throws.
  secureStore,

  /// The permission plugin: every check and request throws.
  permissions,

  /// The location plugin: every check throws.
  location,
}

/// In-memory doubles of every plugin Core uses, with settable answers.
///
/// Call [PlatformFakes.install] in `setUp`, then change answers or add
/// exceptions on the returned instance.
final class PlatformFakes {
  PlatformFakes._({
    required this.generalStore,
    required this.secureValues,
    required this.permissions,
    required this.location,
    required this.throwing,
  });

  /// Installs fresh doubles for every plugin and returns them.
  ///
  /// [generalValues] and [secureValues] prefill the stores, keyed by the
  /// stored key. [appVersion] and [buildNumber] are what app information
  /// reads.
  static PlatformFakes install({
    Map<String, Object> generalValues = const {},
    Map<String, String> secureValues = const {},
    String appName = 'Sample',
    String appVersion = '1.4.0',
    String buildNumber = '42',
  }) {
    TestWidgetsFlutterBinding.ensureInitialized();
    final throwing = <PlatformFakeTarget>{};
    final fakes = PlatformFakes._(
      generalStore: FakeSharedPreferencesAsync(throwing, generalValues),
      secureValues: Map.of(secureValues),
      permissions: FakePermissionHandlerPlatform(throwing),
      location: FakeGeolocatorPlatform(throwing),
      throwing: throwing,
    );
    SharedPreferencesAsyncPlatform.instance = fakes.generalStore;
    FlutterSecureStoragePlatform.instance = FakeSecureStoragePlatform(
      throwing,
      fakes.secureValues,
    );
    PermissionHandlerPlatform.instance = fakes.permissions;
    geo.GeolocatorPlatform.instance = fakes.location;
    PackageInfo.setMockInitialValues(
      appName: appName,
      packageName: 'com.example.sample',
      version: appVersion,
      buildNumber: buildNumber,
      buildSignature: '',
    );
    return fakes;
  }

  /// Installs empty doubles again, so no test sees another's values or
  /// exceptions.
  static void reset() => install();

  /// Double of the general store.
  final FakeSharedPreferencesAsync generalStore;

  /// Values of the secure store, keyed by the stored key.
  final Map<String, String> secureValues;

  /// Double of the permission plugin.
  final FakePermissionHandlerPlatform permissions;

  /// Double of the location plugin.
  final FakeGeolocatorPlatform location;

  /// Plugins that throw right now. Add or remove entries at any time.
  final Set<PlatformFakeTarget> throwing;

  /// Values of the general store, keyed by the stored key.
  Future<Map<String, Object>> generalValues() => generalStore.getPreferences(
    const GetPreferencesParameters(filter: PreferencesFilters()),
    const SharedPreferencesOptions(),
  );
}

/// Error that a failing double throws, as a plugin would.
abstract final class PlatformFakeErrors {
  /// Returns the error that a failing [target] throws.
  static PlatformException of(PlatformFakeTarget target) => PlatformException(
    code: 'fake_exception',
    message: '${target.name} failed',
  );
}

/// General store kept in memory, which can be made to fail.
final class FakeSharedPreferencesAsync extends InMemorySharedPreferencesAsync {
  /// Creates a store that holds a copy of [values].
  FakeSharedPreferencesAsync(this._throwing, Map<String, Object> values)
    : super.withData(values);

  final Set<PlatformFakeTarget> _throwing;

  void _check() {
    if (_throwing.contains(PlatformFakeTarget.generalStore)) {
      throw PlatformFakeErrors.of(PlatformFakeTarget.generalStore);
    }
  }

  @override
  Future<bool> setString(
    String key,
    String value,
    SharedPreferencesOptions options,
  ) async {
    _check();
    return super.setString(key, value, options);
  }

  @override
  Future<bool> setBool(
    String key,
    bool value,
    SharedPreferencesOptions options,
  ) async {
    _check();
    return super.setBool(key, value, options);
  }

  @override
  Future<bool> setDouble(
    String key,
    double value,
    SharedPreferencesOptions options,
  ) async {
    _check();
    return super.setDouble(key, value, options);
  }

  @override
  Future<bool> setInt(
    String key,
    int value,
    SharedPreferencesOptions options,
  ) async {
    _check();
    return super.setInt(key, value, options);
  }

  @override
  Future<bool> setStringList(
    String key,
    List<String> value,
    SharedPreferencesOptions options,
  ) async {
    _check();
    return super.setStringList(key, value, options);
  }

  @override
  Future<String?> getString(String key, SharedPreferencesOptions options) {
    _check();
    return super.getString(key, options);
  }

  @override
  Future<bool?> getBool(String key, SharedPreferencesOptions options) {
    _check();
    return super.getBool(key, options);
  }

  @override
  Future<double?> getDouble(String key, SharedPreferencesOptions options) {
    _check();
    return super.getDouble(key, options);
  }

  @override
  Future<int?> getInt(String key, SharedPreferencesOptions options) {
    _check();
    return super.getInt(key, options);
  }

  @override
  Future<List<String>?> getStringList(
    String key,
    SharedPreferencesOptions options,
  ) {
    _check();
    return super.getStringList(key, options);
  }

  @override
  Future<bool> clear(
    ClearPreferencesParameters parameters,
    SharedPreferencesOptions options,
  ) {
    _check();
    return super.clear(parameters, options);
  }

  @override
  Future<Set<String>> getKeys(
    GetPreferencesParameters parameters,
    SharedPreferencesOptions options,
  ) {
    _check();
    return super.getKeys(parameters, options);
  }
}

/// Secure store kept in memory, which can be made to fail.
final class FakeSecureStoragePlatform extends TestFlutterSecureStoragePlatform {
  /// Creates a store over [data].
  FakeSecureStoragePlatform(this._throwing, super.data);

  final Set<PlatformFakeTarget> _throwing;

  void _check() {
    if (_throwing.contains(PlatformFakeTarget.secureStore)) {
      throw PlatformFakeErrors.of(PlatformFakeTarget.secureStore);
    }
  }

  @override
  Future<bool> containsKey({
    required String key,
    required Map<String, String> options,
  }) async {
    _check();
    return super.containsKey(key: key, options: options);
  }

  @override
  Future<void> delete({
    required String key,
    required Map<String, String> options,
  }) async {
    _check();
    return super.delete(key: key, options: options);
  }

  @override
  Future<void> deleteAll({required Map<String, String> options}) async {
    _check();
    return super.deleteAll(options: options);
  }

  @override
  Future<String?> read({
    required String key,
    required Map<String, String> options,
  }) async {
    _check();
    return super.read(key: key, options: options);
  }

  @override
  Future<Map<String, String>> readAll({
    required Map<String, String> options,
  }) async {
    _check();
    return super.readAll(options: options);
  }

  @override
  Future<void> write({
    required String key,
    required String value,
    required Map<String, String> options,
  }) async {
    _check();
    return super.write(key: key, value: value, options: options);
  }
}

/// Permission plugin whose answers a test sets.
final class FakePermissionHandlerPlatform extends PermissionHandlerPlatform
    with MockPlatformInterfaceMixin {
  /// Creates a plugin that answers [PermissionStatus.denied] by default.
  FakePermissionHandlerPlatform(this._throwing);

  final Set<PlatformFakeTarget> _throwing;

  /// Status that each permission has now.
  final Map<Permission, PermissionStatus> statuses = {};

  /// Status that a request gives, per permission; it also becomes the
  /// permission's status. Defaults to the current status.
  final Map<Permission, PermissionStatus> requestAnswers = {};

  /// Service status of each permission; defaults to enabled.
  final Map<Permission, ServiceStatus> serviceStatuses = {};

  /// Every permission requested, in order.
  final List<Permission> requested = [];

  /// Number of times the app settings were opened.
  int openedSettings = 0;

  void _check() {
    if (_throwing.contains(PlatformFakeTarget.permissions)) {
      throw PlatformFakeErrors.of(PlatformFakeTarget.permissions);
    }
  }

  @override
  Future<PermissionStatus> checkPermissionStatus(Permission permission) async {
    _check();
    return statuses[permission] ?? PermissionStatus.denied;
  }

  @override
  Future<ServiceStatus> checkServiceStatus(Permission permission) async {
    _check();
    return serviceStatuses[permission] ?? ServiceStatus.enabled;
  }

  @override
  Future<bool> openAppSettings() async {
    _check();
    openedSettings++;
    return true;
  }

  @override
  Future<Map<Permission, PermissionStatus>> requestPermissions(
    List<Permission> permissions,
  ) async {
    _check();
    requested.addAll(permissions);
    return {
      for (final permission in permissions)
        permission: statuses[permission] =
            requestAnswers[permission] ??
            statuses[permission] ??
            PermissionStatus.denied,
    };
  }

  @override
  Future<bool> shouldShowRequestPermissionRationale(
    Permission permission,
  ) async {
    _check();
    return false;
  }
}

/// Location plugin whose answers a test sets.
final class FakeGeolocatorPlatform extends geo.GeolocatorPlatform
    with MockPlatformInterfaceMixin {
  /// Creates a plugin with the location service on and precise accuracy.
  FakeGeolocatorPlatform(this._throwing);

  final Set<PlatformFakeTarget> _throwing;

  /// Whether the device's location service is on.
  bool serviceEnabled = true;

  /// Accuracy the user granted.
  geo.LocationAccuracyStatus accuracy = geo.LocationAccuracyStatus.precise;

  /// Location permission the plugin reports.
  geo.LocationPermission permission = geo.LocationPermission.whileInUse;

  void _check() {
    if (_throwing.contains(PlatformFakeTarget.location)) {
      throw PlatformFakeErrors.of(PlatformFakeTarget.location);
    }
  }

  @override
  Future<geo.LocationPermission> checkPermission() async {
    _check();
    return permission;
  }

  @override
  Future<geo.LocationPermission> requestPermission() async {
    _check();
    return permission;
  }

  @override
  Future<bool> isLocationServiceEnabled() async {
    _check();
    return serviceEnabled;
  }

  @override
  Future<geo.LocationAccuracyStatus> getLocationAccuracy() async {
    _check();
    return accuracy;
  }

  /// Purpose keys of every temporary precise location request.
  final List<String> temporaryAccuracyRequests = [];

  /// Accuracy a temporary precise location request grants; defaults to
  /// precise.
  geo.LocationAccuracyStatus temporaryAccuracyAnswer =
      geo.LocationAccuracyStatus.precise;

  @override
  Future<geo.LocationAccuracyStatus> requestTemporaryFullAccuracy({
    required String purposeKey,
  }) async {
    _check();
    temporaryAccuracyRequests.add(purposeKey);
    return accuracy = temporaryAccuracyAnswer;
  }
}
