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
import '../../core_api/local/cache_store.dart';
import '../../core_api/local/outbox_store.dart';
import '../../core_api/local/sync_engine.dart';
import '../../core_api/models.dart';
import '../../core_api/poller.dart';
import '../../widgets/common.dart';
import 'parcel_detail_screen.dart';
import 'scan_screen.dart';
import 'trips_screen.dart';
import 'widgets.dart';

/// D3 — Manifest (`GET /driver/trips/{tripId}/manifest`, 15 s, SQLite cache).
class ManifestScreen extends StatefulWidget {
  const ManifestScreen({super.key, required this.tripId, this.initialTrip});
  final String tripId;
  final DriverTrip? initialTrip;

  @override
  State<ManifestScreen> createState() => _ManifestScreenState();
}

class _ManifestScreenState extends State<ManifestScreen> {
  late final Poller _poller;
  Manifest? _manifest;
  CachedSnapshot? _snap;
  bool _live = false;
  bool _tooOld = false;
  bool _busy = false;
  String? _error;
  String _filter = ManifestLogic.filters.first;

  CoreServices get _s => context.read<CoreServices>();

  @override
  void initState() {
    super.initState();
    _poller = Poller(interval: () => const Duration(seconds: 15), task: _load);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _loadCache();
      _poller.start();
    });
  }

  @override
  void dispose() {
    _poller.stop();
    super.dispose();
  }

  Future<void> _loadCache() async {
    final snap = await _s.cache.manifest(widget.tripId);
    if (!mounted || snap == null) return;
    final expired = snap.expired(DateTime.now());
    setState(() {
      _snap = snap;
      _tooOld = expired;
      if (!expired && !_live) _manifest = Manifest.fromJson(snap.json);
    });
  }

  Future<void> _load() async {
    try {
      final m = await _s.driver.manifest(widget.tripId);
      await _s.cache.putManifest(widget.tripId, m.raw, m.serverTime);
      final snap = await _s.cache.manifest(widget.tripId);
      if (!mounted) return;
      setState(() {
        _manifest = m;
        _snap = snap;
        _live = true;
        _tooOld = false;
        _error = null;
      });
    } on CoreApiException catch (e) {
      if (!mounted) rethrow;
      if (e.isNetwork || e.isServerError) {
        setState(() => _live = false);
        await _loadCache();
      } else {
        setState(() => _error = DriverCopy.forError(e));
      }
      rethrow;
    }
  }

  Future<void> _tripEvent(String type) async {
    final m = _manifest;
    if (m == null || _busy) return;
    final sync = context.read<SyncEngine>();
    if (type == 'DEPARTED') {
      final n = ManifestLogic.notLoadedCount(m.items, sync.openFor());
      final ok = await confirmDialog(context,
          title: 'Depart',
          body: n > 0 ? DriverCopy.departConfirm(n) : 'Depart now? All parcels on this trip are loaded.',
          confirm: 'Depart');
      if (!ok) return;
    } else if (type == 'ARRIVED_FINAL') {
      final ok = await confirmDialog(context,
          title: 'Arrived at final stop', body: 'Record arrival at the final stop of this trip?', confirm: 'Confirm');
      if (!ok) return;
    }
    setState(() => _busy = true);
    try {
      final out = await sync.submit(DriverCommands.tripEvent(
          tripId: widget.tripId, type: type, deviceTime: DateTime.now(), routeName: m.trip.routeName));
      if (!mounted) return;
      if (out.synced) {
        showCopy(context, '${DriverCommands.tripEventTitles[type]} recorded.');
        _poller.refreshNow();
      } else if (out.rejected) {
        showCopy(context, out.item.lastErrorMessage ?? 'Rejected by server.',
            correlationId: out.error?.correlationId);
        _poller.refreshNow();
      } else {
        showCopy(context, 'Saved on this phone. It will sync when you are back online.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final offline = context.watch<ConnectivityMonitor>().offline;
    final sync = context.watch<SyncEngine>();
    final m = _manifest;
    final trip = m?.trip ?? widget.initialTrip;
    final serverTime = _snap?.serverTime ?? m?.serverTime;
    final tripOpen = sync.openFor(tripId: widget.tripId);
    final showCached = !_live || offline;

    return Scaffold(
      appBar: AppBar(
        title: Text(trip?.routeName ?? 'Manifest', overflow: TextOverflow.ellipsis),
        actions: const [SyncStatusButton()],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: DropzyColors.primary,
        foregroundColor: Colors.white,
        onPressed: () => Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => ScanScreen(tripId: widget.tripId)))
            .then((_) => _poller.refreshNow()),
        icon: const Icon(Icons.qr_code_scanner),
        label: const Text('Scan'),
      ),
      body: RefreshIndicator(
        color: DropzyColors.primary,
        onRefresh: () => _poller.refreshNow(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
          children: [
            if (_tooOld && !_live)
              const Padding(
                padding: EdgeInsets.only(top: 40),
                child: EmptyView(icon: Icons.cloud_off, title: DriverCopy.manifestTooOld),
              )
            else ...[
              if (showCached && serverTime != null) ...[
                NoticeBanner.offline(DriverCopy.offlineManifest(serverTime)),
                const SizedBox(height: 12),
              ],
              if (trip != null) _header(trip, serverTime, tripOpen.length + _openShipmentCount(sync, m)),
              const SizedBox(height: 12),
              if (m != null) ..._tripActions(m.trip, sync),
              if (_error != null) ...[
                NoticeBanner(text: _error!, icon: Icons.error_outline, color: DropzyColors.danger),
                const SizedBox(height: 12),
              ],
              if (m == null && _error == null)
                const Padding(padding: EdgeInsets.only(top: 40), child: LoadingView(message: 'Loading manifest...'))
              else if (m != null) ...[
                _filters(m),
                const SizedBox(height: 12),
                ..._rows(m, sync, showCached),
              ],
            ],
          ],
        ),
      ),
    );
  }

  int _openShipmentCount(SyncEngine sync, Manifest? m) {
    if (m == null) return 0;
    final ids = m.items.map((i) => i.shipmentId).toSet();
    return sync.items.where((i) => i.isOpen && i.shipmentId != null && ids.contains(i.shipmentId)).length;
  }

  Widget _header(DriverTrip t, DateTime? serverTime, int unsynced) {
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text(t.departureAt == null ? 'Trip' : 'Departs ${Fmt.dateTime(t.departureAt!)}',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
            ),
            tripStatusPill(t.status),
          ]),
          const SizedBox(height: 6),
          Text([t.vehicleReg ?? 'Vehicle not set', '${_manifest?.items.length ?? t.shipmentCount} parcels'].join(' · '),
              style: const TextStyle(color: DropzyColors.inkSoft)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 6, children: [
            if (serverTime != null)
              Pill(icon: Icons.sync, text: DriverCopy.lastSynced(serverTime), color: DropzyColors.info, dense: true),
            if (unsynced > 0)
              Pill(icon: Icons.cloud_off, text: DriverCopy.unsyncedCount(unsynced), color: kOrange, dense: true),
          ]),
        ],
      ),
    );
  }

  List<Widget> _tripActions(DriverTrip t, SyncEngine sync) {
    final events = ManifestLogic.tripEvents(t.status);
    if (events.isEmpty) return const [];
    final queued = sync.openFor(tripId: widget.tripId).map((i) => i.kind).toSet();
    final buttons = <Widget>[];
    for (final e in events) {
      final isQueued = queued.contains(OutboxKind.trip(e));
      final label = switch (e) {
        'BOARDING_STARTED' => 'Start boarding',
        'DEPARTED' => 'Depart',
        _ => 'Arrived at final stop',
      };
      final primary = e != 'BOARDING_STARTED';
      buttons.add(Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          primary
              ? ElevatedButton.icon(
                  onPressed: (_busy || isQueued) ? null : () => _tripEvent(e),
                  icon: Icon(e == 'DEPARTED' ? Icons.directions_bus : Icons.flag_outlined),
                  label: Text(label))
              : OutlinedButton.icon(
                  onPressed: (_busy || isQueued) ? null : () => _tripEvent(e),
                  icon: const Icon(Icons.login),
                  label: Text(label),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    foregroundColor: DropzyColors.primary,
                    side: const BorderSide(color: DropzyColors.primary),
                  )),
          if (isQueued)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(DriverCopy.alreadyQueued, style: TextStyle(color: kOrange)),
            ),
        ]),
      ));
    }
    return [...buttons, const SizedBox(height: 4)];
  }

  Widget _filters(Manifest m) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        for (final f in ManifestLogic.filters)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text('$f (${m.items.where((i) => ManifestLogic.matches(f, i)).length})'),
              selected: _filter == f,
              onSelected: (_) => setState(() => _filter = f),
              selectedColor: DropzyColors.primaryTint,
              labelStyle: TextStyle(
                  color: _filter == f ? DropzyColors.primary : DropzyColors.ink, fontWeight: FontWeight.w700),
              side: const BorderSide(color: DropzyColors.line),
              backgroundColor: DropzyColors.surface,
            ),
          ),
      ]),
    );
  }

  List<Widget> _rows(Manifest m, SyncEngine sync, bool cached) {
    final items = m.items.where((i) => ManifestLogic.matches(_filter, i)).toList();
    if (items.isEmpty) {
      return const [
        Padding(
          padding: EdgeInsets.only(top: 30),
          child: EmptyView(icon: Icons.inbox_rounded, title: 'No parcels in this view'),
        ),
      ];
    }
    final age = _snap?.age(DateTime.now()) ?? Duration.zero;
    return [
      for (final i in items) ...[
        _ManifestRow(
          item: i,
          label: PaymentLabels.render(
            code: i.driverLabel,
            serverText: i.driverLabelText,
            amountDisplay: i.amountDuePaise > 0 ? Fmt.inr(i.amountDuePaise) : null,
            age: age,
            syncedAt: _snap?.serverTime ?? m.serverTime,
            cached: cached,
          ),
          unsynced: sync.openFor(shipmentId: i.shipmentId).isNotEmpty,
          rejected: sync.rejectedFor(i.shipmentId).isNotEmpty,
          onTap: () => Navigator.of(context)
              .push(MaterialPageRoute(
                  builder: (_) => ParcelDetailScreen(shipmentId: i.shipmentId, dcn: i.dcn)))
              .then((_) => _poller.refreshNow()),
        ),
        const SizedBox(height: 10),
      ],
    ];
  }
}

