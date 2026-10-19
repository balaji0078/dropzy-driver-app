import 'package:flutter/services.dart';

/// Unit the driver typed the scale reading in.
enum WeightUnit { g, kg }

extension WeightUnitApi on WeightUnit {
  String get api => this == WeightUnit.g ? 'g' : 'kg';
}

/// Result of validating the actual-weight field (D6). The server re-validates
/// (PRICING.md §3); this only mirrors the same rules so the driver gets
/// immediate feedback.
class WeightParse {
  const WeightParse._(this.grams, this.error);
  const WeightParse.ok(int grams) : this._(grams, null);
  const WeightParse.invalid(String error) : this._(null, error);

  final int? grams;
  final String? error;
  bool get isValid => grams != null;
}

class WeightRules {
  WeightRules._();

  /// Bounds of an actual measurement (ACTUAL_WEIGHT_INVALID copy, §6.4).
  static const int minActualGrams = 1;
  static const int maxActualGrams = 50000;

  static final RegExp _g = RegExp(r'^[0-9]{1,6}$');
  static final RegExp _kg = RegExp(r'^[0-9]{1,3}(\.[0-9]{1,3})?$');

  /// While typing: digits and at most one dot; up to 3 decimals for kg and
  /// none for g.
  static final RegExp _gPartial = RegExp(r'^[0-9]{0,6}$');
  static final RegExp _kgPartial = RegExp(r'^[0-9]{0,3}(\.[0-9]{0,3})?$');

  static const String invalidCopy =
      'Enter the scale reading: whole grams (g) or kilograms with up to 3 decimals (kg), '
      'between 1 g and 50 kg.';

  static bool acceptsPartial(String text, WeightUnit unit) =>
      (unit == WeightUnit.g ? _gPartial : _kgPartial).hasMatch(text);

  /// Parses the exact text the driver typed (no trimming, no rounding) into
  /// grams using string arithmetic (`"0.8" kg → 800`, `"0.005" kg → 5`).
  static WeightParse parse(String text, WeightUnit unit) {
    if (text.isEmpty) return const WeightParse.invalid('Enter the scale reading.');
    int grams;
    if (unit == WeightUnit.g) {
      if (!_g.hasMatch(text)) return const WeightParse.invalid(invalidCopy);
      grams = int.parse(text);
    } else {
      if (!_kg.hasMatch(text)) return const WeightParse.invalid(invalidCopy);
      final parts = text.split('.');
      final whole = int.parse(parts[0]);
      final frac = parts.length > 1 ? parts[1].padRight(3, '0') : '000';
      grams = whole * 1000 + int.parse(frac);
    }
    if (grams < minActualGrams || grams > maxActualGrams) {
      return const WeightParse.invalid(invalidCopy);
    }
    return WeightParse.ok(grams);
  }
}

/// Input filter for the actual-weight field: rejects any edit that would
/// leave text outside the unit's partial pattern.
class WeightInputFormatter extends TextInputFormatter {
  WeightInputFormatter(this.unit);
  final WeightUnit unit;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    return WeightRules.acceptsPartial(newValue.text, unit) ? newValue : oldValue;
  }
}
