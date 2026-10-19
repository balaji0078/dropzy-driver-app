import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core_api/action_gate.dart';
import '../../core_api/api_error.dart';
import '../../core_api/connectivity.dart';
import '../../core_api/copy.dart';
import '../../core_api/core_services.dart';
import '../../core_api/driver_api.dart';
import '../../core_api/formatting.dart';
import '../../core_api/labels.dart';
import '../../core_api/local/outbox_store.dart';
import '../../core_api/local/sync_engine.dart';
import '../../core_api/models.dart';
import '../../core_api/poller.dart';
import '../../widgets/common.dart';
import 'deliver_screen.dart';
import 'reject_parcel_screen.dart';
import 'report_issue_sheet.dart';
import 'verify_weight_screen.dart';
import 'weighing_problem_screen.dart';
import 'widgets.dart';

/// D5 (+ D8 surcharge block) — `GET /shipments/{id}`; 5 s while the label is
/// AWAITING_PAYMENT / PAYMENT_PENDING_VERIFICATION, else 15 s.
class ParcelDetailScreen extends StatefulWidget {
  const ParcelDetailScreen({super.key, required this.shipmentId, this.dcn, this.initial});
  final String shipmentId;
  final String? dcn;
  final ShipmentView? initial;

  @override
  State<ParcelDetailScreen> createState() => _ParcelDetailScreenState();
}

class _ParcelDetailScreenState extends State<ParcelDetailScreen> {
  late final Poller _poller;
  ShipmentView? _view;
  DateTime? _fetchedAt; // live snapshot receipt time
  DateTime? _cacheServerTime;
  Duration _cacheAge = Duration.zero;
  bool _live = false;
  bool _busy = false;
  String? _error;

  CoreServices get _s => context.read<CoreServices>();

  static const _fastLabels = {'AWAITING_PAYMENT', 'PAYMENT_PENDING_VERIFICATION'};

