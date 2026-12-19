import 'dart:convert';
import 'package:http/http.dart';

/// Currencies whose exchange rate is updated daily by the European Central
/// Bank (ECB). Rates are expressed relative to EUR.
const ecbCurrencies = [
  'AUD',
  'BRL',
  'CAD',
  'CHF',
  'CNY',
  'CZK',
  'DKK',
  'GBP',
  'HKD',
  'HUF',
  'IDR',
  'ILS',
  'INR',
  'ISK',
  'JPY',
  'KRW',
  'MXN',
  'MYR',
  'NOK',
  'NZD',
  'PHP',
  'PLN',
  'RON',
  'SEK',
  'SGD',
  'THB',
  'TRY',
  'USD',
  'ZAR',
];

/// Additional currencies fetched from the International Monetary Fund (IMF),
/// mapped to their IMF country code. The IMF dataset used here (`IMF.STA,ER`)
/// provides monthly end-of-period representative rates (domestic currency per
/// USD), so these currencies are not updated daily.
const imfCurrencies = <String, String>{
  'AED': 'ARE',
  'ARS': 'ARG',
  'BDT': 'BGD',
  'BHD': 'BHR',
  'BND': 'BRN',
  'BWP': 'BWA',
  'CLP': 'CHL',
  'GEL': 'GEO',
  'JOD': 'JOR',
  'KES': 'KEN',
  'KWD': 'KWT',
  'KZT': 'KAZ',
  'MNT': 'MNG',
  'MUR': 'MUS',
  'NGN': 'NGA',
  'OMR': 'OMN',
  'PEN': 'PER',
  'PKR': 'PAK',
  'QAR': 'QAT',
  'RSD': 'SRB',
  'SAR': 'SAU',
  'TTD': 'TTO',
  'UAH': 'UKR',
  'UYU': 'URY',
  'ZMW': 'ZMB',
};

/// Maximum accepted age (in months) of an IMF observation. Older rates are
/// ignored so that clearly outdated values are not shown.
const imfMaxAgeMonths = 3;

/// Downloads the latest daily exchange rates from the ECB.
///
/// The returned map contains rates relative to EUR and includes `EUR: 1`.
Future<Map<String, double>> fetchEcbRates(Client client) async {
  final uri = Uri.https(
    'data-api.ecb.europa.eu',
    'service/data/EXR/D.${ecbCurrencies.join('+')}.EUR.SP00.A',
    {'lastNObservations': '1', 'detail': 'dataonly', 'format': 'csvdata'},
  );
  final response = await client.get(uri).timeout(const Duration(seconds: 10));
  if (response.statusCode != 200) {
    throw Exception('ECB API returned status ${response.statusCode}');
  }
  final rates = parseEcbCsv(response.body);
  for (final currency in ecbCurrencies) {
    if (!rates.containsKey(currency)) {
      throw Exception('Missing rate for $currency in ECB response');
    }
  }
  return rates;
}

/// Parses the CSV returned by the ECB data API into a map of rates relative
/// to EUR.
Map<String, double> parseEcbCsv(String body) {
  final rows = const LineSplitter()
      .convert(body)
      .map((r) => r.trim())
      .where((r) => r.isNotEmpty)
      .toList();
  if (rows.isEmpty) {
    throw const FormatException('Empty ECB CSV response');
  }
  final header = rows[0].split(',');
  final valueIndex = header.indexOf('OBS_VALUE');
  final currencyIndex = header.indexOf('CURRENCY');
  if (valueIndex == -1 || currencyIndex == -1) {
    throw const FormatException('Unexpected CSV format from ECB API');
  }
  final rates = <String, double>{'EUR': 1};
  for (var i = 1; i < rows.length; i++) {
    final elements = rows[i].split(',');
    if (elements.length <= valueIndex || elements.length <= currencyIndex) {
      continue;
    }
    final currency = elements[currencyIndex];
    final value = double.tryParse(elements[valueIndex]);
    if (value == null) continue;
    rates[currency] = value;
  }
  return rates;
}

/// Downloads the latest monthly representative exchange rates from the IMF
/// and converts them to rates relative to EUR.
///
/// [usdPerEur] is the USD rate returned by the ECB (USD per 1 EUR). Only
/// observations at most [imfMaxAgeMonths] months old are returned.
Future<Map<String, double>> fetchImfRates(
  Client client, {
  required double usdPerEur,
  DateTime? now,
}) async {
  final countries = imfCurrencies.values.toSet().join('+');
  final uri = Uri.https(
    'api.imf.org',
    'external/sdmx/2.1/data/IMF.STA,ER/$countries.XDC_USD.EOP_RT.M',
    {'lastNObservations': '1'},
  );
  final response = await client
      .get(
        uri,
        headers: {'Accept': 'application/vnd.sdmx.data+csv;version=2.0.0'},
      )
      .timeout(const Duration(seconds: 10));
  if (response.statusCode != 200) {
    throw Exception('IMF API returned status ${response.statusCode}');
  }
  return parseImfCsv(
    response.body,
    usdPerEur: usdPerEur,
    now: now ?? DateTime.now(),
  );
}

/// Parses the CSV returned by the IMF data API and converts the domestic
/// currency per USD rates into rates relative to EUR.
Map<String, double> parseImfCsv(
  String body, {
  required double usdPerEur,
  required DateTime now,
}) {
  final rows = const LineSplitter()
      .convert(body)
      .map((r) => r.trim())
      .where((r) => r.isNotEmpty)
      .toList();
  if (rows.isEmpty) {
    throw const FormatException('Empty IMF CSV response');
  }
  final header = rows[0].split(',');
  final countryIndex = header.indexOf('COUNTRY');
  final periodIndex = header.indexOf('TIME_PERIOD');
  final valueIndex = header.indexOf('OBS_VALUE');
  if (countryIndex == -1 || periodIndex == -1 || valueIndex == -1) {
    throw const FormatException('Unexpected CSV format from IMF API');
  }
  final currencyByCountry = {
    for (final entry in imfCurrencies.entries) entry.value: entry.key,
  };
  final rates = <String, double>{};
  for (var i = 1; i < rows.length; i++) {
    final elements = rows[i].split(',');
    if (elements.length <= countryIndex ||
        elements.length <= periodIndex ||
        elements.length <= valueIndex) {
      continue;
    }
    final currency = currencyByCountry[elements[countryIndex]];
    if (currency == null) continue;
    if (!isImfObservationFresh(elements[periodIndex], now)) continue;
    final value = double.tryParse(elements[valueIndex]);
    if (value == null) continue;
    rates[currency] = value * usdPerEur;
  }
  return rates;
}

/// Returns whether an IMF monthly observation (`yyyy-Mmm`) is at most
/// [imfMaxAgeMonths] months old relative to [now].
bool isImfObservationFresh(String period, DateTime now) {
  final match = RegExp(r'^(\d{4})-M(\d{2})$').firstMatch(period);
  if (match == null) return false;
  final year = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  if (month < 1 || month > 12) return false;
  final observation = DateTime.utc(year, month);
  final cutoff = DateTime.utc(now.year, now.month - imfMaxAgeMonths);
  return !observation.isBefore(cutoff);
}
