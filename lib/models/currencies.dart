import 'dart:convert';
import 'package:converterpro/models/default_exchange_rates.g.dart' as generated;
import 'package:converterpro/models/exchange_rate_sources.dart';
import 'package:converterpro/models/preferences_store.dart';
import 'package:converterpro/models/settings.dart';
import 'package:converterpro/utils/utils.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'http_client.dart' if (dart.library.io) 'http_client_io.dart';

class Currencies {
  static const defaultExchangeRates = generated.defaultExchangeRates;

  /// The conversion rates with respect to EUR
  Map<String, double> exchangeRates;

  /// The date of the last update encoded as 'yyyy-mm-dd'
  String lastUpdate;

  /// The exception thrown by the last download attempt, if it failed.
  /// Null if the last update was successful.
  Object? downloadError;

  Currencies({
    this.exchangeRates = generated.defaultExchangeRates,
    this.lastUpdate = generated.defaultExchangeRatesDate,
    this.downloadError,
  });

  /// Transform the exchangeRates map into a json that can be stored
  String toJson() => jsonEncode(exchangeRates);

  /// It transforms a previous stored data (with the toJson method) into this
  /// object
  factory Currencies.fromJson(String jsonString) {
    final exchangeRates = Map<String, double>.from(defaultExchangeRates);
    try {
      final jsonData = json.decode(jsonString);
      if (jsonData is Map) {
        for (final entry in jsonData.entries) {
          final key = entry.key;
          final value = entry.value;
          if (key is String && value is num) {
            exchangeRates[key] = value.toDouble();
          }
        }
      }
    } catch (_) {
      // Corrupted stored data: fall back to the default exchange rates.
    }
    return Currencies(exchangeRates: exchangeRates);
  }

  Currencies copyWith({
    Map<String, double>? exchangeRates,
    String? lastUpdate,
    Object? downloadError,
  }) {
    return Currencies(
      exchangeRates: exchangeRates ?? this.exchangeRates,
      lastUpdate: lastUpdate ?? this.lastUpdate,
      downloadError: downloadError,
    );
  }
}

class CurrenciesNotifier extends AsyncNotifier<Currencies> {
  static final provider = AsyncNotifierProvider<CurrenciesNotifier, Currencies>(
    CurrenciesNotifier.new,
  );

  static const _ratesKey = 'currenciesRates';
  static const _lastUpdateKey = 'lastUpdateCurrencies';

  @override
  Future<Currencies> build() async {
    final store = await ref.read(preferencesStoreProvider.future);

    final String now = DateFormat("yyyy-MM-dd").format(DateTime.now());
    // Let's search before if we already have downloaded the exchange rates
    final String? lastUpdate = store.get<String>(_lastUpdateKey);
    // if I have never updated the conversions or if I have updated before today
    // I have to update
    if (!(ref.read(revokeInternetProvider).value ?? false) &&
        (lastUpdate == null || lastUpdate != now)) {
      return _downloadCurrencies(store);
    }
    // If I already have the data of today I just use it, no need of read them
    // from the web
    return _readSavedCurrencies(store);
  }

  Future<void> forceCurrenciesDownload() async {
    final store = await ref.read(preferencesStoreProvider.future);
    state = AsyncData(await _downloadCurrencies(store));
  }

  Currencies _readSavedCurrencies(PreferencesStore store) {
    final String? lastUpdate = store.get<String>(_lastUpdateKey);
    final String? currenciesRead = store.get<String>(_ratesKey);
    if (currenciesRead != null) {
      return Currencies.fromJson(
        currenciesRead,
      ).copyWith(lastUpdate: lastUpdate);
    }
    return Currencies();
  }

  /// Updates the exchange rates with the latest values. The ECB rates are
  /// required; the IMF rates are optional and, if unavailable, the previously
  /// saved values are kept. Each download is retried once after a second.
  Future<Currencies> _downloadCurrencies(PreferencesStore store) async {
    final httpClient = createHttpClient();
    try {
      final Map<String, double> ecbRates;
      try {
        ecbRates = await _withRetry(() => fetchEcbRates(httpClient));
      } catch (e) {
        return _readSavedCurrencies(store).copyWith(downloadError: e);
      }

      Object? imfError;
      var imfRates = <String, double>{};
      final usdPerEur = ecbRates['USD'];
      if (usdPerEur != null && usdPerEur > 0) {
        try {
          imfRates = await _withRetry(
            () => fetchImfRates(httpClient, usdPerEur: usdPerEur),
          );
        } catch (e) {
          dPrint(e.toString);
          imfError = e;
        }
      } else {
        imfError = Exception('Missing USD rate in ECB response');
      }

      final lastUpdate = DateFormat("yyyy-MM-dd").format(DateTime.now());
      final exchangeRates = <String, double>{
        ..._readSavedCurrencies(store).exchangeRates,
        ...ecbRates,
        ...imfRates,
      };
      await store.set(_ratesKey, jsonEncode(exchangeRates));
      await store.set(_lastUpdateKey, lastUpdate);
      return Currencies(
        exchangeRates: exchangeRates,
        lastUpdate: lastUpdate,
        downloadError: imfError,
      );
    } finally {
      httpClient.close();
    }
  }
}

Future<T> _withRetry<T>(Future<T> Function() action) async {
  Object? error;
  for (var attempt = 0; attempt < 2; attempt++) {
    if (attempt > 0) {
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    try {
      return await action();
    } catch (e) {
      dPrint(e.toString);
      error = e;
    }
  }
  throw error!;
}
