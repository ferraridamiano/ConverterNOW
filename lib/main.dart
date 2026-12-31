import 'dart:io';
import 'package:converterpro/app_router.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:converterpro/models/settings.dart';
import 'package:converterpro/styles/app_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:translations/app_localizations.dart';
import 'package:dynamic_color/dynamic_color.dart';
import 'package:handy_window/handy_window.dart';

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

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return DynamicColorBuilder(
      builder: (ColorScheme? lightDynamic, ColorScheme? darkDynamic) =>
          _DeviceAccentColorSync(
            lightDynamic: lightDynamic,
            child: const _AppContent(),
          ),
    );
  }
}

/// Propagates the device dynamic accent color to
/// [deviceAccentColorProvider] only when it changes, after the frame.
class _DeviceAccentColorSync extends ConsumerStatefulWidget {
  const _DeviceAccentColorSync({
    required this.lightDynamic,
    required this.child,
  });

  final ColorScheme? lightDynamic;
  final Widget child;

  @override
  ConsumerState<_DeviceAccentColorSync> createState() =>
      _DeviceAccentColorSyncState();
}

class _DeviceAccentColorSyncState
    extends ConsumerState<_DeviceAccentColorSync> {
  @override
  void initState() {
    super.initState();
    _updateAccentColor();
  }

  @override
  void didUpdateWidget(covariant _DeviceAccentColorSync oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lightDynamic?.primary != widget.lightDynamic?.primary) {
      _updateAccentColor();
    }
  }

  void _updateAccentColor() {
    final color = widget.lightDynamic?.primary;
    if (color == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(deviceAccentColorProvider.notifier).state = color;
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _AppContent extends ConsumerWidget {
  const _AppContent();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lightTheme = ref.watch(lightThemeProvider);
    final darkTheme = ref.watch(darkThemeProvider);
    final themeMode = ThemeMode
        .values[ref.watch(themeModeProvider).value ?? ThemeMode.system.index];
    final appLocale = ref.watch(actualLocaleProvider);
    final appRouter = ref.read(routerProvider);
    final scale = (ref.watch(uiScaleProvider).value ?? 100) / 100;

    return MaterialApp.router(
      routeInformationProvider: appRouter.routeInformationProvider,
      routeInformationParser: appRouter.routeInformationParser,
      routerDelegate: appRouter.routerDelegate,
      debugShowCheckedModeBanner: false,
      title: 'Converter NOW',
      themeMode: themeMode,
      theme: lightTheme,
      darkTheme: darkTheme,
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
        final mq = MediaQuery.of(context);
        // Lay out the app as if the window were smaller, then scale it
        // back up to fill the real window. This zooms the whole UI
        // (text, icons, spacing, dialogs) and lets the responsive
        // breakpoints react as if the screen were smaller.
        final content = LayoutBuilder(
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
        return !kIsWeb && Platform.isLinux
            ? HandyWindow(child: content)
            : content;
      },
    );
  }
}
