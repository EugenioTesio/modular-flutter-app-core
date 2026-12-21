/// @docImport 'src/core_kit_auth.dart';
/// @docImport 'src/exceptions/core_kit_auth_conflict_exception.dart';
///
/// Core, with the auth micro app wired into a host's configuration in one
/// call.
///
/// Hosts that need sign-in import this library only, and depend on this
/// package in place of Core.
///
/// This library exports:
/// * `package:core/core.dart` unchanged, and through it Foundations;
/// * `package:auth_microapp/auth_microapp.dart` unchanged;
/// * [CoreKitAuth], whose [CoreKitAuth.withAuth] adds sign-in to a Core
///   configuration;
/// * [CoreKitAuthConflictException] and [CoreKitAuthConflictType], which say
///   why a configuration can't get sign-in that way.
library;

export 'package:auth_microapp/auth_microapp.dart';
export 'package:core/core.dart';

export 'src/core_kit_auth.dart';
export 'src/exceptions/core_kit_auth_conflict_exception.dart';
