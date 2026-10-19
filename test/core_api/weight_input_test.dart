import 'package:dropzy_driver/core_api/formatting.dart';
import 'package:dropzy_driver/core_api/weight_input.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('WeightRules.parse', () {
    test('kg with decimals uses string arithmetic', () {
      expect(WeightRules.parse('0.8', WeightUnit.kg).grams, 800);
      expect(WeightRules.parse('0.80', WeightUnit.kg).grams, 800);
      expect(WeightRules.parse('1.25', WeightUnit.kg).grams, 1250);
      expect(WeightRules.parse('0.005', WeightUnit.kg).grams, 5);
      expect(WeightRules.parse('12', WeightUnit.kg).grams, 12000);
      expect(WeightRules.parse('50', WeightUnit.kg).grams, 50000);
      expect(WeightRules.parse('1.001', WeightUnit.kg).grams, 1001);
    });

    test('grams are whole numbers only', () {
      expect(WeightRules.parse('800', WeightUnit.g).grams, 800);
      expect(WeightRules.parse('1', WeightUnit.g).grams, 1);
      expect(WeightRules.parse('50000', WeightUnit.g).grams, 50000);
      expect(WeightRules.parse('80.5', WeightUnit.g).isValid, isFalse);
    });

    test('rejects bad formats', () {
      for (final bad in ['', ' 1', '1 ', '1.2.3', '1,5', '-1', '+1', '1e3', 'NaN', '.5', '1.', '1.2345', '1000']) {
        expect(WeightRules.parse(bad, WeightUnit.kg).isValid, isFalse, reason: 'kg "$bad"');
      }
      for (final bad in ['', '1.0', '1234567', '-5', '1e2']) {
        expect(WeightRules.parse(bad, WeightUnit.g).isValid, isFalse, reason: 'g "$bad"');
      }
    });

    test('bounds 1 g .. 50 kg', () {
      expect(WeightRules.parse('0', WeightUnit.g).isValid, isFalse);
      expect(WeightRules.parse('0.000', WeightUnit.kg).isValid, isFalse);
      expect(WeightRules.parse('50001', WeightUnit.g).isValid, isFalse);
      expect(WeightRules.parse('50.001', WeightUnit.kg).isValid, isFalse);
      expect(WeightRules.parse('50001', WeightUnit.g).error, WeightRules.invalidCopy);
    });
  });

  group('WeightInputFormatter', () {
    TextEditingValue apply(WeightUnit u, String oldText, String newText) =>
        WeightInputFormatter(u).formatEditUpdate(
            TextEditingValue(text: oldText), TextEditingValue(text: newText));

    test('kg allows digits and one dot with up to 3 decimals', () {
      expect(apply(WeightUnit.kg, '0', '0.').text, '0.');
      expect(apply(WeightUnit.kg, '0.', '0.8').text, '0.8');
      expect(apply(WeightUnit.kg, '0.800', '0.8001').text, '0.800');
      expect(apply(WeightUnit.kg, '0.8', '0.8.').text, '0.8');
      expect(apply(WeightUnit.kg, '1', '1a').text, '1');
      expect(apply(WeightUnit.kg, '123', '1234').text, '123');
    });

    test('g allows digits only', () {
      expect(apply(WeightUnit.g, '80', '800').text, '800');
      expect(apply(WeightUnit.g, '80', '80.').text, '80');
      expect(apply(WeightUnit.g, '80', '80,').text, '80');
    });
  });

  group('Fmt', () {
    test('kg per PRICING §4.5', () {
      expect(Fmt.kg(500), '0.50 kg');
      expect(Fmt.kg(1250), '1.25 kg');
      expect(Fmt.kg(1251), '1.251 kg');
      expect(Fmt.kg(800), '0.80 kg');
      expect(Fmt.signedKg(300), '+0.30 kg');
      expect(Fmt.signedKg(-100), '−0.10 kg');
      expect(Fmt.signedKg(0), '0.00 kg');
      expect(Fmt.grams(50), '50 g');
    });

    test('INR with Indian grouping', () {
      expect(Fmt.inr(4720), '₹47.20');
      expect(Fmt.inr(181900), '₹1,819.00');
      expect(Fmt.inr(10000000), '₹1,00,000.00');
      expect(Fmt.inr(5), '₹0.05');
    });

    test('IST times and countdown', () {
      final t = DateTime.utc(2026, 10, 19, 10, 5);
      expect(Fmt.dateTime(t), '19 Oct, 03:35 PM');
      expect(Fmt.time(t), '03:35 PM');
      expect(Fmt.countdown(const Duration(hours: 1, minutes: 25)), '1 h 25 min');
      expect(Fmt.countdown(const Duration(minutes: 25)), '25 min');
      expect(Fmt.countdown(const Duration(seconds: 59)), 'less than a minute');
    });
  });
}
