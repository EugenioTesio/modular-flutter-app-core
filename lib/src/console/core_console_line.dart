/// @docImport 'core_console.dart';
library;

import 'package:flutter/foundation.dart';

/// Tag that opens every console record and names what the record is about.
enum CoreConsoleTag {
  /// Analytics events and screen views.
  analytics('analytics'),

  /// Reported and uncaught errors.
  crash('crash'),

  /// Log entries.
  log('log'),

  /// Feature flag changes and fallbacks.
  flags('flags'),

  /// Backend calls and their outcomes.
  network('network'),

  /// Inter-module calls and their answers.
  interModule('inter-module'),

  /// Navigation calls and their outcomes.
  navigation('navigation'),

  /// Session changes.
  session('session'),

  /// Store reads and writes.
  storage('storage'),

  /// Device permission checks and requests.
  permissions('permissions'),

  /// Startup summary.
  startup('startup');

  const CoreConsoleTag(this.label);

  /// Text printed between the brackets, such as `inter-module`.
  final String label;
}

/// Direction of a console record, seen from the micro app that owns it.
enum CoreConsoleDirection {
  /// Something the owner sent, such as a request or an event.
  sent,

  /// Something the owner received, such as an answer or a session change.
  received,
}

/// Mark printed in parentheses at the end of a record.
enum CoreConsoleMark {
  /// Answer that a stub endpoint gave.
  stub('stub'),

  /// Behavior of a stand-in, such as the device permissions stand-in.
  standIn('stand-in'),

  /// Error that no code caught.
  uncaught('uncaught'),

  /// Second sending of an API call, after an interceptor asked for a retry.
  retry('retry');

  const CoreConsoleMark(this.label);

  /// Text printed for the mark, such as `stand-in`.
  final String label;
}

/// Value that holds one console record before it is printed.
///
/// Use this inside Core to describe an event once, then hand it to
/// [CoreConsole.emit], which masks it and logs it in one call.
///
/// This is **not** exported: hosts never build records.
///
/// Rules:
/// * The first line reads
///   `[<tag> #<callId>] <owner> <direction> <details> (<marks>)`, where the
///   call id, the direction, and the marks are left out when absent.
/// * Each continuation line is indented by 4 spaces.
/// * [details] must already be masked, scrubbed, and shortened by the
///   [CoreConsole] helpers. The console still masks JWTs in the whole
///   record.
@immutable
final class CoreConsoleLine {
  /// Creates a console record.
  ///
  /// Parameters:
  /// * [tag] - What the record is about.
  /// * [owner] - The micro app id, or [hostOwner].
  /// * [details] - The rest of the first line.
  /// * [callId] - Optional id that pairs a request with its outcome.
  /// * [direction] - Optional direction; `null` only for the startup
  ///   summary.
  /// * [marks] - Optional marks; defaults to none.
  /// * [continuation] - Optional lines under the first, such as stack
  ///   frames; defaults to none.
  const CoreConsoleLine({
    required this.tag,
    required this.owner,
    required this.details,
    this.callId,
    this.direction,
    this.marks = const [],
    this.continuation = const [],
  });

  /// Owner of records that belong to the host or to Core itself.
  static const hostOwner = 'host';

  /// What the record is about.
  final CoreConsoleTag tag;

  /// Micro app id that the record belongs to, or [hostOwner].
  final String owner;

  /// Rest of the first line, already masked and shortened.
  final String details;

  /// Optional id that pairs a request with its outcome, unique within one
  /// console.
  final int? callId;

  /// Optional direction, seen from [owner].
  final CoreConsoleDirection? direction;

  /// Marks printed at the end of the first line, in order.
  final List<CoreConsoleMark> marks;

  /// Lines printed under the first one, each indented by 4 spaces.
  final List<String> continuation;

  /// Returns the record as printed, before the console's last masking pass.
  String format() {
    final text = StringBuffer('[${tag.label}');
    if (callId != null) text.write(' #$callId');
    text.write('] $owner');
    if (direction != null) text.write(' ${direction!.name}');
    text.write(' $details');
    if (marks.isNotEmpty) {
      text.write(' (${marks.map((mark) => mark.label).join(', ')})');
    }
    for (final line in continuation) {
      text.write('\n    $line');
    }
    return text.toString();
  }

  @override
  bool operator ==(Object other) =>
      other is CoreConsoleLine &&
      other.tag == tag &&
      other.owner == owner &&
      other.details == details &&
      other.callId == callId &&
      other.direction == direction &&
      listEquals(other.marks, marks) &&
      listEquals(other.continuation, continuation);

  @override
  int get hashCode => Object.hash(
    tag,
    owner,
    details,
    callId,
    direction,
    Object.hashAll(marks),
    Object.hashAll(continuation),
  );

  @override
  String toString() => format();
}
