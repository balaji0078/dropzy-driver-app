import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core_api/api_error.dart';
import '../../core_api/connectivity.dart';
import '../../core_api/copy.dart';
import '../../core_api/formatting.dart';
import '../../core_api/labels.dart';
import '../../core_api/local/sync_engine.dart';
import '../../core_api/models.dart';
import 'sync_queue_screen.dart';

const Color kPurple = Color(0xFFC084FC);
const Color kOrange = Color(0xFFFB923C);
const Color kNeutral = Color(0xFFB8B3C7);

Color toneColor(LabelTone t) => switch (t) {
      LabelTone.neutral => kNeutral,
      LabelTone.amber => DropzyColors.warning,
      LabelTone.green => DropzyColors.success,
      LabelTone.purple => kPurple,
      LabelTone.red => DropzyColors.danger,
    };

/// Pill with icon + text (colour is never the only indicator, §1.10).
class Pill extends StatelessWidget {
  const Pill({
    super.key,
    required this.icon,
    required this.text,
    required this.color,
    this.outlined = false,
    this.dense = false,
  });

  final IconData icon;
  final String text;
  final Color color;
  final bool outlined;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final fg = outlined ? kNeutral : color;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: dense ? 8 : 10, vertical: dense ? 4 : 6),
      decoration: BoxDecoration(
        color: outlined ? Colors.transparent : color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
        border: outlined ? Border.all(color: kNeutral.withValues(alpha: 0.7)) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: dense ? 13 : 15, color: fg),
          const SizedBox(width: 5),
          Flexible(
            child: Text(text,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: fg, fontSize: dense ? 11.5 : 12.5, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

/// §3.4 payment label chip (+ optional next-step hint).
class PaymentLabelChip extends StatelessWidget {
  const PaymentLabelChip(this.view, {super.key, this.showHint = true, this.dense = false});
  final PaymentLabelView view;
  final bool showHint;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final chip = Pill(
      icon: view.icon,
      text: view.fullText,
      color: toneColor(view.tone),
      outlined: view.stale,
      dense: dense,
    );
    if (!showHint || view.hint == null) return chip;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        chip,
        const SizedBox(height: 6),
        Text(view.hint!, style: const TextStyle(color: DropzyColors.inkSoft, height: 1.35)),
      ],
    );
  }
}

/// Customer state chip with the §2.4 icon and the server's `stateLabel`.
class StateChip extends StatelessWidget {
  const StateChip({super.key, required this.state, this.label, this.dense = false});
  final String state;
  final String? label;
  final bool dense;

  static const _icons = <String, IconData>{
    'PAYMENT_PENDING': Icons.schedule,
    'PAYMENT_FAILED': Icons.error_outline,
    'EXPIRED': Icons.block,
    'BOOKED': Icons.check,
    'WEIGHT_CHECK_REQUIRED': Icons.scale,
    'WEIGHT_REVIEW': Icons.search,
    'SURCHARGE_PAYMENT_PENDING': Icons.warning_amber_rounded,
    'READY_FOR_ORIGIN_HANDOFF': Icons.check,
    'ACCEPTED_AT_ORIGIN': Icons.handshake_outlined,
    'LOADED': Icons.directions_bus,
    'IN_TRANSIT': Icons.route,
    'ARRIVED_AT_DESTINATION': Icons.place,
    'WAREHOUSE_HOLD_UNPAID': Icons.lock,
    'WAREHOUSE_HELD_OTHER': Icons.lock,
    'READY_FOR_PICKUP': Icons.store,
    'DELIVERED': Icons.done_all,
    'PICKED_UP': Icons.done_all,
    'CANCELLED': Icons.cancel_outlined,
    'RETURN_IN_PROGRESS': Icons.undo,
    'RETURNED': Icons.undo,
  };

  static Color colorFor(String state) {
    switch (state) {
      case 'DELIVERED':
      case 'PICKED_UP':
      case 'READY_FOR_ORIGIN_HANDOFF':
        return DropzyColors.success;
      case 'CANCELLED':
      case 'EXPIRED':
      case 'PAYMENT_FAILED':
      case 'WAREHOUSE_HOLD_UNPAID':
        return DropzyColors.danger;
      case 'SURCHARGE_PAYMENT_PENDING':
      case 'WEIGHT_REVIEW':
      case 'WAREHOUSE_HELD_OTHER':
      case 'WEIGHT_CHECK_REQUIRED':
        return DropzyColors.warning;
    }
    return DropzyColors.info;
  }

