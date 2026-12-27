import 'package:calculator_widget/animated_button.dart';
import 'package:calculator_widget/calculator_model.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:translations/app_localizations.dart';

enum ButtonType { number, operation, clear }

/// Dedicated intent for pasting into the calculator, so that other shortcuts
/// bound to [ActivateIntent] (e.g. Enter) do not trigger a paste.
class _PasteIntent extends Intent {
  const _PasteIntent();
}

const double _buttonsSpacing = 5;

class CalculatorWidget extends StatelessWidget {
  /// The decimal separator to show in the numpad and in the displayed
  /// numbers. If null, the default ('.') is used. The host app should pass
  /// the separator of the currently selected language.
  final String? decimalSeparator;

  const CalculatorWidget({super.key, this.decimalSeparator});

  @override
  Widget build(BuildContext context) => ProviderScope(
    overrides: [
      if (decimalSeparator != null)
        decimalSeparatorProvider.overrideWithValue(decimalSeparator!),
    ],
    child: _CalculatorWidget(),
  );
}

class _CalculatorWidget extends ConsumerStatefulWidget {
  const _CalculatorWidget();

  @override
  ConsumerState<_CalculatorWidget> createState() => _CalculatorWidgetState();
}

class _CalculatorWidgetState extends ConsumerState<_CalculatorWidget> {
  final FocusNode _focusKeyboard = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusKeyboard.requestFocus();
    });
  }

  @override
  void dispose() {
    _focusKeyboard.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Shortcuts(
      shortcuts: <LogicalKeySet, Intent>{
        LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.keyV):
            const _PasteIntent(),
      },
      child: Actions(
        actions: <Type, Action<Intent>>{
          _PasteIntent: CallbackAction<_PasteIntent>(
            onInvoke: (_PasteIntent intent) {
              Clipboard.getData(Clipboard.kTextPlain).then((value) {
                if (value != null) {
                  final clipboardContent = value.text;
                  if (clipboardContent != null &&
                      clipboardContent.length < 30) {
                    ref
                        .read(Calculator.provider.notifier)
                        .submitString(clipboardContent);
                  }
                }
              });
              return null;
            },
          ),
        },
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => FittedBox(
              fit: BoxFit.contain,
              child: SizedBox(
                width: constraints.maxWidth,
                height: 480,
                child: Focus(
                  focusNode: _focusKeyboard,
                  onKeyEvent: (FocusNode node, KeyEvent event) {
                    if (event is! KeyDownEvent) {
                      return KeyEventResult.ignored;
                    }
                    final calculator = ref.read(Calculator.provider.notifier);
                    switch (event.logicalKey) {
                      case LogicalKeyboardKey.backspace:
                        calculator.adaptiveDeleteClear();
                        return KeyEventResult.handled;
                      case LogicalKeyboardKey.delete:
                        calculator.clearAll();
                        return KeyEventResult.handled;
                      case LogicalKeyboardKey.enter:
                      case LogicalKeyboardKey.numpadEnter:
                        calculator.submitChar('=');
                        return KeyEventResult.handled;
                      default:
                        if (HardwareKeyboard.instance.isControlPressed ||
                            HardwareKeyboard.instance.isMetaPressed ||
                            HardwareKeyboard.instance.isAltPressed) {
                          return KeyEventResult.ignored;
                        }
                        final character = event.character;
                        if (character == null || character.isEmpty) {
                          return KeyEventResult.ignored;
                        }
                        calculator.submitChar(character);
                        return KeyEventResult.handled;
                    }
                  },
                  child: Column(
                    children: <Widget>[
                      Expanded(
                        flex: 3,
                        child: Container(
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surface,
                            borderRadius: const BorderRadius.all(
                              Radius.circular(30),
                            ),
                          ),
                          child: Column(
                            children: [
                              // handle
                              Center(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  child: Container(
                                    width: 32,
                                    height: 4,
                                    decoration: BoxDecoration(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant
                                          .withValues(alpha: 0.4),
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                  ),
                                ),
                              ),
                              const Expanded(child: CalculatorHeader()),
                            ],
                          ),
                        ),
                      ),
                      const Expanded(flex: 7, child: CalculatorNumpad()),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class CalculatorHeader extends ConsumerWidget {
  const CalculatorHeader({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final calculatorState = ref.watch(Calculator.provider);
    final operation = calculatorState.operation;
    // The internal state is in canonical form ('.' as decimal separator):
    // swap it with the separator of the current language just for display
    final decimalSeparator = ref.watch(decimalSeparatorProvider);
    final displayText = swapDecimalSeparator(
      calculatorState.currentNumber,
      decimalSeparator,
    );
    final displayPreviewText = swapDecimalSeparator(
      calculatorState.previewResult,
      decimalSeparator,
    );

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: <Widget>[
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText(
                  displayText,
                  style: TextStyle(
                    fontSize: 45,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                  maxLines: 1,
                  textScaler: TextScaler.noScaling,
                  scrollPhysics: const ClampingScrollPhysics(),
                ),
                if (displayPreviewText.isNotEmpty)
                  SelectableText(
                    displayPreviewText,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.normal,
                      color: Theme.of(
                        context,
                      ).colorScheme.onSurface.withValues(alpha: 0.5),
                    ),
                    maxLines: 1,
                    textScaler: TextScaler.noScaling,
                    scrollPhysics: const ClampingScrollPhysics(),
                  ),
              ],
            ),
          ),
        ),
        SizedBox(
          width: 50,
          child: Center(
            child: calculatorState.isResult
                ? IconButton(
                    tooltip: AppLocalizations.of(context)?.copy,
                    icon: Icon(
                      Icons.content_copy_outlined,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: displayText));
                      HapticFeedback.heavyImpact();
                    },
                  )
                : displayText.isEmpty
                ? IconButton(
                    tooltip: AppLocalizations.of(context)?.paste,
                    icon: Icon(
                      Icons.content_paste_outlined,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                    onPressed: () {
                      Clipboard.getData(Clipboard.kTextPlain).then((value) {
                        final cliboard = value?.text;
                        if (cliboard != null) {
                          ref
                              .read(Calculator.provider.notifier)
                              .submitString(cliboard);
                        }
                      });
                      HapticFeedback.heavyImpact();
                    },
                  )
                : Text(
                    operation != null ? operation.toString() : '',
                    style: TextStyle(
                      fontSize: 45.0,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                    textScaler: TextScaler.noScaling,
                    maxLines: 1,
                  ),
          ),
        ),
      ],
    );
  }
}

class CalculatorNumpad extends ConsumerWidget {
  const CalculatorNumpad({super.key});

  static const double breakPoint1 = 500;
  static const double breakPoint2 = 610;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final decimalSeparator = ref.watch(decimalSeparatorProvider);
    final endNumber = ref.watch(
      Calculator.provider.select((state) => state.endNumber),
    );
    final calculator = ref.read(Calculator.provider.notifier);

    CalculatorButton operationButton(String text, VoidCallback onPressed) =>
        CalculatorButton(
          text: text,
          buttonType: ButtonType.operation,
          onPressed: onPressed,
        );

    CalculatorButton numberButton(String text) => CalculatorButton(
      text: text,
      buttonType: ButtonType.number,
      onPressed: () => calculator.submitChar(text),
    );

    Widget column(List<Widget> buttons) =>
        Column(children: buttons.map((e) => Expanded(child: e)).toList());

    return LayoutBuilder(
      builder: (context, constraints) => Padding(
        padding: const EdgeInsets.all(_buttonsSpacing),
        child: Row(
          children: <Widget>[
            if (constraints.maxWidth > breakPoint2)
              column([
                operationButton('x²', calculator.square),
                operationButton('ln', calculator.ln),
                operationButton('n!', calculator.factorial),
                operationButton('1/x', calculator.reciprocal),
              ]),
            if (constraints.maxWidth > breakPoint1)
              column([
                operationButton('%', calculator.percentage),
                operationButton('√', calculator.squareRoot),
                operationButton('log', calculator.log10),
                operationButton('π', () => calculator.submitChar('π')),
              ]),
            for (var columnIndex = 0; columnIndex < 3; columnIndex++)
              column([
                for (var rowIndex = 0; rowIndex < 3; rowIndex++)
                  numberButton((7 - 3 * rowIndex + columnIndex).toString()),
                if (columnIndex == 0)
                  operationButton(
                    decimalSeparator,
                    () => calculator.submitChar(decimalSeparator),
                  )
                else if (columnIndex == 1)
                  numberButton('0')
                else
                  operationButton('=', () => calculator.submitChar('=')),
              ]),
            column([
              CalculatorButton(
                text: endNumber ? 'AC' : '←',
                buttonType: ButtonType.clear,
                onPressed: calculator.adaptiveDeleteClear,
                onLongPress: calculator.clearAll,
              ),
              operationButton('÷', () => calculator.submitChar('/')),
              operationButton('×', () => calculator.submitChar('*')),
              operationButton('−', () => calculator.submitChar('-')),
              operationButton('+', () => calculator.submitChar('+')),
            ]),
          ].map((e) => Expanded(child: e)).toList(),
        ),
      ),
    );
  }
}

class CalculatorButton extends StatelessWidget {
  final String? text;
  final void Function()? onPressed;
  final void Function()? onLongPress;
  final ButtonType buttonType;

  const CalculatorButton({
    super.key,
    this.text,
    this.onLongPress,
    this.onPressed,
    required this.buttonType,
  });

  @override
  Widget build(BuildContext context) {
    final foregroundColor = switch (buttonType) {
      ButtonType.number => Theme.of(context).colorScheme.onPrimaryContainer,
      ButtonType.operation => Theme.of(
        context,
      ).colorScheme.onSecondaryContainer,
      ButtonType.clear => Theme.of(context).colorScheme.onTertiaryContainer,
    };

    final backgroundColor = switch (buttonType) {
      ButtonType.number => Theme.of(context).colorScheme.primaryContainer,
      ButtonType.operation => Theme.of(context).colorScheme.secondaryContainer,
      ButtonType.clear => Theme.of(context).colorScheme.tertiaryContainer,
    };

    return Padding(
      padding: const EdgeInsets.all(_buttonsSpacing),
      child: AnimatedButton(
        initialRadius: 60,
        finalRadius: 20,
        foregroundColor: foregroundColor,
        backgroundColor: backgroundColor,
        onPressed: () {
          if (onPressed != null) {
            HapticFeedback.heavyImpact();
            onPressed!();
          }
        },
        onLongPress: () {
          if (onLongPress != null) {
            HapticFeedback.heavyImpact();
            onLongPress!();
          }
        },
        child: SizedBox.expand(
          child: Center(
            child: text == "←"
                ? const Icon(Icons.backspace_outlined)
                : Text(
                    text ?? '',
                    style: const TextStyle(fontSize: 27),
                    maxLines: 1,
                    textScaler: TextScaler.noScaling,
                  ),
          ),
        ),
      ),
    );
  }
}
