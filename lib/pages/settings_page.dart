import 'dart:convert';
import 'dart:io';
import 'package:converterpro/models/currencies.dart';
import 'package:converterpro/models/import_export.dart';
import 'package:converterpro/models/settings.dart';
import 'package:converterpro/utils/palette.dart';
import 'package:converterpro/utils/utils.dart';
import 'package:converterpro/utils/utils_widgets.dart';
import 'package:converterpro/utils/fraction.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:translations/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:vector_graphics/vector_graphics.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  static const List<int> significantFiguresList = [6, 8, 10, 12, 14];
  static const BorderRadiusGeometry borderRadius = BorderRadius.all(
    Radius.circular(30),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;

    final mapTheme = {
      ThemeMode.system.index: (
        title: l10n.system,
        icon: Icons.brightness_auto_outlined,
      ),
      ThemeMode.dark.index: (title: l10n.dark, icon: Icons.dark_mode_outlined),
      ThemeMode.light.index: (
        title: l10n.light,
        icon: Icons.light_mode_outlined,
      ),
    };
    final languageTag = ref.watch(languageTagProvider).value;
    const isPlaystore = bool.fromEnvironment(
      'IS_PLAYSTORE',
      defaultValue: false,
    );
    final donationBannerDismissedUntil = ref
        .watch(donationBannerDismissedUntilProvider)
        .value;
    final showDonationBanner =
        !isPlaystore &&
        (donationBannerDismissedUntil == null ||
            DateTime.now().millisecondsSinceEpoch >=
                donationBannerDismissedUntil);

    final iconColor = getIconColor(Theme.of(context));
    final titlesStyle = Theme.of(context).textTheme.titleSmall?.copyWith(
      color: switch (Theme.brightnessOf(context)) {
        Brightness.light => Theme.of(context).primaryColor,
        Brightness.dark => HSLColor.fromColor(
          Theme.of(context).primaryColor,
        ).withLightness(0.7).toColor(),
      },
    );

    return Material(
      type: MaterialType.transparency,
      child: PopScope(
        // When Settings has been pushed on top of a conversion page, allow the
        // pop so the back gesture animates the transition back to it. When it
        // is the first page (e.g. opened via deep link), fall back to the
        // conversions page.
        canPop: context.canPop(),
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop) {
            context.go('/');
          }
        },
        child: CustomScrollView(
          slivers: <Widget>[
            SliverAppBar.large(title: Text(l10n.settings)),
            SliverList(
              delegate: SliverChildListDelegate(
                [
                  if (!isPlaystore)
                    AnimatedCrossFade(
                      duration: const Duration(milliseconds: 350),
                      sizeCurve: Curves.easeInOut,
                      firstCurve: Curves.easeOut,
                      secondCurve: Curves.easeIn,
                      alignment: AlignmentDirectional.topCenter,
                      crossFadeState: showDonationBanner
                          ? CrossFadeState.showFirst
                          : CrossFadeState.showSecond,
                      firstChild: Padding(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          16,
                          8,
                          16,
                          8,
                        ),
                        child: AnimatedSlide(
                          offset: showDonationBanner
                              ? Offset.zero
                              : const Offset(0, 0.5),
                          duration: const Duration(milliseconds: 350),
                          curve: Curves.easeInOut,
                          child: _DonationBanner(
                            onDismiss: () => ref
                                .read(
                                  donationBannerDismissedUntilProvider.notifier,
                                )
                                .set(
                                  DateTime.now()
                                      .add(const Duration(days: 21))
                                      .millisecondsSinceEpoch,
                                ),
                            onDonate: () => launchURL(
                              Uri(
                                scheme: 'https',
                                host: 'paypal.me',
                                path: '/DemApps',
                              ),
                            ),
                          ),
                        ),
                      ),
                      secondChild: const SizedBox(
                        width: double.infinity,
                        height: 0,
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 16),
                    child: Text(l10n.appearance, style: titlesStyle),
                  ),
                  DropdownListTile(
                    key: const ValueKey('language'),
                    leading: Icon(Icons.language, color: iconColor),
                    title: l10n.language,
                    items: [l10n.system, ...mapLocale.values],
                    value: languageTag == null
                        ? l10n.system
                        : mapLocale[languageTagToLocale(languageTag)]!,
                    onChanged: (String? string) {
                      if (string == null) return;
                      ref
                          .read(languageTagProvider.notifier)
                          .set(
                            string == l10n.system
                                ? null
                                : mapLocale.keys
                                      .firstWhere(
                                        (element) =>
                                            mapLocale[element] == string,
                                      )
                                      .toLanguageTag(),
                          );
                    },
                  ),
                  if (kIsWeb || Platform.isLinux || Platform.isWindows)
                    _UiScaleTile(iconColor: iconColor),
                  SegmentedButtonListTile(
                    leading: Icon(Icons.contrast, color: iconColor),
                    title: l10n.theme,
                    items: mapTheme.values.toList(),
                    value: mapTheme[ref.watch(themeModeProvider).value ?? 0]!
                        .title,
                    onChanged: (String? string) {
                      if (string != null) {
                        ref
                            .read(themeModeProvider.notifier)
                            .set(
                              mapTheme.keys
                                  .where(
                                    (key) => mapTheme[key]?.title == string,
                                  )
                                  .single,
                            );
                      }
                    },
                  ),
                  SwitchListTile(
                    secondary: Icon(Icons.dark_mode_outlined, color: iconColor),
                    title: Text(l10n.pureBlackTheme),
                    value: ref.watch(isPureDarkProvider).value ?? false,
                    onChanged: (bool val) {
                      ref.read(isPureDarkProvider.notifier).set(val);
                    },
                    shape: const RoundedRectangleBorder(
                      borderRadius: borderRadius,
                    ),
                  ),
                  ListTile(
                    title: Text(l10n.themeColor),
                    leading: Icon(Icons.palette_outlined, color: iconColor),
                    shape: const RoundedRectangleBorder(
                      borderRadius: borderRadius,
                    ),
                    trailing: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(24 / 2),
                          color: ref.watch(actualColorThemeProvider),
                        ),
                      ),
                    ),
                    onTap: () => showDialog(
                      context: context,
                      builder: (context) => const ColorPickerDialog(),
                    ),
                  ),
                  SwitchListTile(
                    secondary: Icon(Icons.apps_rounded, color: iconColor),
                    title: Text(l10n.propertySelectionOnStartup),
                    subtitle: Text(l10n.propertySelectionOnStartupSubtitle),
                    value:
                        ref.watch(propertySelectionOnStartupProvider).value ??
                        true,
                    onChanged: (bool val) {
                      ref
                          .read(propertySelectionOnStartupProvider.notifier)
                          .set(val);
                    },
                    shape: const RoundedRectangleBorder(
                      borderRadius: borderRadius,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: 16,
                      top: 16,
                    ),
                    child: Text(l10n.conversions, style: titlesStyle),
                  ),
                  if (!kIsWeb)
                    SwitchListTile(
                      secondary: Icon(Icons.public_off, color: iconColor),
                      title: Text(l10n.revokeInternetAccess),
                      value: ref.watch(revokeInternetProvider).value ?? false,
                      onChanged: (bool val) {
                        if (val) {
                          showDialog(
                            context: context,
                            builder: (context) {
                              return AlertDialog(
                                title: Text(l10n.revokeInternetAccess),
                                content: SizedBox(
                                  width: 500,
                                  child: Text(
                                    l10n.revokeInternetExplanation,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodyLarge,
                                  ),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () {
                                      Navigator.of(context).pop();
                                      // Introduce a tiny delay to let the user see the
                                      // switch to turn on
                                      final revokeInternetNotifier = ref.read(
                                        revokeInternetProvider.notifier,
                                      );
                                      Future.delayed(
                                        const Duration(milliseconds: 200),
                                        () => revokeInternetNotifier.set(val),
                                      );
                                    },
                                    child: Text(l10n.ok),
                                  ),
                                ],
                              );
                            },
                          );
                        } else {
                          ref.read(revokeInternetProvider.notifier).set(val);
                          ref
                              .read(CurrenciesNotifier.provider.notifier)
                              .forceCurrenciesDownload();
                        }
                      },
                      shape: const RoundedRectangleBorder(
                        borderRadius: borderRadius,
                      ),
                    ),
                  SwitchListTile(
                    secondary: SvgPicture(
                      const AssetBytesLoader(
                        'assets/app_icons_opti/remove_trailing_zeros.svg.vec',
                      ),
                      width: 25,
                      colorFilter: ColorFilter.mode(iconColor, BlendMode.srcIn),
                    ),
                    title: Text(l10n.removeTrailingZeros),
                    value: ref.watch(removeTrailingZerosProvider).value ?? true,
                    onChanged: (bool val) {
                      ref.read(removeTrailingZerosProvider.notifier).set(val);
                    },
                    shape: const RoundedRectangleBorder(
                      borderRadius: borderRadius,
                    ),
                  ),
                  SwitchListTile(
                    key: const ValueKey('thousandsSeparator'),
                    secondary: Icon(Icons.numbers, color: iconColor),
                    title: Text(l10n.thousandsSeparator),
                    value: ref.watch(thousandsSeparatorProvider).value ?? true,
                    onChanged: (bool val) {
                      ref.read(thousandsSeparatorProvider.notifier).set(val);
                    },
                    shape: const RoundedRectangleBorder(
                      borderRadius: borderRadius,
                    ),
                  ),
                  DropdownListTile(
                    leading: SvgPicture(
                      const AssetBytesLoader(
                        'assets/app_icons_opti/significant_figures.svg.vec',
                      ),
                      width: 25,
                      colorFilter: ColorFilter.mode(iconColor, BlendMode.srcIn),
                    ),
                    title: l10n.significantFigures,
                    items: significantFiguresList
                        .map((e) => e.toString())
                        .toList(),
                    value: (ref.watch(significantFiguresProvider).value ?? 10)
                        .toString(),
                    onChanged: (String? string) {
                      if (string != null) {
                        ref
                            .read(significantFiguresProvider.notifier)
                            .set(int.parse(string));
                      }
                    },
                  ),
                  SwitchListTile(
                    key: const ValueKey('fractionDisplay'),
                    secondary: Icon(Icons.straighten, color: iconColor),
                    title: Text(l10n.fractionDisplay),
                    subtitle: Text(l10n.fractionDisplaySubtitle),
                    value: ref.watch(fractionDisplayProvider).value ?? false,
                    onChanged: (bool val) {
                      ref.read(fractionDisplayProvider.notifier).set(val);
                    },
                    shape: const RoundedRectangleBorder(
                      borderRadius: borderRadius,
                    ),
                  ),
                  DropdownListTile(
                    key: const ValueKey('fractionPrecision'),
                    leading: Icon(Icons.tune, color: iconColor),
                    title: l10n.fractionPrecision,
                    items: fractionPrecisions.map((e) => '1/$e').toList(),
                    value:
                        '1/${ref.watch(fractionPrecisionProvider).value ?? 128}',
                    onChanged: (String? string) {
                      if (string != null) {
                        ref
                            .read(fractionPrecisionProvider.notifier)
                            .set(int.parse(string.substring(2)));
                      }
                    },
                  ),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: 16,
                      top: 16,
                    ),
                    child: Text(l10n.backupAndRestore, style: titlesStyle),
                  ),
                  ListTile(
                    leading: Icon(Icons.file_upload_outlined, color: iconColor),
                    title: Text(l10n.exportSettings),
                    shape: const RoundedRectangleBorder(
                      borderRadius: borderRadius,
                    ),
                    onTap: () async {
                      final jsonBytes = utf8.encode(
                        await ref
                            .read(ImportExportNotifier.provider.notifier)
                            .exportSettings(),
                      );
                      final filename =
                          '${DateFormat('yyyyMMdd').format(DateTime.now())}_converternow.json';
                      if (kIsWeb) {
                        await FilePicker.saveFile(
                          dialogTitle: l10n.exportSettings,
                          fileName: filename,
                          bytes: jsonBytes,
                        );
                      } else if (Platform.isAndroid || Platform.isIOS) {
                        // Mobile: Share
                        final file = File(
                          '${(await getTemporaryDirectory()).path}/$filename',
                        );
                        await file.writeAsBytes(jsonBytes);
                        await SharePlus.instance.share(
                          ShareParams(
                            files: [XFile(file.path)],
                            subject: 'Converter NOW Backup',
                          ),
                        );
                        await file.delete(); // Clean up
                      } else {
                        // Desktop: Save file
                        final result = await FilePicker.saveFile(
                          bytes: jsonBytes,
                          dialogTitle: l10n.exportSettings,
                          fileName: filename,
                        );
                        if (result != null && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(l10n.exportSuccess)),
                          );
                        }
                      }
                    },
                  ),
                  ListTile(
                    leading: Icon(
                      Icons.file_download_outlined,
                      color: iconColor,
                    ),
                    title: Text(l10n.importSettings),
                    shape: const RoundedRectangleBorder(
                      borderRadius: borderRadius,
                    ),
                    onTap: () async {
                      try {
                        final result = await FilePicker.pickFile(
                          type: FileType.custom,
                          allowedExtensions: ['json'],
                        );

                        if (result != null) {
                          String content;
                          if (kIsWeb) {
                            final bytes = await result.readAsBytes();
                            content = utf8.decode(bytes);
                          } else {
                            final path = result.path;
                            if (path == null) return;
                            content = await File(path).readAsString();
                          }

                          final (importError, keysError) = await ref
                              .read(ImportExportNotifier.provider.notifier)
                              .importSettings(content);

                          if (context.mounted) {
                            if (importError == null && keysError.isEmpty) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(l10n.importSuccess)),
                              );
                            } else {
                              showDialog(
                                context: context,
                                builder: (context) {
                                  String errorString =
                                      '${l10n.problemImportFile}.\n';
                                  if (keysError.isNotEmpty) {
                                    errorString +=
                                        "${l10n.relatedSettings}:\n• ${keysError.join('\n• ')}\n";
                                  }
                                  if (importError != null) {
                                    errorString +=
                                        '${l10n.reason}:\n $importError';
                                  }

                                  return AlertDialog(
                                    title: Text(l10n.importError),
                                    content: Text(errorString),
                                    actions: [
                                      TextButton(
                                        child: Text(l10n.ok),
                                        onPressed: () =>
                                            Navigator.of(context).pop(),
                                      ),
                                    ],
                                  );
                                },
                              );
                            }
                          }
                        }
                      } catch (e) {
                        dPrint(() => e.toString());
                      }
                    },
                  ),
                  ListTile(
                    leading: Icon(
                      Icons.delete_forever_outlined,
                      color: iconColor,
                    ),
                    title: Text(l10n.clearSettings),
                    shape: const RoundedRectangleBorder(
                      borderRadius: borderRadius,
                    ),
                    onTap: () async {
                      showDialog(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: Text(l10n.clearSettings),
                          content: Text(l10n.confirmationClear),
                          actions: [
                            TextButton(
                              child: Text(l10n.cancel),
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                            TextButton(
                              child: Text(
                                l10n.clearAll,
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              onPressed: () {
                                ref
                                    .read(
                                      ImportExportNotifier.provider.notifier,
                                    )
                                    .deleteSettings();
                                Navigator.of(context).pop();
                              },
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: 16,
                      top: 16,
                    ),
                    child: Text(l10n.findOutMore, style: titlesStyle),
                  ),
                  ListTile(
                    leading: Icon(Icons.computer, color: iconColor),
                    title: Text(l10n.otherPlatforms),
                    shape: const RoundedRectangleBorder(
                      borderRadius: borderRadius,
                    ),
                    onTap: () => showDialog<String>(
                      context: context,
                      builder: (BuildContext context) {
                        return SimpleDialog(
                          title: Text(l10n.otherPlatforms),
                          children: [
                            if (!kIsWeb)
                              ListTile(
                                title: const Text('Web'),
                                leading: const Icon(Icons.public_outlined),
                                onTap: () => launchURL(
                                  Uri(
                                    scheme: 'https',
                                    host: 'converter-now.web.app',
                                  ),
                                  mode: LaunchMode.externalApplication,
                                ),
                              ),
                            if (kIsWeb ||
                                Platform.isWindows ||
                                Platform.isLinux)
                              ListTile(
                                title: const Text('Android'),
                                leading: const Icon(Icons.android_outlined),
                                onTap: () => launchURL(
                                  Uri(
                                    scheme: 'https',
                                    host: 'play.google.com',
                                    path: '/store/apps/details',
                                    queryParameters: {
                                      'id': 'com.ferrarid.converterpro',
                                    },
                                  ),
                                ),
                              ),
                            if (kIsWeb ||
                                Platform.isAndroid ||
                                Platform.isLinux)
                              ListTile(
                                title: const Text('Windows'),
                                leading: const Icon(Icons.laptop),
                                onTap: () => launchURL(
                                  Uri(
                                    scheme: 'https',
                                    host: 'apps.microsoft.com',
                                    path: '/detail/9p0q79hwjh72',
                                  ),
                                  mode: LaunchMode.externalApplication,
                                ),
                              ),
                            ListTile(
                              title: const Text('Linux (Flatpak)'),
                              leading: const Icon(
                                Icons.desktop_windows_outlined,
                              ),
                              onTap: () => launchURL(
                                Uri(
                                  scheme: 'https',
                                  host: 'flathub.org',
                                  path:
                                      '/apps/details/io.github.ferraridamiano.ConverterNOW',
                                ),
                                mode: LaunchMode.externalApplication,
                              ),
                            ),
                            ListTile(
                              title: const Text('Linux (AppImage)'),
                              leading: const Icon(
                                Icons.desktop_windows_outlined,
                              ),
                              onTap: () => launchURL(
                                Uri(
                                  scheme: 'https',
                                  host: 'github.com',
                                  path:
                                      '/ferraridamiano/ConverterNOW/releases/latest',
                                ),
                                mode: LaunchMode.externalApplication,
                              ),
                            ),
                            ListTile(
                              title: Text(l10n.sourceCode),
                              leading: const Icon(Icons.code),
                              onTap: () => launchURL(
                                Uri(
                                  scheme: 'https',
                                  host: 'github.com',
                                  path: '/ferraridamiano/ConverterNOW',
                                ),
                                mode: LaunchMode.externalApplication,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                  ListTile(
                    leading: Icon(Icons.translate, color: iconColor),
                    title: Text(l10n.contributeTranslating),
                    shape: const RoundedRectangleBorder(
                      borderRadius: borderRadius,
                    ),
                    onTap: () {
                      launchURL(
                        Uri(
                          scheme: 'https',
                          host: 'github.com',
                          path: '/ferraridamiano/ConverterNOW/issues/2',
                        ),
                        mode: LaunchMode.externalApplication,
                      );
                    },
                  ),
                  if (!isPlaystore)
                    AnimatedCrossFade(
                      duration: const Duration(milliseconds: 350),
                      sizeCurve: Curves.easeInOut,
                      firstCurve: Curves.easeOut,
                      secondCurve: Curves.easeIn,
                      alignment: AlignmentDirectional.topCenter,
                      crossFadeState: showDonationBanner
                          ? CrossFadeState.showFirst
                          : CrossFadeState.showSecond,
                      firstChild: const SizedBox(
                        width: double.infinity,
                        height: 0,
                      ),
                      secondChild: AnimatedSlide(
                        offset: showDonationBanner
                            ? const Offset(0, 0.2)
                            : Offset.zero,
                        duration: const Duration(milliseconds: 350),
                        curve: Curves.easeInOut,
                        child: _DonationTile(iconColor: iconColor),
                      ),
                    ),
                  ListTile(
                    leading: Icon(Icons.info_outline, color: iconColor),
                    title: Text(l10n.about),
                    shape: const RoundedRectangleBorder(
                      borderRadius: borderRadius,
                    ),
                    onTap: () => context.pushNamed('about'),
                  ),
                  // Space for the navigation bar (android)
                  SizedBox(height: MediaQuery.paddingOf(context).bottom),
                ].map(ConstrainedContainer.new).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UiScaleTile extends ConsumerStatefulWidget {
  const _UiScaleTile({required this.iconColor});

  final Color iconColor;

  @override
  ConsumerState<_UiScaleTile> createState() => _UiScaleTileState();
}

class _UiScaleTileState extends ConsumerState<_UiScaleTile> {
  /// Value shown while dragging, before it is applied to the whole app.
  double? _dragValue;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final percent = ref.watch(uiScaleProvider).value ?? 100;
    final value = _dragValue ?? percent / 100;

    return ListTile(
      leading: Icon(Icons.zoom_out_map_rounded, color: widget.iconColor),
      title: Text(l10n.uiScale),
      subtitle: Text('${value.toStringAsFixed(1)}x'),
      shape: const RoundedRectangleBorder(
        borderRadius: SettingsPage.borderRadius,
      ),
      trailing: SizedBox(
        // Same width as the theme SegmentedButton.
        width: 216,
        child: Slider(
          value: value,
          year2023: false,
          min: 0.5,
          max: 2,
          divisions: 15,
          showValueIndicator: .never,
          padding: EdgeInsets.zero,
          onChanged: (val) => setState(() => _dragValue = val),
          // Apply only on release: scaling the app while dragging would move
          // the slider under the pointer.
          onChangeEnd: (val) {
            ref.read(uiScaleProvider.notifier).set((val * 10).round() * 10);
            setState(() => _dragValue = null);
          },
        ),
      ),
    );
  }
}

class _DonationBanner extends StatelessWidget {
  const _DonationBanner({required this.onDismiss, required this.onDonate});

  final VoidCallback onDismiss;
  final VoidCallback onDonate;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    final textColor = colorScheme.onPrimaryContainer;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 8, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 44),
                  child: Text(
                    l10n.donationDialog,
                    style: Theme.of(
                      context,
                    ).textTheme.bodyMedium?.copyWith(color: textColor),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    FilledButton.icon(
                      onPressed: onDonate,
                      icon: const Icon(Icons.coffee_outlined),
                      label: Text(l10n.buyMeACoffee),
                    ),
                  ],
                ),
              ],
            ),
          ),
          PositionedDirectional(
            top: 0,
            end: 0,
            child: IconButton(
              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
              color: textColor,
              icon: const Icon(Icons.close, size: 18),
              onPressed: onDismiss,
            ),
          ),
        ],
      ),
    );
  }
}

class _DonationTile extends StatelessWidget {
  const _DonationTile({required this.iconColor});

  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return ListTile(
      leading: Icon(Icons.coffee_outlined, color: iconColor),
      title: Text(l10n.buyMeACoffee),
      shape: const RoundedRectangleBorder(
        borderRadius: SettingsPage.borderRadius,
      ),
      onTap: () {
        showDialog<void>(
          context: context,
          barrierDismissible: true,
          builder: (BuildContext context) {
            return AlertDialog(
              title: Text(l10n.buyMeACoffee),
              content: SizedBox(
                width: 500,
                child: Text(
                  l10n.donationDialog,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ),
              actions: <Widget>[
                TextButton(
                  child: Text(
                    l10n.buyMeACoffee,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.secondary,
                    ),
                  ),
                  onPressed: () {
                    Navigator.of(context).pop();
                    launchURL(
                      Uri(scheme: 'https', host: 'paypal.me', path: '/DemApps'),
                    );
                  },
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class ColorPickerDialog extends ConsumerWidget {
  const ColorPickerDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final deviceAccentColor = ref.watch(deviceAccentColorProvider);
    final colorTheme = Color(ref.watch(colorThemeProvider).value!);
    final useDeviceColor = ref.watch(useDeviceColorProvider).value!;

    return AlertDialog(
      title: Text(l10n.themeColor),
      content: SizedBox(
        width: 300,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (deviceAccentColor != null) ...[
              SwitchListTile(
                value: useDeviceColor,
                onChanged: (val) =>
                    ref.read(useDeviceColorProvider.notifier).set(val),
                title: Text(l10n.useDeviceColor),
              ),
              const SizedBox(height: 8),
            ],
            Text(
              !useDeviceColor ? l10n.pickColor : '',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Center(
              child: Palette(
                initial: colorTheme,
                enabled: !useDeviceColor,
                onSelected: (color) =>
                    ref.read(colorThemeProvider.notifier).set(color.toARGB32()),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
