import 'dart:io';
import 'package:converterpro/app_router.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:converterpro/models/settings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:translations/app_localizations.dart';
import 'package:dynamic_color/dynamic_color.dart';

void main() async {
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Josefin Sans',
    ], await rootBundle.loadString('assets/fonts/OFL.txt'));
    yield LicenseEntryWithLineBreaks(
      ['Noto Emoji Region Flags'],
      await rootBundle.loadString(
        'assets/licenses/noto_emoji_region_flags.txt',
      ),
    );
  });

  // On web, reflect imperative navigations (e.g. the pushed Settings page) in
  // the URL bar. Without this, go_router keeps the URL of the base route.
  GoRouter.optionURLReflectsImperativeAPIs = true;

  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: MyApp()));
}

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DynamicColorBuilder(
      builder: (ColorScheme? lightDynamic, ColorScheme? darkDynamic) {
        if (lightDynamic != null) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => ref.read(deviceAccentColorProvider.notifier).state =
                lightDynamic.primary,
          );
        }

        return Consumer(
          builder: (context, ref, child) {
            final colorTheme = ref.watch(actualColorThemeProvider);
            ThemeData lightTheme = ThemeData(
              colorScheme: ColorScheme.fromSeed(seedColor: colorTheme),
            );
            ThemeData darkTheme = ThemeData(
              colorScheme: ColorScheme.fromSeed(
                seedColor: colorTheme,
                brightness: Brightness.dark,
              ),
              brightness: Brightness.dark,
            );
            ThemeData amoledTheme = darkTheme.copyWith(
              scaffoldBackgroundColor: Colors.black,
              drawerTheme: const DrawerThemeData(backgroundColor: Colors.black),
              appBarTheme: const AppBarTheme(backgroundColor: Colors.black),
              bottomAppBarTheme: const BottomAppBarThemeData(
                color: Colors.black,
              ),
            );

            final pageTransitionsTheme = PageTransitionsTheme(
              builders:
                  Map<TargetPlatform, PageTransitionsBuilder>.fromIterable(
                    TargetPlatform.values,
                    value: (e) => e == TargetPlatform.android
                        ? const PredictiveBackFullscreenPageTransitionsBuilder()
                        : const FadeForwardsPageTransitionsBuilder(),
                  ),
            );
            lightTheme = lightTheme.copyWith(
              pageTransitionsTheme: pageTransitionsTheme,
            );
            darkTheme = darkTheme.copyWith(
              pageTransitionsTheme: pageTransitionsTheme,
            );
            amoledTheme = amoledTheme.copyWith(
              pageTransitionsTheme: pageTransitionsTheme,
            );
            final ThemeMode themeMode =
                ThemeMode.values[ref.watch(themeModeProvider).value ??
                    ThemeMode.system.index];
            final appLocale = ref.watch(actualLocaleProvider);
            final appRouter = ref.read(routerProvider);

            return MaterialApp.router(
              routeInformationProvider: appRouter.routeInformationProvider,
              routeInformationParser: appRouter.routeInformationParser,
              routerDelegate: appRouter.routerDelegate,
              debugShowCheckedModeBanner: false,
              title: 'Converter NOW',
              themeMode: themeMode,
              theme: lightTheme,
              darkTheme: (ref.watch(isPureDarkProvider).value ?? false)
                  ? amoledTheme
                  : darkTheme,
              supportedLocales: mapLocale.keys,
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              locale: appLocale,
              builder: (context, child) {
                if (!kIsWeb &&
                    !Platform.isLinux &&
                    !Platform.isWindows &&
                    !Platform.isMacOS) {
                  return child ?? const SizedBox();
                }
                final scale = (ref.watch(uiScaleProvider).value ?? 100) / 100;
                final mq = MediaQuery.of(context);
                // Lay out the app as if the window were smaller, then scale it
                // back up to fill the real window. This zooms the whole UI
                // (text, icons, spacing, dialogs) and lets the responsive
                // breakpoints react as if the screen were smaller.
                return LayoutBuilder(
                  builder: (context, constraints) {
                    final virtualSize = constraints.biggest / scale;
                    return MediaQuery(
                      data: mq.copyWith(
                        size: virtualSize,
                        padding: mq.padding / scale,
                        viewInsets: mq.viewInsets / scale,
                        viewPadding: mq.viewPadding / scale,
                      ),
                      // OverflowBox relaxes the tight window constraints so the
                      // child can be laid out at the virtual size; Transform
                      // then scales it back to fill the window exactly.
                      child: OverflowBox(
                        alignment: Alignment.topLeft,
                        minWidth: virtualSize.width,
                        maxWidth: virtualSize.width,
                        minHeight: virtualSize.height,
                        maxHeight: virtualSize.height,
                        child: Transform.scale(
                          scale: scale,
                          alignment: Alignment.topLeft,
                          child: SizedBox(
                            width: virtualSize.width,
                            height: virtualSize.height,
                            child: child ?? const SizedBox(),
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }
}
