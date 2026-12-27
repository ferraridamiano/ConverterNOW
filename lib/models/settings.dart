import 'dart:async';
import 'dart:ui';
import 'package:converterpro/models/preferences_store.dart';
import 'package:converterpro/styles/consts.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

final Map<Locale, String> mapLocale = {
  const Locale('en'): 'English',
  const Locale('bn'): 'বাংলা',
  const Locale('ca'): 'Català',
  const Locale('de'): 'Deutsch',
  const Locale('es'): 'Español',
  const Locale('fr'): 'Français',
  const Locale('el'): 'Ελληνικά',
  const Locale('hr'): 'Hrvatski',
  const Locale('id'): 'Bahasa Indonesia',
  const Locale('it'): 'Italiano',
  const Locale('ja'): '日本語',
  const Locale('nb'): 'Norsk',
  const Locale('nl'): 'Nederlands',
  const Locale('pl'): 'Polski',
  const Locale('pt'): 'Português',
  const Locale('ru'): 'Pусский',
  const Locale('tr'): 'Türkçe',
  const Locale('ar'): 'العربية',
  const Locale('zh'): '中文',
  const Locale('zh', 'TW'): '中文 (台灣)',
  const Locale('az'): 'Azərbaycan dili',
};

class SettingDefinition<T> {
  const SettingDefinition({
    required this.key,
    required this.defaultValue,
    required this.validate,
    this.includeInBackup = true,
  });

  final String key;
  final T defaultValue;
  final bool Function(T value) validate;
  final bool includeInBackup;
}

/// Registry entry used by backup/restore and reset without resorting to
/// dynamically typed providers.
abstract interface class SettingsEntry {
  String get key;
  bool get includeInBackup;
  Future<Object?> read(Ref ref);
  bool set(Ref ref, Object? value);
  bool isDefault(Object? value);
  void invalidate(Ref ref);
}

class _SettingsEntry<T> implements SettingsEntry {
  const _SettingsEntry(this.definition, this.provider);

  final SettingDefinition<T> definition;
  final AsyncNotifierProvider<SettingsNotifier<T>, T> provider;

  @override
  String get key => definition.key;

  @override
  bool get includeInBackup => definition.includeInBackup;

  @override
  Future<Object?> read(Ref ref) => ref.read(provider.future);

  @override
  bool set(Ref ref, Object? value) {
    if (value is! T) return false;
    return ref.read(provider.notifier).set(value);
  }

  @override
  bool isDefault(Object? value) => value == definition.defaultValue;

  @override
  void invalidate(Ref ref) => ref.invalidate(provider);
}

class SettingsNotifier<T> extends AsyncNotifier<T> {
  SettingsNotifier(this.definition);

  final SettingDefinition<T> definition;
  PreferencesStore? _store;

  /// Returns true if the validation succeeded, false otherwise.
  bool set(T value) {
    if (!definition.validate(value)) {
      return false;
    }
    state = AsyncData(value);
    unawaited(_persist(value));
    return true;
  }

  Future<void> _persist(T value) async {
    try {
      final PreferencesStore store;
      final cachedStore = _store;
      if (cachedStore != null) {
        store = cachedStore;
      } else {
        store = await ref.read(preferencesStoreProvider.future);
      }
      await store.setOrRemove(
        definition.key,
        value,
        defaultValue: definition.defaultValue,
      );
    } catch (error) {
      debugPrint('Failed to persist ${definition.key}: $error');
    }
  }

  @override
  Future<T> build() async {
    final store = await ref.watch(preferencesStoreProvider.future);
    _store = store;
    final stored = store.get<T>(definition.key);
    if (stored != null) {
      try {
        if (definition.validate(stored)) {
          return stored;
        }
      } catch (_) {
        // Invalid stored value: fall back to the default.
      }
    }
    return definition.defaultValue;
  }
}

AsyncNotifierProvider<SettingsNotifier<T>, T> _settingProvider<T>(
  SettingDefinition<T> definition,
) {
  return AsyncNotifierProvider<SettingsNotifier<T>, T>(
    () => SettingsNotifier(definition),
  );
}

final significantFiguresSetting = SettingDefinition<int>(
  key: 'significant_figures',
  defaultValue: 10,
  validate: (val) => val > 0 && val <= 16,
);
final significantFiguresProvider = _settingProvider(significantFiguresSetting);

final removeTrailingZerosSetting = SettingDefinition<bool>(
  key: 'remove_trailing_zeros',
  defaultValue: true,
  validate: (_) => true,
);
final removeTrailingZerosProvider = _settingProvider(
  removeTrailingZerosSetting,
);

final thousandsSeparatorSetting = SettingDefinition<bool>(
  key: 'thousands_separator',
  defaultValue: true,
  validate: (_) => true,
);
final thousandsSeparatorProvider = _settingProvider(thousandsSeparatorSetting);

final isPureDarkSetting = SettingDefinition<bool>(
  key: 'isDarkAmoled',
  defaultValue: false,
  validate: (_) => true,
);
final isPureDarkProvider = _settingProvider(isPureDarkSetting);

final uiScaleSetting = SettingDefinition<int>(
  key: 'ui_scale_percent',
  defaultValue: 100,
  validate: (val) => val >= 50 && val <= 200 && val % 10 == 0,
);
final uiScaleProvider = _settingProvider(uiScaleSetting);

