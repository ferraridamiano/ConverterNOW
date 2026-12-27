import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:math' as math;
import 'package:rational/rational.dart';

enum OPERATION {
  product,
  division,
  addition,
  subtraction;

  @override
  String toString() => switch (this) {
    product => '×',
    division => '÷',
    addition => '+',
    subtraction => '−',
  };
}

/// The decimal separator to display and to submit with the dedicated numpad
/// button. The default is '.', but the host app can override it (for example
/// with the separator of the currently selected language, ',' in Italian).
/// Note that internally the calculator always works with the canonical '.'.
final decimalSeparatorProvider = Provider<String>((ref) => '.');

/// Returns [text] with '.' replaced by [separator] (and vice versa), so that
/// a number in canonical form can be displayed with the decimal separator of
/// the current language
String swapDecimalSeparator(String text, String separator) {
  if (separator == '.') return text;
  return text
      .replaceAll('.', '\u0000')
      .replaceAll(separator, '.')
      .replaceAll('\u0000', separator);
}

const Object _unset = Object();

/// Immutable snapshot of the calculator state.
class CalculatorState {
  const CalculatorState({
    this.currentNumber = '',
    this.firstNumber,
    this.operation,
    this.endNumber = false,
    this.isResult = false,
    this.previewResult = '',
  });

  /// The number currently being typed or displayed.
  final String currentNumber;

  /// The left operand of the pending operation.
  final Decimal? firstNumber;

  /// The pending operation, if any.
  final OPERATION? operation;

  /// Whether the current number is complete (e.g. after an operator or '=').
  final bool endNumber;

  /// Whether [currentNumber] is the result of a computation.
  final bool isResult;

  /// Preview of the result of the pending operation.
  final String previewResult;

  CalculatorState copyWith({
    String? currentNumber,
    Object? firstNumber = _unset,
    Object? operation = _unset,
    bool? endNumber,
    bool? isResult,
    String? previewResult,
  }) {
    return CalculatorState(
      currentNumber: currentNumber ?? this.currentNumber,
      firstNumber: identical(firstNumber, _unset)
          ? this.firstNumber
          : firstNumber as Decimal?,
      operation: identical(operation, _unset)
          ? this.operation
          : operation as OPERATION?,
      endNumber: endNumber ?? this.endNumber,
      isResult: isResult ?? this.isResult,
      previewResult: previewResult ?? this.previewResult,
    );
  }
}

final RegExp _regExpValidatingChar = RegExp(r'^[0-9πe,.+-/=*×÷−]+$');
final RegExp _regExpNumber = RegExp(r'^[0-9πe]+$');

const Map<String, OPERATION> _mapOperation = {
  '*': OPERATION.product,
  '/': OPERATION.division,
  '+': OPERATION.addition,
  '-': OPERATION.subtraction,
  '×': OPERATION.product,
  '÷': OPERATION.division,
  '−': OPERATION.subtraction,
};

/// Computes the preview result without updating the main state.
CalculatorState _withPreviewResult(CalculatorState state) {
  final firstNumber = state.firstNumber;
  final operation = state.operation;
  if (firstNumber != null &&
      state.currentNumber.isNotEmpty &&
      operation != null) {
    try {
      final secondNumber = Decimal.parse(state.currentNumber);
      final result = switch (operation) {
        OPERATION.addition => firstNumber + secondNumber,
        OPERATION.subtraction => firstNumber - secondNumber,
        OPERATION.product => firstNumber * secondNumber,
        OPERATION.division => (firstNumber / secondNumber).toDecimal(
          scaleOnInfinitePrecision: 15,
        ),
      };
      return state.copyWith(previewResult: _getStringFromDecimal(result));
    } catch (_) {
      // If parsing fails, clear the preview.
      return state.copyWith(previewResult: '');
    }
  }
  return state.copyWith(previewResult: '');
}

/// Given [state.firstNumber], the current number and the selected operation,
/// computes the result and puts it in the current number.
CalculatorState _computeResult(CalculatorState state) {
  assert(
    state.firstNumber != null && state.currentNumber.isNotEmpty,
    'firstNumber is null or currentNumber is empty',
  );

  final previewResult = state.previewResult;
  if (previewResult.isNotEmpty) {
    final Decimal? result = Decimal.tryParse(previewResult);
    if (result == null) return state;
    return state.copyWith(
      firstNumber: result,
      currentNumber: previewResult,
      endNumber: true,
      previewResult: '',
    );
  }
  return state;
}

