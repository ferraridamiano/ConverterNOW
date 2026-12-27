import 'package:converterpro/app_router.dart';
import 'package:converterpro/helpers/responsive_helper.dart';
import 'package:calculator_widget/calculator_widget.dart';
import 'package:converterpro/models/conversions.dart';
import 'package:converterpro/models/order.dart';
import 'package:converterpro/pages/custom_drawer.dart';
import 'package:converterpro/pages/search_page.dart';
import 'package:converterpro/models/settings.dart';
import 'package:converterpro/utils/navigator_utils.dart';
import 'package:converterpro/utils/utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:translations/app_localizations.dart';
import 'package:go_router/go_router.dart';

class AppScaffold extends ConsumerWidget {
  const AppScaffold({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;

    void openCalculator() {
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (BuildContext context) {
          return Consumer(
            builder: (context, ref, _) => CalculatorWidget(
              decimalSeparator: ref.watch(decimalSeparatorProvider),
            ),
          );
        },
      );
    }

    void clearAll(bool isDrawerFixed) {
      final PROPERTYX? currentProperty = kebabStringToPropertyX(
        GoRouterState.of(context).uri.path.substring('/conversions/'.length),
      );
      if (currentProperty == null) return;
      if (ref
          .read(ConversionsNotifier.provider.notifier)
          .shouldShowSnackbar(currentProperty)) {
        ref
            .read(ConversionsNotifier.provider.notifier)
            .clearAllValues(currentProperty);
        //Snackbar undo request
        final SnackBar snackBar = SnackBar(
          content: Text(l10n.undoClearAllMessage),
          behavior: SnackBarBehavior.floating,
          width: isDrawerFixed ? 400 : null,
          duration: const Duration(seconds: 3),
          persist: false,
          action: SnackBarAction(
            key: const ValueKey('undoClearAll'),
            label: l10n.undo,
            onPressed: () {
              ref
                  .read(ConversionsNotifier.provider.notifier)
                  .undoClearOperation();
            },
          ),
        );
        ScaffoldMessenger.of(context).showSnackBar(snackBar);
      }
    }

    void openSearch() {
      final heroNotifier = ref.read(conversionPageHeroEnabledProvider.notifier);
      ref.read(PropertiesOrderNotifier.provider).whenData((orderList) async {
        Future.delayed(const Duration(milliseconds: 300), () {
          if (heroNotifier.mounted) {
            heroNotifier.state = true;
          }
        });
        final (PROPERTYX, String?)? searchResult =
            await showSearch<(PROPERTYX, String?)?>(
              context: context,
              delegate: CustomSearchDelegate(orderList),
            );
        if (searchResult != null) {
          Future.delayed(const Duration(milliseconds: 300), () {
            if (heroNotifier.mounted) {
              heroNotifier.state = false;
            }
          });
          final (selectedProperty, selectedUnit) = searchResult;
          String targetPath = '/conversions/${selectedProperty.toKebabCase()}';
          if (selectedUnit != null) {
            targetPath = '$targetPath?unit=$selectedUnit';
          }

          if (context.mounted &&
              GoRouterState.of(context).uri.toString() != targetPath) {
            context.go(targetPath);
          }
        } else {
          if (heroNotifier.mounted) {
            heroNotifier.state = false;
          }
          return;
        }
      });
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        // ignore: no_leading_underscores_for_local_identifiers
        final bool _isDrawerFixed = isDrawerFixed(constraints.maxWidth);

        AppPage selectedSection = computeSelectedSection(context);

        final PROPERTYX? currentProperty =
            selectedSection == AppPage.conversions &&
                GoRouterState.of(context).uri.path.startsWith('/conversions/')
            ? kebabStringToPropertyX(
                GoRouterState.of(
                  context,
                ).uri.path.substring('/conversions/'.length),
              )
            : null;

        Widget drawer = CustomDrawer(
          isDrawerFixed: _isDrawerFixed,
          openCalculator: openCalculator,
          openSearch: openSearch,
        );

        final ret = _isDrawerFixed
            ? Scaffold(
                body: Row(
                  children: <Widget>[
                    drawer,
                    Expanded(child: child),
                  ],
                ),
                floatingActionButton:
                    (selectedSection == AppPage.conversions &&
                        currentProperty != null &&
                        MediaQuery.viewInsetsOf(context).bottom == 0)
                    ? _ClearAllFab(
                        currentProperty: currentProperty,
                        onPressed: () => clearAll(_isDrawerFixed),
                      )
                    : null,
              )
            : Scaffold(
                drawer: drawer,
                onDrawerChanged: (final isOpen) {
                  if (!isOpen) {
                    ref.read(drawerPropertiesEditingProvider.notifier).state =
                        false;
                  }
                },
                body: child,
                floatingActionButtonLocation:
                    FloatingActionButtonLocation.endContained,
                bottomNavigationBar: selectedSection == AppPage.conversions
                    ? BottomAppBar(
                        child: Row(
                          mainAxisSize: MainAxisSize.max,
                          children: [
                            IconButton(
                              tooltip: l10n.search,
                              icon: const Icon(Icons.search),
                              onPressed: openSearch,
                            ),
                            IconButton(
                              tooltip: l10n.calculator,
                              icon: const Icon(Icons.calculate_outlined),
                              onPressed: openCalculator,
                            ),
                          ],
                        ),
                      )
                    : null,
                floatingActionButton:
                    (selectedSection == AppPage.conversions &&
                        currentProperty != null &&
                        MediaQuery.viewInsetsOf(context).bottom == 0)
                    ? _ClearAllFab(
                        currentProperty: currentProperty,
                        onPressed: () => clearAll(_isDrawerFixed),
                      )
                    : null,
              );

        return Shortcuts(
          shortcuts: <LogicalKeySet, Intent>{
            LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.keyK):
                const ActivateIntent(),
            // Workaround for linux platform. See github.com/flutter/flutter/issues/156806
            LogicalKeySet(
              LogicalKeyboardKey.control,
              LogicalKeyboardKey.keyK,
              LogicalKeyboardKey.numLock,
            ): const ActivateIntent(),
          },
          child: Actions(
            actions: <Type, Action<Intent>>{
              ActivateIntent: CallbackAction<ActivateIntent>(
                onInvoke: (ActivateIntent intent) {
                  openSearch();
                  return null;
                },
              ),
            },
            child: ret,
          ),
        );
      },
    );
  }
}

class _ClearAllFab extends ConsumerWidget {
  const _ClearAllFab({required this.currentProperty, required this.onPressed});

  final PROPERTYX currentProperty;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final conversionsState = ref.watch(ConversionsNotifier.provider);
    final unitDataList = conversionsState.value?[currentProperty];
    if (unitDataList == null || unitDataList.isEmpty) {
      return const SizedBox.shrink();
    }
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: unitDataList[0].tec,
      builder: (context, value, child) {
        if (value.text.isEmpty) {
          return const SizedBox.shrink();
        }
        return FloatingActionButton(
          key: const ValueKey('clearAll'),
          onPressed: onPressed,
          tooltip: AppLocalizations.of(context)!.clearAll,
          child: const Icon(Icons.delete_sweep_outlined),
        );
      },
    );
  }
}