final propertySelectionOnStartupSetting = SettingDefinition<bool>(
  key: 'propertySelectionOnStartup',
  defaultValue: true,
  validate: (_) => true,
);
final propertySelectionOnStartupProvider = _settingProvider(
  propertySelectionOnStartupSetting,
);

final revokeInternetSetting = SettingDefinition<bool>(
  key: 'revokeInternet',
  defaultValue: false,
  validate: (_) => true,
);
final revokeInternetProvider = _settingProvider(revokeInternetSetting);

final useDeviceColorSetting = SettingDefinition<bool>(
  key: 'useDeviceColor',
  // Here we set default theme to fallbackColorTheme (it is easier to support
  // device that does not have a color accent)
  defaultValue: false,
  validate: (_) => true,
);
final useDeviceColorProvider = _settingProvider(useDeviceColorSetting);

final colorThemeSetting = SettingDefinition<int>(
  key: 'colorTheme',
  defaultValue: fallbackColorTheme.toARGB32(),
  validate: (val) => val > 0 && val <= 0xFFFFFFFF,
);
final colorThemeProvider = _settingProvider(colorThemeSetting);

/// `null` means no accent color
final deviceAccentColorProvider = StateProvider<Color?>((ref) => null);

final actualColorThemeProvider = Provider<Color>((ref) {
  final useDeviceColor = ref.watch(useDeviceColorProvider).value ?? false;
  final colorTheme = ref.watch(colorThemeProvider).value;
  final deviceAccentColor = ref.watch(deviceAccentColorProvider);

  return useDeviceColor
      ? deviceAccentColor ?? fallbackColorTheme
      : colorTheme != null
      ? Color(colorTheme)
      : fallbackColorTheme;
});

final themeModeSetting = SettingDefinition<int>(
  key: 'currentThemeMode',
  defaultValue: ThemeMode.system.index,
  validate: (val) => val >= 0 && val < ThemeMode.values.length,
);
final themeModeProvider = _settingProvider(themeModeSetting);

final languageTagSetting = SettingDefinition<String?>(
  key: 'locale',
  defaultValue: null,
  validate: (val) =>
      val == null || mapLocale.keys.any((e) => e.toLanguageTag() == val),
);
final languageTagProvider = _settingProvider(languageTagSetting);

/// Epoch milliseconds until which the donation banner must stay hidden.
final donationBannerDismissedUntilSetting = SettingDefinition<int?>(
  key: 'donation_banner_dismissed_until',
  defaultValue: null,
  validate: (val) => val == null || val > 0,
  includeInBackup: false,
);
final donationBannerDismissedUntilProvider = _settingProvider(
  donationBannerDismissedUntilSetting,
);

/// Simple settings included in backup/restore and reset handling.
final List<SettingsEntry> settingsRegistry = List.unmodifiable([
  _SettingsEntry(significantFiguresSetting, significantFiguresProvider),
  _SettingsEntry(removeTrailingZerosSetting, removeTrailingZerosProvider),
  _SettingsEntry(thousandsSeparatorSetting, thousandsSeparatorProvider),
  _SettingsEntry(isPureDarkSetting, isPureDarkProvider),
  _SettingsEntry(uiScaleSetting, uiScaleProvider),
  _SettingsEntry(
    propertySelectionOnStartupSetting,
    propertySelectionOnStartupProvider,
  ),
  _SettingsEntry(revokeInternetSetting, revokeInternetProvider),
  _SettingsEntry(useDeviceColorSetting, useDeviceColorProvider),
  _SettingsEntry(colorThemeSetting, colorThemeProvider),
  _SettingsEntry(themeModeSetting, themeModeProvider),
  _SettingsEntry(languageTagSetting, languageTagProvider),
  _SettingsEntry(
    donationBannerDismissedUntilSetting,
    donationBannerDismissedUntilProvider,
  ),
]);

final actualLocaleProvider = Provider<Locale?>((ref) {
  final languageTag = ref.watch(languageTagProvider).value;

  if (languageTag == null) {
    final deviceLocale = PlatformDispatcher.instance.locale;
    final isSupported = mapLocale.keys.any(
      (l) => l.languageCode == deviceLocale.languageCode,
    );
    return isSupported ? deviceLocale : fallbackLocale;
  }
  return languageTagToLocale(languageTag);
});

Locale languageTagToLocale(String languageTag) {
  return mapLocale.keys.firstWhere(
    (e) => e.toLanguageTag() == languageTag,
    orElse: () => fallbackLocale,
  );
}

/// The string used to separate the integer part from the decimal one,
/// according to the currently selected language (e.g. "." in English, "," in
/// Italian). It is used both to display the conversion results and to
/// normalize the input of the user.
final decimalSeparatorProvider = Provider<String>((ref) {
  final locale = ref.watch(actualLocaleProvider);
  return NumberFormat.decimalPattern(locale?.toString()).symbols.DECIMAL_SEP;
});

/// The string used to group the integer part of a number, according to the
/// currently selected language (e.g. "," in English, "." in Italian). It is
/// used to display the conversion results and to normalize the input of the
/// user.
final groupingSeparatorProvider = Provider<String>((ref) {
  final locale = ref.watch(actualLocaleProvider);
  return NumberFormat.decimalPattern(locale?.toString()).symbols.GROUP_SEP;
});
