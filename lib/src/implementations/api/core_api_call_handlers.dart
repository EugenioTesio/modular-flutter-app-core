import 'package:foundations/foundations.dart';

/// Decision an interceptor gave in `onRequest`.
sealed class CoreApiCallRequestDecision {
  const CoreApiCallRequestDecision();
}

/// The call goes on, as [call].
final class CoreApiCallRequestNext extends CoreApiCallRequestDecision {
  /// Creates the decision to go on.
  ///
  /// Parameters:
  /// * [call] - The call to go on with.
  const CoreApiCallRequestNext(this.call);

  /// Call to go on with.
  final ApiCall call;
}

/// The caller gets [response], and nothing is sent.
final class CoreApiCallRequestResolve extends CoreApiCallRequestDecision {
  /// Creates the decision to answer without sending.
  ///
  /// Parameters:
  /// * [response] - The response the caller gets.
  const CoreApiCallRequestResolve(this.response);

  /// Response the caller gets.
  final ApiResponse response;
}

/// The call stops with [exception].
final class CoreApiCallRequestReject extends CoreApiCallRequestDecision {
  /// Creates the decision to stop the call.
  ///
  /// Parameters:
  /// * [exception] - The exception the caller gets.
  const CoreApiCallRequestReject(this.exception);

  /// Exception the caller gets.
  final ApiException exception;
}

/// Decision an interceptor gave in `onError`.
sealed class CoreApiCallErrorDecision {
  const CoreApiCallErrorDecision();
}

/// The next interceptor, then the caller, gets [exception].
final class CoreApiCallErrorNext extends CoreApiCallErrorDecision {
  /// Creates the decision to pass the exception on.
  ///
  /// Parameters:
  /// * [exception] - The exception to pass on.
  const CoreApiCallErrorNext(this.exception);

  /// Exception to pass on.
  final ApiException exception;
}

/// The caller gets [response] instead of the exception.
final class CoreApiCallErrorResolve extends CoreApiCallErrorDecision {
  /// Creates the decision to answer with a response.
  ///
  /// Parameters:
  /// * [response] - The response the caller gets.
  const CoreApiCallErrorResolve(this.response);

  /// Response the caller gets.
  final ApiResponse response;
}

/// The call stops with [exception], and later interceptors don't run.
final class CoreApiCallErrorReject extends CoreApiCallErrorDecision {
  /// Creates the decision to stop the call.
  ///
  /// Parameters:
  /// * [exception] - The exception the caller gets.
  const CoreApiCallErrorReject(this.exception);

  /// Exception the caller gets.
  final ApiException exception;
}

/// The call is sent again.
final class CoreApiCallErrorRetry extends CoreApiCallErrorDecision {
  /// Creates the decision to send the call again.
  const CoreApiCallErrorRetry();
}

/// Holder of the first decision given through a handler.
///
/// A decision given after another one, or after Core read the slot with
/// [close], is ignored and reported through `onIgnored`.
final class CoreApiCallDecisionSlot<T extends Object> {
  /// Creates an empty slot.
  ///
  /// Parameters:
  /// * [onIgnored] - Called for each decision the slot ignores.
  CoreApiCallDecisionSlot({required this.onIgnored});

  /// Function called for each decision the slot ignores.
  final void Function() onIgnored;

  T? _decision;
  bool _closed = false;

  /// Keeps [decision] when it is the first one and the slot is open.
  void decide(T decision) {
    if (_closed || _decision != null) {
      onIgnored();
      return;
    }
    _decision = decision;
  }

  /// Closes the slot, and returns the decision it holds, or `null` when the
  /// interceptor gave none.
  T? close() {
    _closed = true;
    return _decision;
  }
}

/// Core's [ApiCallRequestHandler]: one per call and interceptor.
final class CoreApiCallRequestHandler implements ApiCallRequestHandler {
  /// Creates a handler that records into [slot].
  ///
  /// Parameters:
  /// * [slot] - Where the decision goes.
  CoreApiCallRequestHandler(this.slot);

  /// Where the decision goes.
  final CoreApiCallDecisionSlot<CoreApiCallRequestDecision> slot;

  @override
  void next(ApiCall call) => slot.decide(CoreApiCallRequestNext(call));

  @override
  void resolve(ApiResponse response) =>
      slot.decide(CoreApiCallRequestResolve(response));

  @override
  void reject(ApiException exception) =>
      slot.decide(CoreApiCallRequestReject(exception));
}

/// Core's [ApiCallErrorHandler]: one per failed call and interceptor.
final class CoreApiCallErrorHandler implements ApiCallErrorHandler {
  /// Creates a handler that records into [slot].
  ///
  /// Parameters:
  /// * [slot] - Where the decision goes.
  CoreApiCallErrorHandler(this.slot);

  /// Where the decision goes.
  final CoreApiCallDecisionSlot<CoreApiCallErrorDecision> slot;

  @override
  void next(ApiException exception) =>
      slot.decide(CoreApiCallErrorNext(exception));

  @override
  void resolve(ApiResponse response) =>
      slot.decide(CoreApiCallErrorResolve(response));

  @override
  void reject(ApiException exception) =>
      slot.decide(CoreApiCallErrorReject(exception));

  @override
  void retry() => slot.decide(const CoreApiCallErrorRetry());
}
