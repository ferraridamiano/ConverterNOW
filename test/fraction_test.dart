import 'package:converterpro/models/conversions.dart';
import 'package:converterpro/models/settings.dart';
import 'package:converterpro/utils/utils.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:units_converter/units_converter.dart';
import 'package:converterpro/utils/fraction.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseFraction', () {
    test('reads proper, improper and mixed fractions', () {
      expect(parseFraction('3/4'), 0.75);
      expect(parseFraction('7/4'), 1.75);
      expect(parseFraction('1 3/4'), 1.75);
      expect(parseFraction('  1   3 / 4 '), 1.75);
      expect(parseFraction('-1 3/4'), -1.75);
      expect(parseFraction('+3/4'), 0.75);
      expect(parseFraction('0/8'), 0);
    });

    test('rejects what is not a fraction', () {
      expect(parseFraction('1/0'), isNull);
      expect(parseFraction('1.5/2'), isNull);
      expect(parseFraction('1/2/3'), isNull);
      expect(parseFraction('3/'), isNull);
      expect(parseFraction('/4'), isNull);
      expect(parseFraction('1 3'), isNull);
      expect(parseFraction('1.75'), isNull);
      expect(parseFraction(''), isNull);
    });
  });

  group('formatFraction', () {
    test("the operator's examples at 1/16", () {
      expect(formatFraction(39 / 128, 16), '5/16↑');
      // Exactly halfway between 8/16 and 9/16: both, with arrows.
      expect(formatFraction(17 / 32, 16), '1/2↓ or 9/16↑');
    });

    test('exact values carry no arrow and are reduced', () {
      expect(formatFraction(0.75, 128), '3/4');
      expect(formatFraction(1.75, 128), '1 3/4');
      expect(formatFraction(2, 128), '2');
      expect(formatFraction(0, 128), '0');
      expect(formatFraction(39 / 128, 128), '39/128');
    });

    test('floating point noise is not an arrow', () {
      expect(formatFraction(0.1 + 0.2 + 0.45, 4), '3/4');
      expect(formatFraction(2.54 / 2.54, 16), '1');
    });

    test('rounds to the nearest step and marks the side', () {
      // 1 cm = 0.3937 in; at 1/16 that is 6.299/16.
      expect(formatFraction(1 / 2.54, 16), '3/8↓');
      // 0.97 in at 1/16 = 15.52/16 -> 1 (whole), over.
      expect(formatFraction(0.97, 16), '1↑');
    });

    test('negative values: the arrow is about the number, not its size', () {
      // -0.3047 in at 1/16: -5/16 is smaller than the real value.
      expect(formatFraction(-39 / 128, 16), '-5/16↓');
      expect(formatFraction(-17 / 32, 16), '-9/16↓ or -1/2↑');
      expect(formatFraction(-1.75, 16), '-1 3/4');
    });

    test('a value that would show as 0 falls back to null', () {
      expect(formatFraction(0.001, 128), isNull);
      expect(formatFraction(-0.001, 128), isNull);
      // Exactly halfway between 0 and 1/16.
      expect(formatFraction(1 / 32, 16), isNull);
      expect(formatFraction(0.97 / 16, 16), '1/16↑');
    });

    test('stripFractionDecorations', () {
      expect(stripFractionDecorations('5/16↑'), '5/16');
      expect(stripFractionDecorations('1/2↓ or 9/16↑'), '1/2');
      expect(stripFractionDecorations('-1 1/2↓ or -1 3/4↑'), '-1 1/2');
      expect(stripFractionDecorations('2↑'), '2');
      expect(stripFractionDecorations('1 3/4'), '1 3/4');
      // Only a whole rendered result is stripped; anything else is kept.
      expect(stripFractionDecorations('1/2 or junk'), '1/2 or junk');
      expect(stripFractionDecorations('1/2↓ or 9/16↑x'), '1/2↓ or 9/16↑x');
      expect(stripFractionDecorations('1↑/2'), '1↑/2');
      expect(stripFractionDecorations('1.5↑'), '1.5↑');
    });

    test('values it cannot count fall back to null', () {
      expect(formatFraction(double.nan, 16), isNull);
      expect(formatFraction(double.infinity, 16), isNull);
      expect(formatFraction(1e20, 128), isNull);
    });
  });

  group('review fixes (PR #456)', () {
    test('numbers too large for an int are invalid, not a crash', () {
      expect(parseFraction('1/9223372036854775808'), isNull);
      expect(parseFraction('9223372036854775808/2'), isNull);
      expect(parseFraction('9223372036854775808 1/2'), isNull);
    });

    test('grouped mixed numbers', () {
      expect(parseFraction('1,234 1/2', groupingSeparator: ','), 1234.5);
      expect(parseFraction('1234 1/2', groupingSeparator: ','), 1234.5);
      expect(parseFraction('1.234 1/2', groupingSeparator: '.'), 1234.5);
      expect(parseFraction('1 234 1/2', groupingSeparator: ' '), 1234.5);
      expect(parseFraction('1 3/4', groupingSeparator: ' '), 1.75);
      expect(parseFraction('1,23 1/2', groupingSeparator: ','), isNull);
    });

    test('a tiny value that is not zero falls back to the decimal', () {
      expect(formatFraction(1e-12, 128), isNull);
      expect(formatFraction(-1e-12, 128), isNull);
      expect(formatFraction(0, 128), '0');
    });

    test('the tolerance never covers a real part of a step', () {
      expect(formatFraction(10000000.005859375, 128), '10000000 1/128↑');
    });

    test('decimal text follows the current locale', () {
      // A unit made under English keeps '1.75'; after a switch to Italian
      // the field must show '1,75', never '1.75' (175 in Italian).
      expect(
        ConversionsNotifier.decimalText(
          '1.75',
          decimalSeparator: ',',
          groupingSeparator: '.',
        ),
        '1,75',
      );
      expect(
        ConversionsNotifier.decimalText(
          '1234,5',
          decimalSeparator: '.',
          groupingSeparator: ',',
        ),
        '1,234.5',
      );
    });
  });

  group('second review (PR #456): parseInput', () {
    late ProviderContainer container;
    late ConversionsNotifier notifier;
    final inches = UnitData(
      Length().getUnit(LENGTH.inches),
      tec: TextEditingController(),
      validator: VALIDATOR.rational,
    );

    setUp(() {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      container = ProviderContainer(
        overrides: [
          decimalSeparatorProvider.overrideWithValue('.'),
          groupingSeparatorProvider.overrideWithValue(','),
        ],
      );
      notifier = container.read(ConversionsNotifier.provider.notifier);
    });

    tearDown(() => container.dispose());

    test('rendered results still parse', () {
      expect(notifier.parseInput(inches, '5/16↑'), 5 / 16);
      expect(notifier.parseInput(inches, '1/2↓ or 9/16↑'), 0.5);
      expect(notifier.parseInput(inches, '1 3/4'), 1.75);
      expect(notifier.parseInput(inches, '1,234.5'), 1234.5);
    });

    test('hand-typed arrows and trailing text are invalid', () {
      expect(notifier.parseInput(inches, '1/2 or junk'), isNull);
      expect(notifier.parseInput(inches, '1/2↓ or 9/16↑x'), isNull);
      expect(notifier.parseInput(inches, '1↑/2'), isNull);
      expect(notifier.parseInput(inches, '1.5↑'), isNull);
      expect(notifier.parseInput(inches, '3↑4'), isNull);
    });

    test('the other decimal point is invalid, not a crash', () async {
      // Let the setting load first, or the load overwrites the value set.
      await container.read(thousandsSeparatorProvider.future);
      container.read(thousandsSeparatorProvider.notifier).set(false);
      expect(notifier.parseInput(inches, '1,5'), isNull);
      expect(notifier.parseInput(inches, '1.5'), 1.5);
    });
  });
}
