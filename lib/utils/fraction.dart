/// Fraction input and output for imperial units.
///
/// Input: [parseFraction] reads `3/4`, `7/4`, `1 3/4` and their signed forms.
/// Output: [nearestFractions] finds the multiple of `1/precision` closest to a
/// value, and [formatNearest] writes it as a reduced mixed number with an arrow
/// telling which way the shown value is off from the real one.
library;

import 'package:converterpro/utils/number_format.dart';

/// The precisions offered in the settings, as denominators.
const List<int> fractionPrecisions = [2, 4, 8, 16, 32, 64, 128];

/// Arrow shown after a fraction that is larger than the real value.
const String fractionOverArrow = '↑';

/// Arrow shown after a fraction that is smaller than the real value.
const String fractionUnderArrow = '↓';

/// A fraction or mixed number. Each number is digits, optionally grouped in
/// threes by [groupingSeparator] (`1,234 1/2`).
RegExp _fractionPattern(String? groupingSeparator) {
  final n = groupingSeparator == null || groupingSeparator.isEmpty
      ? r'\d+'
      : '\\d+(?:${RegExp.escape(groupingSeparator)}\\d{3})*';
  return RegExp('^([+-]?)\\s*(?:($n)\\s+)?($n)\\s*/\\s*($n)\$');
}

/// Whether [text] looks like a fraction (it contains a `/`).
bool isFractionText(String text) => text.contains('/');

/// Parses a fraction or mixed number such as `3/4`, `7/4`, `1 3/4` or
/// `-1 3/4`, whose numbers may be grouped by [groupingSeparator]
/// (`1,234 1/2`). Returns null when [text] is not one, the denominator is 0,
/// or a number is too large for an `int`.
double? parseFraction(String text, {String? groupingSeparator}) {
  final match = _fractionPattern(groupingSeparator).firstMatch(text.trim());
  if (match == null) return null;
  int? number(String? digits) => digits == null
      ? 0
      : int.tryParse(stripGroupingSeparator(digits, groupingSeparator));
  final whole = number(match.group(2));
  final numerator = number(match.group(3));
  final denominator = number(match.group(4));
  if (whole == null || numerator == null || denominator == null) return null;
  if (denominator == 0) return null;
  final value = whole + numerator / denominator;
  return match.group(1) == '-' ? -value : value;
}

/// A multiple of `1/precision`, reduced, with the side of the real value it
/// lies on.
class FractionApprox {
  const FractionApprox({
    required this.negative,
    required this.whole,
    required this.numerator,
    required this.denominator,
    required this.direction,
  });

  final bool negative;
  final int whole;

  /// 0 when the value is a whole number.
  final int numerator;

  /// 1 when the value is a whole number.
  final int denominator;

  /// +1 when this fraction is larger than the real value, -1 when smaller,
  /// 0 when equal.
  final int direction;

  @override
  String toString() {
    final sign = negative && (whole != 0 || numerator != 0) ? '-' : '';
    if (numerator == 0) return '$sign$whole';
    if (whole == 0) return '$sign$numerator/$denominator';
    return '$sign$whole $numerator/$denominator';
  }
}

/// Relative tolerance used to call a value exact or exactly halfway, so that
/// floating point noise from a conversion does not add an arrow.
const double _tolerance = 1e-9;

/// The most of a step the tolerance may cover, so that for a large value it
/// never swallows a real fraction of a step.
const double _maxTolerance = 1e-3;

/// The multiple of `1/precision` nearest to [value].
///
/// Returns one entry, or two (lower first) when [value] is exactly halfway
/// between two multiples. Returns an empty list when [value] is not finite or
/// too large to count in `1/precision` steps.
List<FractionApprox> nearestFractions(double value, int precision) {
  if (!value.isFinite || precision <= 0) return const [];
  final negative = value < 0;
  final steps = value.abs() * precision;
  if (steps > 1e15) return const [];

  final tolerance = (_tolerance * (steps < 1 ? 1 : steps)).clamp(
    0.0,
    _maxTolerance,
  );
  final lower = steps.floorToDouble();
  final remainder = steps - lower;

  FractionApprox make(int count, int absDirection) {
    final whole = count ~/ precision;
    var numerator = count % precision;
    var denominator = precision;
    if (numerator == 0) {
      denominator = 1;
    } else {
      final divisor = numerator.gcd(denominator);
      numerator ~/= divisor;
      denominator ~/= divisor;
    }
    return FractionApprox(
      negative: negative,
      whole: whole,
      numerator: numerator,
      denominator: denominator,
      // For a negative value a larger magnitude is a smaller number.
      direction: negative ? -absDirection : absDirection,
    );
  }

  if (remainder <= tolerance) {
    // A value that is not zero but rounds to 0 is not exact: mark it as
    // rounded down, so formatNearest falls back to the decimal.
    final direction = lower == 0 && value != 0 ? -1 : 0;
    return [make(lower.toInt(), direction)];
  }
  if (1 - remainder <= tolerance) return [make(lower.toInt() + 1, 0)];
  if ((remainder - 0.5).abs() <= tolerance) {
    final below = make(lower.toInt(), -1);
    final above = make(lower.toInt() + 1, 1);
    // Keep the numerically smaller one first.
    return negative ? [above, below] : [below, above];
  }
  return remainder < 0.5
      ? [make(lower.toInt(), -1)]
      : [make(lower.toInt() + 1, 1)];
}

/// Writes the result of [nearestFractions]: `5/16↑`, `1 3/4`, or for a value
/// exactly halfway `1/2↓ or 9/16↑`. Returns null for an empty list, and when a
/// value that is not zero would be shown as `0`, so the caller shows the
/// decimal instead.
String? formatNearest(List<FractionApprox> fractions) {
  if (fractions.isEmpty) return null;
  if (fractions.any(
    (f) => f.whole == 0 && f.numerator == 0 && f.direction != 0,
  )) {
    return null;
  }
  return fractions
      .map(
        (f) =>
            '$f${switch (f.direction) {
              1 => fractionOverArrow,
              -1 => fractionUnderArrow,
              _ => '',
            }}',
      )
      .join(' or ');
}

/// One fraction as [FractionApprox.toString] writes it: `2`, `3/4`, `-1 3/4`.
const String _renderedFraction = r'-?(?:\d+ \d+/\d+|\d+/\d+|\d+)';

/// A whole result as [formatNearest] writes it: one fraction with an optional
/// arrow, or the halfway pair `1/2↓ or 9/16↑`.
final RegExp _renderedResult = RegExp(
  '^($_renderedFraction)(?:[$fractionOverArrow$fractionUnderArrow]'
  '|$fractionUnderArrow or $_renderedFraction$fractionOverArrow)?\$',
);

/// When [text] is exactly a result written by [formatNearest] (`5/16↑`,
/// `1/2↓ or 9/16↑`), its first fraction without the arrow, so that a field
/// showing a result can be edited as a plain fraction. Any other text is
/// returned unchanged, so an arrow or ` or ` typed by hand stays in it and the
/// text fails to parse.
String stripFractionDecorations(String text) {
  final match = _renderedResult.firstMatch(text.trim());
  return match == null ? text : match.group(1)!;
}

/// [value] as the nearest multiple of `1/precision`, formatted by
/// [formatNearest].
String? formatFraction(double value, int precision) =>
    formatNearest(nearestFractions(value, precision));
