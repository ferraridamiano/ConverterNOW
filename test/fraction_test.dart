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
      expect(stripFractionDecorations('1 3/4'), '1 3/4');
    });

    test('values it cannot count fall back to null', () {
      expect(formatFraction(double.nan, 16), isNull);
      expect(formatFraction(double.infinity, 16), isNull);
      expect(formatFraction(1e20, 128), isNull);
    });
  });
}
