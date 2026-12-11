/// Implementations of the Foundations contracts, and the bootstrap that starts
/// the App Shell and every micro app's example.
///
/// Hosts import this library only. It re-exports
/// `package:foundations/foundations.dart` unchanged, so a host needs no
/// separate Foundations import. Micro app packages never import it: they
/// depend on Foundations alone.
library;

export 'package:foundations/foundations.dart';

export 'src/bootstrap/core_bootstrap.dart';
export 'src/bootstrap/core_builders.dart';
export 'src/bootstrap/core_configuration.dart';
export 'src/bootstrap/core_environment_values.dart';
export 'src/bootstrap/core_host_type.dart';
export 'src/bootstrap/core_injector_overrides.dart';
export 'src/bootstrap/core_runtime.dart';
export 'src/exceptions/core_startup_exception.dart';
export 'src/exceptions/core_endpoint_registration_closed_exception.dart';
export 'src/exceptions/core_invalid_endpoint_payload_exception.dart';
export 'src/implementations/api/core_api_interceptor.dart';
export 'src/implementations/api/core_api_header.dart';
export 'src/implementations/inter_module/core_inter_module_stub_endpoint.dart';
export 'src/implementations/permissions/device_permissions_stand_in.dart';
export 'src/implementations/telemetry/core_analytics.dart';
export 'src/implementations/telemetry/core_app_logger.dart';
export 'src/implementations/telemetry/core_crash_reporter.dart';
export 'src/implementations/telemetry/core_feature_flags.dart';
export 'src/implementations/telemetry/core_telemetry_keys.dart';