  @override
  Widget build(BuildContext context) => Pill(
        icon: _icons[state] ?? Icons.info_outline,
        text: (label == null || label!.isEmpty) ? state.replaceAll('_', ' ').toLowerCase() : label!,
        color: colorFor(state),
        dense: dense,
      );
}

/// Orange "Unsynced" chip (§3.6 visual marking).
class UnsyncedChip extends StatelessWidget {
  const UnsyncedChip({super.key, this.dense = true});
  final bool dense;
  @override
  Widget build(BuildContext context) =>
      Pill(icon: Icons.cloud_off, text: DriverCopy.unsynced, color: kOrange, dense: dense);
}

class RejectedChip extends StatelessWidget {
  const RejectedChip({super.key, this.dense = true});
  final bool dense;
  @override
  Widget build(BuildContext context) => Pill(
      icon: Icons.report_gmailerrorred, text: DriverCopy.rejectedByServer, color: DropzyColors.danger, dense: dense);
}

IconData holdIcon(String type) => switch (type) {
      'SURCHARGE_UNPAID' => Icons.currency_rupee,
      'DISPUTE' => Icons.gavel,
      'IDENTITY' => Icons.badge_outlined,
      'SAFETY' => Icons.health_and_safety_outlined,
      'OPERATIONAL' => Icons.engineering_outlined,
      'CUTOFF_EXPIRED' => Icons.timer_off,
      _ => Icons.pause_circle_outline,
    };

/// Full-width banner (offline, directives, errors).
class NoticeBanner extends StatelessWidget {
  const NoticeBanner({super.key, required this.text, this.icon, this.color, this.detail, this.bold = false});
  final String text;
  final String? detail;
  final IconData? icon;
  final Color? color;
  final bool bold;

  factory NoticeBanner.offline(String text) =>
      NoticeBanner(text: text, icon: Icons.cloud_off, color: kOrange);

  @override
  Widget build(BuildContext context) {
    final c = color ?? DropzyColors.info;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.withValues(alpha: 0.55)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon ?? Icons.info_outline, color: c, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(text,
                    style: TextStyle(
                        color: DropzyColors.ink,
                        height: 1.35,
                        fontWeight: bold ? FontWeight.w800 : FontWeight.w600)),
                if (detail != null) ...[
                  const SizedBox(height: 4),
                  Text(detail!, style: const TextStyle(color: DropzyColors.inkSoft, height: 1.35)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// SnackBar with the §6 copy; "Details" reveals the correlation id (§1.2).
void showCopy(BuildContext context, String message, {String? correlationId}) {
  final m = ScaffoldMessenger.maybeOf(context);
  if (m == null) return;
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    content: Text(message),
    duration: const Duration(seconds: 6),
    action: correlationId == null
        ? null
        : SnackBarAction(
            label: 'Details',
            onPressed: () => showCorrelation(context, correlationId),
          ),
  ));
}

void showError(BuildContext context, Object e, {String? warehouseName, String? amountDisplay}) {
  if (e is CoreApiException) {
    showCopy(context, DriverCopy.forError(e, warehouseName: warehouseName, amountDisplay: amountDisplay),
        correlationId: e.correlationId);
  } else {
    showCopy(context, 'Something went wrong. Please try again.');
  }
}

void showCorrelation(BuildContext context, String correlationId) {
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Details for support'),
      content: SelectableText('Reference: $correlationId'),
      actions: [
        TextButton(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: correlationId));
            Navigator.pop(ctx);
          },
          child: const Text('Copy'),
        ),
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
      ],
    ),
  );
}

Future<bool> confirmDialog(BuildContext context,
    {required String title, required String body, String confirm = 'Confirm', bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: TextButton.styleFrom(foregroundColor: danger ? DropzyColors.danger : DropzyColors.primary),
          child: Text(confirm),
        ),
      ],
    ),
  );
  return r == true;
}

