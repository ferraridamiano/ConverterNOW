import 'package:converterpro/data/default_order.dart';
import 'package:converterpro/models/settings.dart';
import 'package:converterpro/utils/utils.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class PropertiesOrderNotifier extends AsyncNotifier<List<PROPERTYX>> {
  static final provider =
      AsyncNotifierProvider<PropertiesOrderNotifier, List<PROPERTYX>>(
        PropertiesOrderNotifier.new,
      );

  static const storeKey = 'propertiesOrder';

  @override
  Future<List<PROPERTYX>> build() async {
    final prefs = await ref.read(sharedPref.future);
    final List<String>? storedList = prefs.getStringList(storeKey);
    if (storedList != null) {
      final propertiesOrder = normalizeStoredOrder(
        stored: storedList,
        defaults: defaultPropertiesOrder,
        serialize: (property) =>
            property.toString().substring('PROPERTYX.'.length),
      );
      // Repair duplicated, unknown or missing entries.
      if (!listEquals(_toStorableString(propertiesOrder), storedList)) {
        await prefs.setStringList(storeKey, _toStorableString(propertiesOrder));
      }
      return propertiesOrder;
    }
    return defaultPropertiesOrder;
  }

  bool set(List<int> newOrder) {
    final currentOrdering = state.value;
    if (currentOrdering == null) {
      return false;
    }
    // Check if newOrder contains all numbers from 0 to length - 1
    final Set<int> expectedSet = List.generate(
      currentOrdering.length,
      (i) => i,
    ).toSet();
    if (newOrder.length != currentOrdering.length ||
        !newOrder.toSet().containsAll(expectedSet)) {
      return false;
    }

    final propertiesOrder = newOrder.map((e) => currentOrdering[e]).toList();
    // Update the state
    state = AsyncData(propertiesOrder);
    // Store the new values
    _storeOrder(propertiesOrder);
    return true;
  }

  /// Serializes the writes so that rapid reorders cannot persist an older order
  /// after a newer one.
  Future<void> _pendingWrite = Future<void>.value();

  void _storeOrder(List<PROPERTYX> propertiesOrder) {
    final prefsFuture = ref.read(sharedPref.future);
    _pendingWrite = _pendingWrite.then((_) async {
      final prefs = await prefsFuture;
      // If it is the default order, do not save it
      if (listEquals(propertiesOrder, defaultPropertiesOrder)) {
        await prefs.remove(storeKey);
      } else {
        await prefs.setStringList(storeKey, _toStorableString(propertiesOrder));
      }
    });
  }

  List<String> _toStorableString(List<PROPERTYX> listToConvert) => listToConvert
      .map((e) => e.toString().substring('PROPERTYX.'.length))
      .toList();
}

extension ReversedPropertiesOrdering on List<PROPERTYX> {
  Map<PROPERTYX, int> inverse() =>
      Map.fromEntries(indexed.map((e) => MapEntry(e.$2, e.$1)));
}

/// Returns [defaults] ordered as in [stored], ignoring unknown and duplicate
/// entries and appending any missing default item at the end.
List<T> normalizeStoredOrder<T>({
  required List<String> stored,
  required List<T> defaults,
  required String Function(T) serialize,
}) {
  final byKey = {for (final item in defaults) serialize(item): item};
  final seen = <T>{};
  final result = <T>[];
  for (final key in stored) {
    final item = byKey[key];
    if (item != null && seen.add(item)) {
      result.add(item);
    }
  }
  for (final item in defaults) {
    if (seen.add(item)) {
      result.add(item);
    }
  }
  return result;
}

class UnitsOrderNotifier extends AsyncNotifier<Map<PROPERTYX, List>> {
  static final provider =
      AsyncNotifierProvider<UnitsOrderNotifier, Map<PROPERTYX, List>>(
        UnitsOrderNotifier.new,
      );

  @override
  Future<Map<PROPERTYX, List>> build() async {
    var prefs = await ref.read(sharedPref.future);

    final Map<PROPERTYX, List> newState = {};

    for (final property in defaultPropertiesOrder) {
      final storedList = prefs.getStringList(storeKey(property));
      final defaultOrder = defaultUnitsOrder[property]!;
      if (storedList == null) {
        newState[property] = defaultOrder;
      } else {
        final storedOrder = normalizeStoredOrder(
          stored: storedList,
          defaults: defaultOrder,
          serialize: (unit) => unit.toString(),
        );
        // Repair duplicated, unknown or missing entries.
        if (!listEquals(_toStorableString(storedOrder), storedList)) {
          await prefs.setStringList(
            storeKey(property),
            _toStorableString(storedOrder),
          );
        }
        newState[property] = storedOrder;
      }
    }
    return newState;
  }

  bool set(List<int>? newOrder, PROPERTYX property) {
    final currentState = state.value;
    if (newOrder == null || currentState == null) {
      return false;
    }
    final currentUnitsProperty = currentState[property];
    if (currentUnitsProperty == null) return false;

    // Check if newOrder contains all numbers from 0 to length - 1
    final Set<int> expectedSet = List.generate(
      currentUnitsProperty.length,
      (i) => i,
    ).toSet();
    if (newOrder.length != currentUnitsProperty.length ||
        !newOrder.toSet().containsAll(expectedSet)) {
      return false;
    }

    final unitsOrder = newOrder.map((e) => currentUnitsProperty[e]).toList();
    // Update the state
    final newState = {...currentState};
    newState[property] = unitsOrder;
    state = AsyncData(newState);
    // Store the new values
    _storeOrder(unitsOrder, property);
    return true;
  }

  bool reorderUnhidden(
    int oldIndex,
    int newIndex,
    PROPERTYX property,
    List hiddenUnits,
  ) {
    final currentState = state.value;
    if (currentState == null) return false;
    final currentUnitsProperty = currentState[property];
    if (currentUnitsProperty == null) return false;

    final unhiddenUnits = currentUnitsProperty
        .where((e) => !hiddenUnits.contains(e))
        .toList();

    if (oldIndex < 0 ||
        oldIndex >= unhiddenUnits.length ||
        newIndex < 0 ||
        newIndex >= unhiddenUnits.length) {
      return false;
    }

    final item = unhiddenUnits.removeAt(oldIndex);
    unhiddenUnits.insert(newIndex, item);

    int unhiddenIdx = 0;
    final fullUnitsOrder = currentUnitsProperty.map((unit) {
      if (!hiddenUnits.contains(unit)) {
        return unhiddenUnits[unhiddenIdx++];
      }
      return unit;
    }).toList();

    final newState = {...currentState};
    newState[property] = fullUnitsOrder;
    state = AsyncData(newState);

    _storeOrder(fullUnitsOrder, property);
    return true;
  }

  /// Serializes the writes so that rapid reorders cannot persist an older order
  /// after a newer one.
  Future<void> _pendingWrite = Future<void>.value();

  void _storeOrder(List order, PROPERTYX property) {
    final prefsFuture = ref.read(sharedPref.future);
    _pendingWrite = _pendingWrite.then((_) async {
      final prefs = await prefsFuture;
      if (listEquals(order, defaultUnitsOrder[property])) {
        await prefs.remove(storeKey(property));
      } else {
        await prefs.setStringList(storeKey(property), _toStorableString(order));
      }
    });
  }

  String storeKey(PROPERTYX property) =>
      'unitsOrder_${property.toString().substring('PROPERTYX.'.length)}';

  List<String> _toStorableString(List listToConvert) =>
      listToConvert.map((e) => e.toString()).toList();
}
