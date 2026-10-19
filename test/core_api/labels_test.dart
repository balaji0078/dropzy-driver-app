import 'package:dropzy_driver/core_api/labels.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('§3.4 payment label rendering', () {
    test('every server code maps to the verbatim text, icon and tone', () {
      const expected = {
        'NOT_REQUESTED': ('Not requested', Icons.remove_circle_outline, LabelTone.neutral),
        'AWAITING_PAYMENT': ('Awaiting payment', Icons.hourglass_empty, LabelTone.amber),
        'PAYMENT_PENDING_VERIFICATION':
            ('Payment pending verification', Icons.sync, LabelTone.amber),
        'PAID': ('Paid', Icons.check_circle, LabelTone.green),
        'DISPUTED': ('Disputed', Icons.gavel, LabelTone.purple),
        'EXPIRED_CUTOFF_PASSED': ('Expired — cutoff passed', Icons.timer_off, LabelTone.red),
        'WAREHOUSE_HOLD': ('Warehouse hold', Icons.warehouse, LabelTone.red),
      };
      expected.forEach((code, e) {
        final v = PaymentLabels.render(code: code, age: Duration.zero);
        expect(v.text, e.$1, reason: code);
        expect(v.icon, e.$2, reason: code);
        expect(v.tone, e.$3, reason: code);
        expect(v.stale, isFalse);
        expect(v.unknown, isFalse);
      });
    });

    test('next-step hints', () {
      expect(PaymentLabels.render(code: 'NOT_REQUESTED').hint, isNull);
      expect(PaymentLabels.render(code: 'AWAITING_PAYMENT', amountDisplay: '₹47.20').hint,
          'Customer must pay ₹47.20 in the app. Do not load.');
      expect(PaymentLabels.render(code: 'PAYMENT_PENDING_VERIFICATION').hint,
          'Waiting for the payment provider. Do not accept screenshots.');
      expect(PaymentLabels.render(code: 'PAID', age: Duration.zero).hint,
          'Surcharge paid — eligible to proceed');
      expect(PaymentLabels.render(code: 'PAID', age: Duration.zero, waived: true).hint,
          'Waived by Dropzy — eligible to proceed');
      expect(PaymentLabels.render(code: 'DISPUTED').hint,
          'Under review by operations. Do not load.');
      expect(
          PaymentLabels.render(
                  code: 'EXPIRED_CUTOFF_PASSED', warehouseName: 'Dropzy Bengaluru Hub — Majestic')
              .hint,
          'Do not hand over. Take the parcel to Dropzy Bengaluru Hub — Majestic.');
      expect(PaymentLabels.render(code: 'WAREHOUSE_HOLD').hint,
          'Parcel is held at the warehouse until paid.');
    });

    test('server text is shown verbatim when present', () {
      final v = PaymentLabels.render(code: 'AWAITING_PAYMENT', serverText: 'Awaiting payment');
      expect(v.text, 'Awaiting payment');
      final w = PaymentLabels.render(
          code: 'PAID', age: Duration.zero, serverSubtext: 'Waived by Dropzy — eligible to proceed');
      expect(w.hint, 'Waived by Dropzy — eligible to proceed');
    });

    test('missing code renders as Not requested', () {
      expect(PaymentLabels.render(code: null).text, 'Not requested');
    });
  });

  group('staleness rule', () {
    final synced = DateTime.utc(2026, 10, 19, 10, 5); // 03:35 PM IST

    test('cached data gets a grey outline flag and "(last synced hh:mm)"', () {
      final v = PaymentLabels.render(
          code: 'AWAITING_PAYMENT',
          cached: true,
          syncedAt: synced,
          age: const Duration(minutes: 10));
      expect(v.stale, isTrue);
      expect(v.suffix, '(last synced 03:35 PM)');
      expect(v.fullText, 'Awaiting payment (last synced 03:35 PM)');
    });

    test('PAID up to 30 minutes old is still Paid', () {
      final v = PaymentLabels.render(
          code: 'PAID', cached: true, syncedAt: synced, age: const Duration(minutes: 30));
      expect(v.text, 'Paid');
      expect(v.unknown, isFalse);
      expect(v.paymentClear, isTrue);
    });

    test('PAID older than 30 minutes becomes "Status unknown — sync to confirm"', () {
      final v = PaymentLabels.render(
          code: 'PAID',
          cached: true,
          syncedAt: synced,
          age: const Duration(minutes: 30, seconds: 1));
      expect(v.text, 'Status unknown — sync to confirm');
      expect(v.unknown, isTrue);
      expect(v.paymentClear, isFalse);
      expect(v.tone, LabelTone.neutral);
      expect(v.icon, isNot(Icons.check_circle));
      expect(v.hint, isNull);
    });

    test('stale PAID is never shown even when not flagged as cached', () {
      final v = PaymentLabels.render(code: 'PAID', age: const Duration(hours: 2));
      expect(v.unknown, isTrue);
    });

    test('other labels are not hidden by age', () {
      final v = PaymentLabels.render(
          code: 'NOT_REQUESTED', cached: true, syncedAt: synced, age: const Duration(hours: 3));
      expect(v.text, 'Not requested');
      expect(v.paymentClear, isTrue);
    });
  });
}
