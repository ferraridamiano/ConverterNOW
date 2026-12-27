import 'package:collection/collection.dart';
import 'package:converterpro/data/default_order.dart';
import 'package:converterpro/models/settings.dart';
import 'package:converterpro/utils/utils.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class HiddenUnitsNotifier extends AsyncNotifier<Map<PROPERTYX, List>> {
  static final provider =
      AsyncNotifierProvider<HiddenUnitsNotifier, Map<PROPERTYX, List>>(
        HiddenUnitsNotifier.new,
      );

  @override
  Future<Map<PROPERTYX, List>> build() async {
    final prefs = await ref.read(sharedPref.future);

    final Map<PROPERTYX, List> newState = {};

    for (final property in defaultPropertiesOrder) {
      final storedList = prefs.getStringList(storeKey(property));
      final allUnits = defaultUnitsOrder[property]!;
      if (storedList == null) {
        newState[property] = []; // Default to no hidden units
      } else {
        final storedOrder = storedList
            .map(
              (storedString) => allUnits.firstWhereOrNull(
                (unit) => storedString == unit.toString(),
              ),
            )
            .nonNulls
            .cast()
            .toList();
        newState[property] = storedOrder;
      }
    }
    return newState;
  }

  bool set(List hiddenUnits, PROPERTYX property) {
    final currentState = state.value;
    if (currentState == null) return false;
    final allUnits = defaultUnitsOrder[property];
    if (allUnits == null) return false;

    // Check if hiddenUnits are valid for this property
    final allUnitsStrings = allUnits.map((e) => e.toString()).toSet();
    final hiddenUnitsStrings = hiddenUnits.map((e) => e.toString()).toSet();
    if (!allUnitsStrings.containsAll(hiddenUnitsStrings)) {
      return false;
    }

    // Update the state
    final newState = {...currentState};
    newState[property] = hiddenUnits;
    state = AsyncData(newState);
    // Store the new values
    _storeHiddenUnits(hiddenUnits, property);
    return true;
  }

  /// Serializes the writes so that rapid toggles cannot persist an older state
  /// after a newer one.
  Future<void> _pendingWrite = Future<void>.value();

  void _storeHiddenUnits(List hiddenUnits, PROPERTYX property) {
    final prefsFuture = ref.read(sharedPref.future);
    _pendingWrite = _pendingWrite.then((_) async {
      final prefs = await prefsFuture;
      if (hiddenUnits.isEmpty) {
        // if there aren't hidden units (all visible), just delete the
        // corresponding value from storage
        await prefs.remove(storeKey(property));
      } else {
        await prefs.setStringList(
          storeKey(property),
          hiddenUnits.map((e) => e.toString()).toList(),
        );
      }
    });
  }

  String storeKey(PROPERTYX property) =>
      'hiddenUnits_${property.toString().substring('PROPERTYX.'.length)}';
}