class _ManifestRow extends StatelessWidget {
  const _ManifestRow({
    required this.item,
    required this.label,
    required this.unsynced,
    required this.rejected,
    required this.onTap,
  });

  final ManifestItem item;
  final PaymentLabelView label;
  final bool unsynced;
  final bool rejected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final i = item;
    return SoftCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(i.dcn, style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 0.3)),
                    const SizedBox(height: 3),
                    Text('To ${i.destination?.display ?? '—'}',
                        style: const TextStyle(color: DropzyColors.inkSoft)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(i.declaredWeightDisplay ?? (i.declaredWeightGrams == null ? '—' : Fmt.kg(i.declaredWeightGrams!)),
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: DropzyColors.ink)),
                const Text('declared', style: TextStyle(color: DropzyColors.inkSoft, fontSize: 11.5)),
              ]),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            PaymentLabelChip(label, showHint: false, dense: true),
            StateChip(state: i.state, label: i.stateLabel, dense: true),
            if (i.warehouseRequired)
              const Pill(icon: Icons.warehouse, text: 'To warehouse', color: DropzyColors.danger, dense: true),
            for (final h in i.holdTypes)
              Pill(icon: holdIcon(h), text: '${DriverCopy.holdLabel(h)} hold', color: DropzyColors.danger, dense: true),
            if (unsynced) const UnsyncedChip(),
            if (rejected) const RejectedChip(),
          ]),
        ],
      ),
    );
  }
}