  @override
  void initState() {
    super.initState();
    if (widget.initial != null) {
      _view = widget.initial;
      _fetchedAt = DateTime.now();
      _live = true;
    }
    _poller = Poller(
      interval: () => _fastLabels.contains(_view?.driverLabel)
          ? const Duration(seconds: 5)
          : const Duration(seconds: 15),
      task: _load,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (_view == null) await _loadCache();
      _poller.start();
    });
  }

  @override
  void dispose() {
    _poller.stop();
    super.dispose();
  }

  Future<void> _loadCache() async {
    final snap = await _s.cache.bestShipment(widget.shipmentId);
    if (!mounted) return;
    if (snap == null) {
      if (_view == null) {
        setState(() => _error = 'No saved data for this parcel. Connect to load it.');
      }
      return;
    }
    setState(() {
      _view = ShipmentView.fromJson(snap.json);
      _cacheServerTime = snap.serverTime;
      _cacheAge = snap.age(DateTime.now());
      _live = false;
      _error = null;
    });
  }

  Future<void> _load() async {
    try {
      final v = await _s.driver.shipment(widget.shipmentId);
      await _s.cache.putShipment(v.raw);
      if (!mounted) return;
      final wasFast = _fastLabels.contains(_view?.driverLabel);
      setState(() {
        _view = v;
        _fetchedAt = DateTime.now();
        _live = true;
        _error = null;
      });
      if (wasFast != _fastLabels.contains(v.driverLabel)) _poller.reschedule();
    } on CoreApiException catch (e) {
      if (!mounted) rethrow;
      if (e.isNetwork || e.isServerError) {
        await _loadCache();
      } else {
        setState(() => _error = DriverCopy.forError(e));
      }
      rethrow;
    }
  }

  /// Applies a server snapshot returned with a command result.
  void _applyShipment(dynamic json) {
    if (json is! Map) return;
    final v = ShipmentView.fromJson(json.cast<String, dynamic>());
    _s.cache.putShipment(v.raw);
    setState(() {
      _view = v;
      _fetchedAt = DateTime.now();
      _live = true;
    });
  }

  // ─── actions ───

  Future<void> _custody(String action, {String? counterpartyUserId, String? reasonCode}) async {
    final v = _view!;
    final type = ActionGate.custodyType[action]!;
    if (v.tripId == null) {
      showCopy(context, 'This parcel has no trip on record. Refresh and try again.');
      return;
    }
    setState(() => _busy = true);
    try {
      final out = await context.read<SyncEngine>().submit(DriverCommands.custody(
            shipmentId: v.id,
            tripId: v.tripId!,
            type: type,
            deviceTime: DateTime.now(),
            dcn: v.dcn,
            stopId: action == 'ARRIVE' ? v.destination?.id : null,
            counterpartyUserId: counterpartyUserId,
            reasonCode: reasonCode,
          ));
      if (!mounted) return;
      if (out.synced) {
        final result = out.response?.map['result'];
        showCopy(
            context,
            result == 'DUPLICATE_IGNORED'
                ? 'Already recorded.'
                : '${DriverCommands.custodyTitles[type]} — recorded.');
        _applyShipment(out.response?.map['shipment']);
      } else if (out.rejected) {
        showCopy(context, out.item.lastErrorMessage ?? DriverCopy.rejectedByServer,
            correlationId: out.error?.correlationId);
        _poller.refreshNow();
      } else {
        showCopy(context, 'Saved on this phone. It will sync when you are back online.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _transitHandoff() async {
    final ctrl = TextEditingController();
    final id = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hand over to colleague'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Enter the Dropzy user ID of the colleague on this trip who takes the parcel.',
              style: TextStyle(color: DropzyColors.inkSoft)),
          const SizedBox(height: 12),
          TextField(controller: ctrl, decoration: const InputDecoration(hintText: 'Colleague user ID')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Hand over')),
        ],
      ),
    );
    if (id == null || id.isEmpty) return;
    await _custody('TRANSIT_HANDOFF', counterpartyUserId: id);
  }

  Future<void> _warehouseHandoff() async {
    final v = _view!;
    final noShow = !v.warehouseRequired && v.activeHolds.isEmpty && v.state != 'RETURN_IN_PROGRESS';
    final ok = await confirmDialog(context,
        title: 'Hand over to warehouse',
        body: noShow
            ? 'The receiver did not come. Hand parcel ${v.dcn ?? ''} to the warehouse?'
            : 'Hand parcel ${v.dcn ?? ''} to the warehouse staff?',
        confirm: 'Hand over');
    if (!ok) return;
    await _custody('WAREHOUSE_HANDOFF', reasonCode: noShow ? 'RECEIVER_NO_SHOW' : null);
  }

  Future<void> _push(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    if (mounted) _poller.refreshNow();
  }

  void _onAction(String action) {
    final v = _view!;
    switch (action) {
      case 'ORIGIN_CHECK':
      case 'ACCEPT':
      case 'LOAD':
      case 'ARRIVE':
        _custody(action);
      case 'TRANSIT_HANDOFF':
        _transitHandoff();
      case 'WAREHOUSE_HANDOFF':
        _warehouseHandoff();
      case 'RECORD_WEIGHT':
        _push(VerifyWeightScreen(shipment: v));
      case 'REPORT_WEIGHT_EXCEPTION':
        _push(WeighingProblemScreen(shipment: v));
      case 'REJECT':
        _push(RejectParcelScreen(shipment: v));
      case 'DELIVER':
        _push(DeliverScreen(shipmentId: v.id));
      case 'PLACE_HOLD':
        showReportIssueSheet(context, v).then((placed) {
          if (placed == true) _poller.refreshNow();
        });
    }
  }

  // ─── build ───

  @override
  Widget build(BuildContext context) {
    final offline = context.watch<ConnectivityMonitor>().offline;
    final sync = context.watch<SyncEngine>();
    final v = _view;
    final live = _live && !offline;
    return Scaffold(
      appBar: AppBar(
        title: Text(v?.dcn ?? widget.dcn ?? 'Parcel', overflow: TextOverflow.ellipsis),
        actions: const [SyncStatusButton()],
      ),
      body: v == null
          ? (_error != null
              ? EmptyView(icon: Icons.inventory_2_outlined, title: _error!, onRetry: _poller.refreshNow)
              : const LoadingView(message: 'Loading parcel...'))
          : RefreshIndicator(
              color: DropzyColors.primary,
              onRefresh: () => _poller.refreshNow(),
              child: _content(v, live, sync),
            ),
    );
  }

  Widget _content(ShipmentView v, bool live, SyncEngine sync) {
    final now = DateTime.now();
    final age = live ? now.difference(_fetchedAt ?? now) : _cacheAge;
    final syncedAt = live ? v.serverTime : (_cacheServerTime ?? v.serverTime);
    final s = v.surcharge;
    final label = PaymentLabels.render(
      code: v.driverLabel,
      serverText: s?.driverLabelText,
      serverSubtext: s?.driverLabelSubtext,
      waived: s?.waived ?? false,
      amountDisplay: s?.amountDueDisplay ?? ((s?.amountDuePaise ?? 0) > 0 ? Fmt.inr(s!.amountDuePaise) : null),
      warehouseName: v.warehouseName,
      age: age,
      syncedAt: syncedAt,
      cached: !live,
    );
    final open = sync.openFor(shipmentId: v.id);
    final rejected = sync.rejectedFor(v.id);
    final measurementQueued = open.any((i) => i.kind == OutboxKind.measurement);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        if (!live && syncedAt != null) ...[
          NoticeBanner.offline(DriverCopy.offlineManifest(syncedAt)),
          const SizedBox(height: 12),
        ],
        if (_error != null) ...[
          NoticeBanner(text: _error!, icon: Icons.error_outline, color: DropzyColors.danger),
          const SizedBox(height: 12),
        ],
        _declaredCard(v),
        const SizedBox(height: 12),
        if (v.warehouseRequired) ...[
          NoticeBanner(
            text: DriverCopy.doNotHandOver(v.warehouseName),
            detail: DriverCopy.warehouseReason(v.warehouseRequiredReason),
            icon: Icons.warehouse,
            color: DropzyColors.danger,
            bold: true,
          ),
          const SizedBox(height: 12),
        ],
        if (measurementQueued) ...[
          const NoticeBanner(text: DriverCopy.weightNotSynced, icon: Icons.cloud_off, color: kOrange, bold: true),
          const SizedBox(height: 12),
        ],
        _statusCard(v, label),
        const SizedBox(height: 12),
        if (v.activeHolds.isNotEmpty) ...[
          _holdsCard(v),
          const SizedBox(height: 12),
        ],
        if (open.isNotEmpty || rejected.isNotEmpty) ...[
          _recordsCard(open, rejected),
          const SizedBox(height: 12),
        ],
        _actionsCard(v, live, age, label, open),
      ],
    );
  }

  Widget _declaredCard(ShipmentView v) {
    final d = v.dimensions;
    final dims = (d != null && d.every((x) => x != null)) ? '${d[0]} × ${d[1]} × ${d[2]} cm' : null;
    final sender = v.sender;
    return SoftCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(v.declaredWeightDisplay ?? (v.declaredWeightGrams == null ? '—' : Fmt.kg(v.declaredWeightGrams!)),
              style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w900, color: DropzyColors.ink, height: 1)),
          const SizedBox(height: 6),
          const Text('Declared by customer',
              style: TextStyle(color: DropzyColors.inkSoft, fontWeight: FontWeight.w600)),
          const SizedBox(height: 14),
          const Divider(),
          const SizedBox(height: 8),
          if (dims != null) KeyValueRow('Dimensions', dims),
          if (v.category != null) KeyValueRow('Category', v.category!),
          if (v.itemDescription != null && v.itemDescription!.isNotEmpty)
            KeyValueRow('Contents', v.itemDescription!),
          KeyValueRow('Destination', v.destination?.display ?? '—'),
          if (sender != null)
            KeyValueRow('Sender', [sender.name ?? '—', if (sender.phone != null) sender.phone!].join(' · ')),
          if (v.baseFareStatus != null) KeyValueRow('Base fare', _baseFare(v.baseFareStatus!)),
          if (v.latestMeasurement?.actualWeightGrams != null)
            KeyValueRow('Measured', Fmt.kg(v.latestMeasurement!.actualWeightGrams!)),
        ],
      ),
    );
  }

  static String _baseFare(String status) => switch (status) {
        'PAID' => 'Paid',
        'OPEN' => 'Not paid',
        'WAIVED' => 'Waived',
        'VOID' => 'Cancelled',
        _ => status,
      };

  Widget _statusCard(ShipmentView v, PaymentLabelView label) {
    final s = v.surcharge;
    final q = s?.currentQuote;
    final deadline = s?.paymentDeadline ?? v.cutoffAt;
    final serverNow = DateTime.now().add(_skew(v));
    final showDeadline = deadline != null &&
        (label.code == 'AWAITING_PAYMENT' || label.code == 'PAYMENT_PENDING_VERIFICATION');
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardTitle('Status', trailing: StateChip(state: v.state, label: v.stateLabel, dense: true)),
          const SizedBox(height: 14),
          const Text('Extra weight charge',
              style: TextStyle(color: DropzyColors.inkSoft, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          PaymentLabelChip(label),
          if ((s?.amountDuePaise ?? 0) > 0 && !label.unknown) ...[
            const SizedBox(height: 10),
            KeyValueRow('Amount due', s!.amountDueDisplay ?? Fmt.inr(s.amountDuePaise), bold: true),
          ],
          if (showDeadline) ...[
            const SizedBox(height: 6),
            Text(
              (s?.deadlinePassed ?? false) || !deadline.isAfter(serverNow)
                  ? 'Payment deadline passed'
                  : DriverCopy.payBy(deadline, deadline.difference(serverNow)),
              style: const TextStyle(color: DropzyColors.warning, fontWeight: FontWeight.w700),
            ),
          ],
          if (s?.latestIntent != null) ...[
            const SizedBox(height: 6),
            Text('Latest payment attempt: ${DriverCopy.intentStatusText(s!.latestIntent!.status)}',
                style: const TextStyle(color: DropzyColors.inkSoft)),
          ],
          if (label.code == 'PAID' && !label.unknown) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: DropzyColors.success.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(children: [
                const Icon(Icons.check_circle, color: DropzyColors.success),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                      (s?.waived ?? false) ? DriverCopy.waivedPanel : DriverCopy.paidPanel,
                      style: const TextStyle(fontWeight: FontWeight.w800, color: DropzyColors.success)),
                ),
              ]),
            ),
          ],
          if (q?.breakdown != null) ...[
            const SizedBox(height: 14),
            const Divider(),
            const SizedBox(height: 10),
            const Text('Extra weight charge', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            BreakdownTable(
              declared: q!.breakdown!.display['declared'] ?? '—',
              actual: q.breakdown!.display['actual'] ?? '—',
              rawDifference: q.breakdown!.display['rawDifference'] ?? '—',
              toleranceGrams: q.breakdown!.toleranceGrams,
              billableDifference: q.breakdown!.display['billableDifference'],
              breakdown: q.breakdown,
              taxRateBps: q.taxRateBps,
              tariffVersion: q.tariffVersion ?? q.breakdown!.tariffVersion,
              quoteVersion: q.version,
            ),
          ],
        ],
      ),
    );
  }

  /// Server clock offset from the snapshot (for deadline countdowns).
  Duration _skew(ShipmentView v) {
    final st = v.serverTime;
    final at = _live ? _fetchedAt : null;
    if (st == null || at == null) return Duration.zero;
    return st.difference(at);
  }

  Widget _holdsCard(ShipmentView v) {
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CardTitle('Holds'),
          const SizedBox(height: 8),
          for (final h in v.activeHolds)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(holdIcon(h.type), color: DropzyColors.danger, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${DriverCopy.holdLabel(h.type)} hold',
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                    if ((h.reasonText ?? h.customerMessage) != null)
                      Text(h.reasonText ?? h.customerMessage!,
                          style: const TextStyle(color: DropzyColors.inkSoft)),
                    if (h.placedAt != null)
                      Text('Since ${Fmt.dateTime(h.placedAt!)}',
                          style: const TextStyle(color: DropzyColors.inkSoft, fontSize: 12)),
                  ]),
                ),
              ]),
            ),
        ],
      ),
    );
  }

  Widget _recordsCard(List<OutboxItem> open, List<OutboxItem> rejected) {
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CardTitle('Records on this phone'),
          const SizedBox(height: 8),
          for (final i in open)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                Expanded(child: Text(i.title ?? i.kind)),
                const UnsyncedChip(),
              ]),
            ),
          for (final i in rejected)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [Expanded(child: Text(i.title ?? i.kind)), const RejectedChip()]),
                const SizedBox(height: 4),
                Text(i.lastErrorMessage ?? '', style: const TextStyle(color: DropzyColors.inkSoft)),
              ]),
            ),
        ],
      ),
    );
  }

  Widget _actionsCard(ShipmentView v, bool live, Duration age, PaymentLabelView label, List<OutboxItem> open) {
    final buttons = <Widget>[];
    for (final a in DriverCopy.actionOrder) {
      final st = ActionGate.evaluate(
          action: a, shipment: v, live: live, age: age, label: label, openItems: open);
      if (!st.visible) continue;
      final text = DriverCopy.actionLabels[a]!;
      final danger = a == 'REJECT' || a == 'PLACE_HOLD';
      buttons.add(Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          danger
              ? OutlinedButton(
                  onPressed: (st.enabled && !_busy) ? () => _onAction(a) : null,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    foregroundColor: DropzyColors.danger,
                    side: BorderSide(
                        color: st.enabled ? DropzyColors.danger : DropzyColors.line),
                  ),
                  child: Text(text),
                )
              : ElevatedButton(
                  onPressed: (st.enabled && !_busy) ? () => _onAction(a) : null,
                  child: Text(text),
                ),
          if (st.message != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(st.message!, style: const TextStyle(color: DropzyColors.warning, height: 1.35)),
            ),
          if (st.willQueue)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text('Offline: this will be saved on the phone and synced later.',
                  style: TextStyle(color: kOrange)),
            ),
        ]),
      ));
    }
    if (buttons.isEmpty) {
      return const SoftCard(
        child: Text('No actions available for this parcel right now.',
            style: TextStyle(color: DropzyColors.inkSoft)),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Padding(
        padding: EdgeInsets.only(bottom: 10, left: 4),
        child: Text('Actions', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
      ),
      ...buttons,
    ]);
  }
}
