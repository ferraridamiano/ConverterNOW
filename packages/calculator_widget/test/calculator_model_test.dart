import 'package:calculator_widget/calculator_model.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CalculatorState reducers', () {
    test('computes an addition with preview and result', () {
      var state = const CalculatorState();
      state = submitCalculatorChar(state, '2', decimalSeparator: '.');
      state = submitCalculatorChar(state, '+', decimalSeparator: '.');
      expect(state.firstNumber, Decimal.fromInt(2));
      expect(state.operation, OPERATION.addition);
      expect(state.endNumber, isTrue);

      state = submitCalculatorChar(state, '3', decimalSeparator: '.');
      expect(state.previewResult, '5');

      state = submitCalculatorChar(state, '=', decimalSeparator: '.');
      expect(state.currentNumber, '5');
      expect(state.isResult, isTrue);
      expect(state.endNumber, isTrue);
      expect(state.previewResult, '');
    });

    test(
      'computes chained operations and starts a new number after a result',
      () {
        var state = const CalculatorState();
        for (final char in '2+3*4='.split('')) {
          state = submitCalculatorChar(state, char, decimalSeparator: '.');
        }
        expect(state.currentNumber, '20');
        expect(state.isResult, isTrue);

        state = submitCalculatorChar(state, '7', decimalSeparator: '.');
        expect(state.currentNumber, '7');
        expect(state.firstNumber, isNull);
        expect(state.operation, isNull);
        expect(state.isResult, isFalse);
        expect(state.previewResult, '');
      },
    );

    test('supports a custom decimal separator and leading zeros', () {
      var state = const CalculatorState();
      state = submitCalculatorChar(state, ',', decimalSeparator: ',');
      expect(state.currentNumber, '0.');
      state = submitCalculatorChar(state, '5', decimalSeparator: ',');
      expect(state.currentNumber, '0.5');
    });

    test('supports a leading minus and ignores invalid operators', () {
      var state = const CalculatorState();
      state = submitCalculatorChar(state, '-', decimalSeparator: '.');
      expect(state.currentNumber, '-');
      state = submitCalculatorChar(state, '+', decimalSeparator: '.');
      expect(state.currentNumber, '-');
      expect(state.operation, isNull);
    });

    test('deletes the last character and clears on adaptive delete', () {
      var state = const CalculatorState();
      for (final char in '12'.split('')) {
        state = submitCalculatorChar(state, char, decimalSeparator: '.');
      }
      state = deleteCalculatorLastChar(state);
      expect(state.currentNumber, '1');

      for (final char in '+3'.split('')) {
        state = submitCalculatorChar(state, char, decimalSeparator: '.');
      }
      expect(state.endNumber, isFalse);
      state = deleteCalculatorLastChar(state);
      expect(state.currentNumber, '');
      expect(state.previewResult, '');
    });
  });

  group('Calculator notifier', () {
    test('applies unary operations', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final calculator = container.read(Calculator.provider.notifier);

      calculator.submitString('5');
      calculator.square();
      expect(container.read(Calculator.provider).currentNumber, '25');

      calculator.clearAll();
      calculator.submitString('5');
      calculator.factorial();
      expect(container.read(Calculator.provider).currentNumber, '120');

      calculator.clearAll();
      calculator.submitString('9');
      calculator.squareRoot();
      expect(container.read(Calculator.provider).currentNumber, '3');

      calculator.clearAll();
      calculator.submitString('50');
      calculator.percentage();
      expect(container.read(Calculator.provider).currentNumber, '0.5');

      calculator.clearAll();
      calculator.submitString('100');
      calculator.log10();
      expect(container.read(Calculator.provider).currentNumber, '2');

      calculator.clearAll();
      calculator.submitString('1');
      calculator.ln();
      expect(container.read(Calculator.provider).currentNumber, '0');

      calculator.clearAll();
      calculator.submitString('0');
      calculator.reciprocal();
      expect(container.read(Calculator.provider).currentNumber, '0');
    });

    test('uses the overridden decimal separator', () {
      final container = ProviderContainer(
        overrides: [decimalSeparatorProvider.overrideWithValue(',')],
      );
      addTearDown(container.dispose);
      final calculator = container.read(Calculator.provider.notifier);

      calculator.submitString('1,5+2,5=');

      expect(container.read(Calculator.provider).currentNumber, '4');
      expect(container.read(Calculator.provider).isResult, isTrue);
    });

    test('adaptive delete clears after an operator', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final calculator = container.read(Calculator.provider.notifier);

      calculator.submitString('2+');
      expect(container.read(Calculator.provider).endNumber, isTrue);
      calculator.adaptiveDeleteClear();

      expect(container.read(Calculator.provider).currentNumber, '');
      expect(container.read(Calculator.provider).operation, isNull);
    });
  });
}
