// Feature: Both state adapters a host can pass meet the switchable_state
// store contract.
import 'package:flutter_test/flutter_test.dart';
import 'package:switchable_state_bloc/switchable_state_bloc.dart';
import 'package:switchable_state_riverpod/switchable_state_riverpod.dart';
import 'package:switchable_state_test/switchable_state_test.dart';

void main() {
  group('Given the Cubit adapter', () {
    stateStoreContract(const CubitStateAdapter());
  });

  group('Given the Riverpod adapter, which pauses hidden watchers', () {
    stateStoreContract(
      const RiverpodStateAdapter(),
      pausesHiddenWatchers: true,
    );
  });
}