/// App-bar sync status: count of unsynced records, opens D12.
class SyncStatusButton extends StatelessWidget {
  const SyncStatusButton({super.key, this.color});
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final sync = context.watch<SyncEngine>();
    final offline = context.watch<ConnectivityMonitor>().offline;
    final n = sync.openCount;
    final rejected = sync.items.where((i) => i.status.name == 'rejected').length;
    final needsConfirm = sync.awaitingConfirmation != null;
    final icon = offline
        ? Icons.cloud_off
        : (n > 0 ? Icons.cloud_upload_outlined : Icons.cloud_done_outlined);
    return IconButton(
      tooltip: n > 0 ? DriverCopy.unsyncedCount(n) : 'Sync queue',
      onPressed: () =>
          Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SyncQueueScreen())),
      icon: Badge(
        isLabelVisible: n > 0 || rejected > 0 || needsConfirm,
        backgroundColor: (rejected > 0 || needsConfirm) ? DropzyColors.danger : kOrange,
        label: Text(n > 0 ? '$n' : '!'),
        child: Icon(icon, color: color ?? (offline ? kOrange : DropzyColors.ink)),
      ),
    );
  }
}

/// Section title used inside cards.
class CardTitle extends StatelessWidget {
  const CardTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(
            child: Text(text,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: DropzyColors.ink)),
          ),
          if (trailing != null) trailing!,
        ],
      );
}

class KeyValueRow extends StatelessWidget {
  const KeyValueRow(this.k, this.v, {super.key, this.bold = false});
  final String k;
  final String v;
  final bool bold;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 5,
              child: Text(k,
                  style: TextStyle(
                      color: bold ? DropzyColors.ink : DropzyColors.inkSoft,
                      fontWeight: bold ? FontWeight.w800 : FontWeight.w500)),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 4,
              child: Text(v,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                      color: DropzyColors.ink,
                      fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                      fontSize: bold ? 16 : 14)),
            ),
          ],
        ),
      );
}

/// §6.1 surcharge breakdown, rendered from server values only.
class BreakdownTable extends StatelessWidget {
  const BreakdownTable({
    super.key,
    required this.declared,
    required this.actual,
    required this.rawDifference,
    this.toleranceGrams,
    this.billableDifference,
    this.breakdown,
    this.taxRateBps,
    this.tariffVersion,
    this.quoteVersion,
    this.totalLabel = 'Total due',
  });

  final String declared;
  final String actual;
  final String rawDifference;
  final int? toleranceGrams;
  final String? billableDifference;
  final SurchargeBreakdown? breakdown;
  final int? taxRateBps;
  final int? tariffVersion;
  final int? quoteVersion;
  final String totalLabel;

  @override
  Widget build(BuildContext context) {
    final b = breakdown;
    String? billable = billableDifference;
    if (b != null && b.extraUnits != null && b.incrementGrams != null && billable != null) {
      billable = '$billable (${b.extraUnits} × ${Fmt.grams(b.incrementGrams!)})';
    }
    final rows = <Widget>[
      KeyValueRow('Declared weight', declared),
      KeyValueRow('Measured weight', actual),
      KeyValueRow('Difference', rawDifference),
      if (toleranceGrams != null) KeyValueRow('Allowed variance', Fmt.grams(toleranceGrams!)),
      if (billable != null) KeyValueRow('Billable extra weight', billable),
    ];
    if (b != null) {
      for (final l in b.lines) {
        rows.add(KeyValueRow(_lineLabel(l, b), Fmt.inr(l.amountPaise)));
      }
      final total = b.display['total'] ?? (b.totalPaise == null ? null : Fmt.inr(b.totalPaise!));
      if (total != null) rows.add(KeyValueRow(totalLabel, total, bold: true));
    }
    final tv = tariffVersion ?? b?.tariffVersion;
    final footer = [
      if (tv != null) 'Tariff version $tv',
      if (quoteVersion != null) 'Quote v$quoteVersion',
    ].join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...rows,
        if (footer.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(footer, style: const TextStyle(color: DropzyColors.inkSoft, fontSize: 12.5)),
        ],
      ],
    );
  }

  String _lineLabel(BreakdownLine l, SurchargeBreakdown b) {
    if (l.code == 'SURCHARGE' && b.extraUnits != null && b.ratePerIncrementPaise != null) {
      return 'Extra weight (${b.extraUnits} × ${Fmt.inr(b.ratePerIncrementPaise!)})';
    }
    if (l.code == 'TAX' && taxRateBps != null) {
      final pct = taxRateBps! % 100 == 0 ? '${taxRateBps! ~/ 100}' : (taxRateBps! / 100).toStringAsFixed(2);
      return 'GST $pct%';
    }
    return l.label;
  }
}
