import 'dart:async';

import 'package:core_kit/core_kit.dart';
import 'package:flutter/widgets.dart';

/// Screen of the sample micro app: it shows who is signed in, sends
/// `GET /me`, and signs out through the auth micro app's endpoint.
final class SampleScreen extends StatefulWidget {
  /// Creates the screen.
  ///
  /// Parameters:
  /// * [session] - The sample's session context.
  /// * [apiClient] - The sample's API client.
  /// * [communication] - The sample's inter-module communication.
  const SampleScreen({
    required this.session,
    required this.apiClient,
    required this.communication,
    super.key,
  });

  /// Label of the action that sends the call.
  static const String callLabel = 'Send a call';

  /// Label of the sign-out action.
  static const String signOutLabel = 'Sign out';

  /// Session context the screen reads and follows.
  final SessionContext session;

  /// API client the call goes through.
  final ApiClient apiClient;

  /// Inter-module communication the sign-out request goes through.
  final InterModuleCommunication communication;

  @override
  State<SampleScreen> createState() => _SampleScreenState();
}

final class _SampleScreenState extends State<SampleScreen> {
  String? _outcome;

  Future<void> _send() async {
    final result = await widget.apiClient.send(
      const ApiRequest(method: ApiMethod.get, path: '/me'),
    );
    if (!mounted) return;
    setState(
      () => _outcome = switch (result) {
        Ok(value: final response) => 'Status ${response.statusCode}',
        Err(:final exception) => exception.type.name,
      },
    );
  }

  void _signOut() => unawaited(
    widget.communication.request(
      endpoint: const InterModuleEndpoint(url: '/auth/v1/sign-out'),
    ),
  );

  @override
  Widget build(BuildContext context) => DsPageScaffold(
    title: 'Sample',
    body: Column(
      children: [
        StreamBuilder<SessionState>(
          initialData: widget.session.current,
          stream: widget.session.changes,
          builder: (context, snapshot) => Text(switch (snapshot.data) {
            Authenticated(:final identity) => identity.displayName ?? '',
            Unauthenticated() || null => 'Signed out',
          }),
        ),
        Text(_outcome ?? 'No call yet'),
        DsButton(label: SampleScreen.callLabel, onPressed: _send),
        DsButton(label: SampleScreen.signOutLabel, onPressed: _signOut),
      ],
    ),
  );
}