/// Applies [char] to [state] and returns the new state.
///
/// Accepts any char from 0-9, π, e, [, . + - * / = and the locale decimal
/// separator.
CalculatorState submitCalculatorChar(
  CalculatorState state,
  String char, {
  required String decimalSeparator,
}) {
  final bool isDecimalSeparator = char == decimalSeparator;
  // if string is not valid then return
  if (!(char.length == 1 &&
      (_regExpValidatingChar.hasMatch(char) || isDecimalSeparator))) {
    return state;
  }

  // if it is a number
  if (_regExpNumber.hasMatch(char)) {
    var next = state;
    if (next.isResult) {
      next = next.copyWith(
        isResult: false,
        operation: null,
        firstNumber: null,
        previewResult: '',
      );
    }

    if (next.endNumber) {
      next = next.copyWith(currentNumber: '', endNumber: false);
    }
    if (char == 'π') {
      next = next.copyWith(currentNumber: math.pi.toString());
    } else if (char == 'e') {
      next = next.copyWith(currentNumber: math.e.toString());
    } else {
      // is a number
      next = next.copyWith(currentNumber: next.currentNumber + char);
    }
    // Update preview result if an operation is selected
    return _withPreviewResult(next);
  }
  // if char is a comma, a dot or the decimal separator of the locale
  else if (char == '.' || char == ',' || isDecimalSeparator) {
    // Starting a new number after an operator (e.g. "10 * .1")
    if (state.endNumber) {
      return _withPreviewResult(
        state.copyWith(currentNumber: '0.', endNumber: false),
      );
    }
    // if it is already submitted a decimal value ignore it
    if (state.currentNumber.contains('.') ||
        state.currentNumber.contains(',')) {
      return state;
    }
    // if currentNumber is empty (e.g. leading dot like ".5"), prepend '0'
    var currentNumber = state.currentNumber;
    if (currentNumber.isEmpty || currentNumber == '-') {
      currentNumber += '0';
    }
    currentNumber += '.'; // append the point at the end
    return state.copyWith(currentNumber: currentNumber);
  }
  // If it is the leading minus before the first number
  else if (char == '-' &&
      state.currentNumber.isEmpty &&
      state.firstNumber == null) {
    return state.copyWith(currentNumber: '-');
  }
  // if it is an operator
  else if (_mapOperation.containsKey(char)) {
    // A lone minus (or any other non-numeric state) is not a valid
    // operand: ignore the operator instead of trying to parse it.
    final Decimal? currentNumber = Decimal.tryParse(state.currentNumber);
    if (currentNumber == null) return state;

    var next = state;
    if (next.isResult) {
      next = next.copyWith(isResult: false, operation: null, firstNumber: null);
    }

    final operation = _mapOperation[char]!;
    // if it is the first operation submitted
    if (next.currentNumber.isNotEmpty &&
        next.firstNumber == null &&
        next.operation == null) {
      next = next.copyWith(
        firstNumber: currentNumber,
        operation: operation,
        endNumber: true,
      );
    } else if (next.currentNumber.isNotEmpty &&
        next.firstNumber != null &&
        next.operation != null &&
        !next.endNumber) {
      // chained operation
      // Compute the result with the previous operator
      next = _computeResult(next);
      next = next.copyWith(endNumber: true, operation: operation);
    } else if (next.currentNumber.isNotEmpty &&
        next.firstNumber != null &&
        next.operation != null) {
      // change of operation
      next = next.copyWith(operation: operation);
    }
    return next;
  }
  // if it is equal symbol
  else if (char == '=') {
    var next = state;
    if (next.firstNumber != null &&
        next.currentNumber.isNotEmpty &&
        next.operation != null &&
        !next.isResult) {
      next = _computeResult(next);
      next = next.copyWith(isResult: true, previewResult: '');
    } else if (next.firstNumber != null &&
        next.currentNumber.isNotEmpty &&
        next.operation != null &&
        next.isResult) {
      next = _computeResult(next);
      next = next.copyWith(previewResult: '');
    }
    return next;
  }
  return state;
}

/// Removes the last character of the current number and updates the preview.
CalculatorState deleteCalculatorLastChar(CalculatorState state) {
  var next = state;
  if (next.currentNumber.isNotEmpty) {
    next = next.copyWith(
      currentNumber: next.currentNumber.substring(
        0,
        next.currentNumber.length - 1,
      ),
    );
  }
  // Keep the preview in sync with the (possibly) new second operand.
  return _withPreviewResult(next);
}

