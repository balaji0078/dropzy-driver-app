import 'package:intl/intl.dart';

/// Display formatting shared by every core screen (CLIENT_CONTRACTS.md §1.8,
/// PRICING.md §4.5). Money and weights are only ever *formatted* here — never
/// computed.
class Fmt {
  Fmt._();

  static const Duration _ist = Duration(hours: 5, minutes: 30);

  /// `4720 → ₹47.20`, `181900 → ₹1,819.00`, `10000000 → ₹1,00,000.00`.
  static String inr(int paise) {
    final p = paise < 0 ? 0 : paise;
    final rupees = p ~/ 100;
    final frac = (p % 100).toString().padLeft(2, '0');
    return '₹${_indianGroup(rupees)}.$frac';
  }

  static String _indianGroup(int n) {
    final s = n.toString();
    if (s.length <= 3) return s;
    final last3 = s.substring(s.length - 3);
    var rest = s.substring(0, s.length - 3);
    final parts = <String>[];
    while (rest.length > 2) {
      parts.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) parts.insert(0, rest);
    return '${parts.join(',')},$last3';
  }

  /// PRICING.md §4.5 FormatKg: `500 → 0.50 kg`, `1250 → 1.25 kg`, `1251 → 1.251 kg`.
  static String kg(int grams) {
    final g = grams.abs();
    final whole = g ~/ 1000;
    final rem = g % 1000;
    if (g % 10 == 0) {
      return '$whole.${(rem ~/ 10).toString().padLeft(2, '0')} kg';
    }
    return '$whole.${rem.toString().padLeft(3, '0')} kg';
  }

  /// Signed difference: `+0.30 kg`, `−0.10 kg` (U+2212), `0.00 kg`.
  static String signedKg(int grams) {
    if (grams > 0) return '+${kg(grams)}';
    if (grams < 0) return '−${kg(grams)}';
    return kg(0);
  }

  /// Small allowances read better in grams (`50 g`); ≥ 1 kg uses [kg].
  static String grams(int grams) => grams.abs() < 1000 ? '$grams g' : kg(grams);

  static DateTime toIst(DateTime t) => t.toUtc().add(_ist);

  /// `19 Oct, 03:35 PM` (IST).
  static String dateTime(DateTime t) => DateFormat('dd MMM, hh:mm a').format(toIst(t));

  /// `03:35 PM` (IST) — "Last synced {hh:mm}".
  static String time(DateTime t) => DateFormat('hh:mm a').format(toIst(t));

  /// `03:35 PM, 19 Oct` (IST) — payment deadline.
  static String timeDate(DateTime t) => DateFormat('hh:mm a, dd MMM').format(toIst(t));

  /// `{h} h {m} min`, under 1 h `{m} min`, under 1 min `less than a minute`.
  static String countdown(Duration d) {
    if (d.isNegative || d.inSeconds < 60) return 'less than a minute';
    final h = d.inHours;
    final m = d.inMinutes % 60;
    if (h == 0) return '$m min';
    return '$h h $m min';
  }
}
