import 'package:flutter/material.dart';

import 'copy.dart';
import 'formatting.dart';

/// Background tone of a payment chip (CLIENT_CONTRACTS.md §3.4).
enum LabelTone { neutral, amber, green, purple, red }

/// What the payment chip shows. Built only from the server's
/// `surcharge.driverLabel`; the app never derives "Paid".
class PaymentLabelView {
  const PaymentLabelView({
    required this.code,
    required this.text,
    required this.icon,
    required this.tone,
    this.hint,
    this.stale = false,
    this.unknown = false,
    this.suffix,
  });

  /// Server code (NOT_REQUESTED … WAREHOUSE_HOLD).
  final String code;
  final String text;
  final IconData icon;
  final LabelTone tone;

  /// Next-step hint shown under the chip.
  final String? hint;

  /// Rendered from cached data: grey outline + [suffix].
  final bool stale;

  /// A cached PAID older than [PaymentLabels.paidMaxAge] — shown as
  /// "Status unknown — sync to confirm" and never treated as Paid.
  final bool unknown;

  /// "(last synced {hh:mm})" when [stale].
  final String? suffix;

  String get fullText => suffix == null ? text : '$text $suffix';

  /// Only a fresh, server-confirmed PAID or NOT_REQUESTED lets the driver proceed.
  bool get paymentClear => !unknown && (code == 'PAID' || code == 'NOT_REQUESTED');
}

class PaymentLabels {
  PaymentLabels._();

  /// PAID is never shown for data older than this (§3.4); also the maximum
  /// cache age for queueing ACCEPT/LOAD offline (§3.6).
  static const Duration paidMaxAge = Duration(minutes: 30);

  static const Map<String, String> texts = {
    'NOT_REQUESTED': 'Not requested',
    'AWAITING_PAYMENT': 'Awaiting payment',
    'PAYMENT_PENDING_VERIFICATION': 'Payment pending verification',
    'PAID': 'Paid',
    'DISPUTED': 'Disputed',
    'EXPIRED_CUTOFF_PASSED': 'Expired — cutoff passed',
    'WAREHOUSE_HOLD': 'Warehouse hold',
  };

  static const Map<String, IconData> icons = {
    'NOT_REQUESTED': Icons.remove_circle_outline,
    'AWAITING_PAYMENT': Icons.hourglass_empty,
    'PAYMENT_PENDING_VERIFICATION': Icons.sync,
    'PAID': Icons.check_circle,
    'DISPUTED': Icons.gavel,
    'EXPIRED_CUTOFF_PASSED': Icons.timer_off,
    'WAREHOUSE_HOLD': Icons.warehouse,
  };

  static const Map<String, LabelTone> tones = {
    'NOT_REQUESTED': LabelTone.neutral,
    'AWAITING_PAYMENT': LabelTone.amber,
    'PAYMENT_PENDING_VERIFICATION': LabelTone.amber,
    'PAID': LabelTone.green,
    'DISPUTED': LabelTone.purple,
    'EXPIRED_CUTOFF_PASSED': LabelTone.red,
    'WAREHOUSE_HOLD': LabelTone.red,
  };

  /// Renders `surcharge.driverLabel`.
  ///
  /// * [serverText]/[serverSubtext]: `driverLabelText`/`driverLabelSubtext`
  ///   (shown verbatim when present).
  /// * [age]: how old the snapshot is; [syncedAt]: its `serverTime`.
  /// * [cached]: the snapshot comes from the local cache (offline / not yet
  ///   refreshed) → grey outline and "(last synced {hh:mm})".
  static PaymentLabelView render({
    required String? code,
    String? serverText,
    String? serverSubtext,
    bool waived = false,
    String? amountDisplay,
    String? warehouseName,
    Duration? age,
    DateTime? syncedAt,
    bool cached = false,
  }) {
    final c = (code == null || code.isEmpty) ? 'NOT_REQUESTED' : code;
    final suffix = cached && syncedAt != null ? '(last synced ${Fmt.time(syncedAt)})' : null;
    final tooOld = age != null && age > paidMaxAge;

    if (c == 'PAID' && (tooOld || (cached && age == null))) {
      return PaymentLabelView(
        code: c,
        text: DriverCopy.statusUnknown,
        icon: Icons.help_outline,
        tone: LabelTone.neutral,
        stale: true,
        unknown: true,
        suffix: suffix,
      );
    }

    final text = (serverText != null && serverText.isNotEmpty) ? serverText : (texts[c] ?? c);
    return PaymentLabelView(
      code: c,
      text: text,
      icon: icons[c] ?? Icons.info_outline,
      tone: tones[c] ?? LabelTone.neutral,
      hint: _hint(c, serverSubtext, waived, amountDisplay, warehouseName),
      stale: cached,
      suffix: suffix,
    );
  }

  static String? _hint(
      String c, String? subtext, bool waived, String? amount, String? warehouseName) {
    switch (c) {
      case 'NOT_REQUESTED':
        return null;
      case 'AWAITING_PAYMENT':
        return 'Customer must pay ${amount ?? 'the extra charge'} in the app. Do not load.';
      case 'PAYMENT_PENDING_VERIFICATION':
        return 'Waiting for the payment provider. Do not accept screenshots.';
      case 'PAID':
        if (subtext != null && subtext.isNotEmpty) return subtext;
        return waived ? DriverCopy.waivedPanel : DriverCopy.paidPanel;
      case 'DISPUTED':
        return 'Under review by operations. Do not load.';
      case 'EXPIRED_CUTOFF_PASSED':
        return 'Do not hand over. Take the parcel to ${warehouseName ?? 'the warehouse'}.';
      case 'WAREHOUSE_HOLD':
        return 'Parcel is held at the warehouse until paid.';
    }
    return subtext;
  }
}