/// Applies a unary [operation] to the current number. If the operation returns
/// null, the current value is left unchanged (invalid input).
CalculatorState applyCalculatorUnaryOperation(
  CalculatorState state,
  String? Function(Decimal) operation, {
  required String decimalSeparator,
}) {
  // if it is the first operation submitted
  if (state.currentNumber.isEmpty) return state;
  var next = state;
  if (next.firstNumber != null) {
    // If the previous operation is not completed, compute it before
    // computing the new unary operation
    next = submitCalculatorChar(next, '=', decimalSeparator: decimalSeparator);
  }
  final value = Decimal.tryParse(next.currentNumber);
  if (value == null) return next;
  final result = operation(value);
  if (result == null) return next;
  // Ignore results that are not finite numbers (e.g. the square root of a
  // negative number or the logarithm of zero).
  if (Decimal.tryParse(result) == null) return next;
  return next.copyWith(currentNumber: result, endNumber: true, isResult: true);
}

class Calculator extends Notifier<CalculatorState> {
  static final provider = NotifierProvider<Calculator, CalculatorState>(
    Calculator.new,
  );

  @override
  CalculatorState build() => const CalculatorState();

  void submitString(String string) {
    for (final char in string.split('')) {
      submitChar(char);
    }
  }

  /// With this function you can submit any char from 0-9, [, . + - * / =
  /// backspace canc
  void submitChar(String char) {
    state = submitCalculatorChar(
      state,
      char,
      decimalSeparator: ref.read(decimalSeparatorProvider),
    );
  }

  /// This method brings the calculator to the initial state (nothing submitted,
  /// no selected operation)
  void clearAll() {
    state = const CalculatorState();
  }

  /// This method deletes the last character of currentNumber
  void deleteLastChar() {
    state = deleteCalculatorLastChar(state);
  }

  /// This method either clearAll() or deleteLastChar() depending on the state
  /// of the calculator.
  void adaptiveDeleteClear() {
    state = state.endNumber
        ? const CalculatorState()
        : deleteCalculatorLastChar(state);
  }

  void percentage() => _unaryOperation(
    (Decimal x) => _getStringFromRational(x / Decimal.fromInt(100)),
  );

  /// Computes the square root of currentNumber
  void squareRoot() => _unaryOperation(
    (Decimal x) => _getStringFromNum(math.sqrt(x.toDouble())),
  );

  /// Computes the base-10 logarithm of currentNumber
  void log10() => _unaryOperation(
    (Decimal x) => _getStringFromNum((math.log(x.toDouble()) / math.log(10))),
  );

  /// Computes the square of currentNumber
  void square() =>
      _unaryOperation((Decimal x) => _getStringFromDecimal((x * x)));

  /// Computes the natural logarithm (base e) of currentNumber
  void ln() =>
      _unaryOperation((Decimal x) => _getStringFromNum(math.log(x.toDouble())));

  /// Computes the reciprocal (multiplicative inverse) of currentNumber
  void reciprocal() => _unaryOperation(
    (Decimal x) => x == Decimal.zero
        ? null
        : x.inverse.toDecimal(scaleOnInfinitePrecision: 15).toString(),
  );

  /// Computes the factorial of currentNumber. It is defined only for
  /// non-negative integers up to [_maxFactorialInput]: any other input is
  /// ignored.
  void factorial() => _unaryOperation((Decimal x) {
    if (!x.isInteger || x < Decimal.zero) return null;
    final n = x.toBigInt();
    if (n > BigInt.from(_maxFactorialInput)) return null;
    return _factorial(n).toString();
  });

  void _unaryOperation(String? Function(Decimal) operation) {
    state = applyCalculatorUnaryOperation(
      state,
      operation,
      decimalSeparator: ref.read(decimalSeparatorProvider),
    );
  }
}

String _getStringFromRational(Rational rational) {
  final double value = rational.numerator / rational.denominator;
  // Fall back to the exact decimal representation when the value is outside
  // the range of double, so that 'Infinity' is never displayed.
  String stringValue = value.isFinite
      ? value.toString()
      : rational.toDecimal().toString();
  if (stringValue.endsWith('.0')) {
    stringValue = stringValue.substring(0, stringValue.length - 2);
  }
  return stringValue;
}

String _getStringFromDecimal(Decimal value) =>
    _getStringFromRational(value.toRational());

String _getStringFromNum(num value) {
  String stringValue = value.toString();
  if (stringValue.endsWith('.0')) {
    stringValue = stringValue.substring(0, stringValue.length - 2);
  }
  return stringValue;
}

/// The largest input accepted by [Calculator.factorial]. Bigger results would
/// be too long to display and would make the UI freeze.
const int _maxFactorialInput = 170;

/// Iterative (to avoid stack overflows) and based on [BigInt] (to avoid the
/// silent overflows of [int] for large inputs).
BigInt _factorial(BigInt n) {
  var result = BigInt.one;
  for (var i = BigInt.two; i <= n; i += BigInt.one) {
    result *= i;
  }
  return result;
}
