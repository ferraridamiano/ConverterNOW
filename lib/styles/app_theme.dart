import 'package:converterpro/models/settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

final _pageTransitionsTheme = PageTransitionsTheme(
  builders: Map<TargetPlatform, PageTransitionsBuilder>.fromIterable(
    TargetPlatform.values,
    value: (e) => e == TargetPlatform.android
        ? const PredictiveBackFullscreenPageTransitionsBuilder()
        : const FadeForwardsPageTransitionsBuilder(),
  ),
);

final lightThemeProvider = Provider<ThemeData>((ref) {
  final seedColor = ref.watch(actualColorThemeProvider);
  return ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: seedColor),
    pageTransitionsTheme: _pageTransitionsTheme,
  );
});

final darkThemeProvider = Provider<ThemeData>((ref) {
  final seedColor = ref.watch(actualColorThemeProvider);
  final darkTheme = ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: Brightness.dark,
    ),
    brightness: Brightness.dark,
    pageTransitionsTheme: _pageTransitionsTheme,
  );
  if (!(ref.watch(isPureDarkProvider).value ?? false)) {
    return darkTheme;
  }
  return darkTheme.copyWith(
    scaffoldBackgroundColor: Colors.black,
    drawerTheme: const DrawerThemeData(backgroundColor: Colors.black),
    appBarTheme: const AppBarTheme(backgroundColor: Colors.black),
    bottomAppBarTheme: const BottomAppBarThemeData(color: Colors.black),
  );
});
