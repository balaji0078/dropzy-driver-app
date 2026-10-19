import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core_api/api_error.dart';
import '../../core_api/connectivity.dart';
import '../../core_api/copy.dart';
import '../../core_api/core_services.dart';
import '../../core_api/formatting.dart';
import '../../core_api/local/sync_engine.dart';
import '../../core_api/models.dart';
import '../../core_api/poller.dart';
import '../../widgets/common.dart';
import '../../widgets/scenery.dart';
import 'manifest_screen.dart';
import 'notifications_screen.dart';
import 'scan_screen.dart';
import 'sync_queue_screen.dart';
import 'widgets.dart';

Pill tripStatusPill(String status, {bool dense = true}) {
  final (IconData icon, String text, Color color) = switch (status) {
    'SCHEDULED' => (Icons.schedule, 'Scheduled', DropzyColors.info),
    'BOARDING' => (Icons.login, 'Boarding', DropzyColors.warning),
    'DEPARTED' => (Icons.directions_bus, 'Departed', DropzyColors.primary),
    'ARRIVED' => (Icons.place, 'Arrived', DropzyColors.success),
    'COMPLETED' => (Icons.done_all, 'Completed', DropzyColors.success),
    'CANCELLED' => (Icons.cancel_outlined, 'Cancelled', DropzyColors.danger),
    _ => (Icons.info_outline, status, kNeutral),
  };
  return Pill(icon: icon, text: text, color: color, dense: dense);
}

/// D2 — My trips (`GET /driver/trips`, 60 s).
class TripsScreen extends StatefulWidget {
  const TripsScreen({super.key});
  @override
  State<TripsScreen> createState() => _TripsScreenState();
}

class _TripsScreenState extends State<TripsScreen> {
  late final Poller _poller;
  late final Poller _unreadPoller;
  List<DriverTrip>? _trips;
  DateTime? _cachedAt;
  bool _fromCache = false;
  String? _error;
  int _unread = 0;

  CoreServices get _s => context.read<CoreServices>();

  @override
  void initState() {
    super.initState();
    _poller = Poller(interval: () => const Duration(seconds: 60), task: _load);
    _unreadPoller = Poller(interval: () => const Duration(seconds: 30), task: _loadUnread);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _poller.start();
      _unreadPoller.start();
    });
  }

  @override
  void dispose() {
    _poller.stop();
    _unreadPoller.stop();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final trips = await _s.driver.trips();
      if (!mounted) return;
      setState(() {
        _trips = trips;
        _fromCache = false;
        _error = null;
      });
    } on CoreApiException catch (e) {
      if (e.isNetwork || e.isServerError) await _loadFromCache();
      if (mounted && !_fromCache) setState(() => _error = DriverCopy.forError(e));
      rethrow;
    }
  }

  /// Offline: trips of the cached manifests (≤ 12 h).
  Future<void> _loadFromCache() async {
    final now = DateTime.now();
    final snaps = (await _s.cache.allManifests()).where((m) => !m.expired(now)).toList();
    if (!mounted) return;
    if (snaps.isEmpty) {
      setState(() => _fromCache = false);
      return;
    }
    snaps.sort((a, b) => a.serverTime.compareTo(b.serverTime));
    setState(() {
      _trips = snaps.map((m) => Manifest.fromJson(m.json).trip).toList();
      _cachedAt = snaps.first.serverTime;
      _fromCache = true;
      _error = null;
    });
  }

  Future<void> _loadUnread() async {
    final n = await _s.driver.unreadCount();
    if (mounted) setState(() => _unread = n);
  }

  Future<void> _logout() async {
    final sync = context.read<SyncEngine>();
    final session = context.read<CoreSession>();
    final open = sync.openCount;
    if (open > 0) {
      final ok = await confirmDialog(context,
          title: 'Unsynced records',
          body: 'You have $open records that are not synced yet. They will be deleted from this '
              'phone if you log out now.',
          confirm: 'Delete and log out',
          danger: true);
      if (ok) await session.logout(discardUnsynced: true);
      return;
    }
    final ok = await confirmDialog(context, title: 'Sign out?', body: 'You can sign in again with your phone number.', confirm: 'Sign out');
    if (ok) await session.logout();
  }

  @override
  Widget build(BuildContext context) {
    final name = context.watch<CoreSession>().me?.firstName ?? 'Driver';
    final offline = context.watch<ConnectivityMonitor>().offline;
    final sync = context.watch<SyncEngine>();
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: DropzyColors.primary,
        foregroundColor: Colors.white,
        onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ScanScreen())),
        icon: const Icon(Icons.qr_code_scanner),
        label: const Text('Scan parcel'),
      ),
      body: RefreshIndicator(
        color: DropzyColors.primary,
        onRefresh: () => _poller.refreshNow(),
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            DropzyHero(
              title: 'Hi, $name',
              subtitle: 'Your trips',
              overlay: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Notifications',
                    onPressed: () async {
                      await Navigator.of(context)
                          .push(MaterialPageRoute(builder: (_) => const NotificationsScreen()));
                      _unreadPoller.refreshNow();
                    },
                    icon: Badge(
                      isLabelVisible: _unread > 0,
                      label: Text('$_unread'),
                      child: const Icon(Icons.notifications_none_rounded, color: Colors.white),
                    ),
                  ),
                  const SyncStatusButton(color: Colors.white),
                  IconButton(
                    onPressed: _logout,
                    icon: const Icon(Icons.logout_rounded, color: Colors.white),
                    tooltip: 'Sign out',
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 100),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (offline || _fromCache) ...[
                    NoticeBanner.offline(_cachedAt == null
                        ? 'Offline — connect to load your trips.'
                        : DriverCopy.offlineManifest(_cachedAt!)),
                    const SizedBox(height: 12),
                  ],
                  if (sync.awaitingConfirmation != null) ...[
                    InkWell(
                      onTap: () => Navigator.of(context)
                          .push(MaterialPageRoute(builder: (_) => const SyncQueueScreen())),
                      child: NoticeBanner(
                        text: DriverCopy.sendOldRecord(sync.awaitingConfirmation!.createdAtDevice),
                        detail: 'Tap to review.',
                        icon: Icons.history,
                        color: DropzyColors.warning,
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (sync.openCount > 0) ...[
                    Pill(
                        icon: Icons.cloud_off,
                        text: DriverCopy.unsyncedCount(sync.openCount),
                        color: kOrange),
                    const SizedBox(height: 12),
                  ],
                  const Text('My trips', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 12),
                  ..._body(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _body() {
    if (_trips == null && _error == null) {
      return const [Padding(padding: EdgeInsets.only(top: 40), child: LoadingView(message: 'Loading your trips...'))];
    }
    if (_trips == null || _trips!.isEmpty) {
      return [
        EmptyView(
          icon: Icons.directions_bus_outlined,
          title: _error ?? 'No trips assigned',
          subtitle: _error == null ? 'Trips assigned to you for today and tomorrow appear here.' : null,
          onRetry: () => _poller.refreshNow(),
        ),
      ];
    }
    return [
      for (final t in _trips!) ...[
        _TripCard(trip: t, onTap: () => _open(t)),
        const SizedBox(height: 12),
      ],
    ];
  }

  void _open(DriverTrip t) {
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => ManifestScreen(tripId: t.tripId, initialTrip: t)))
        .then((_) => _poller.refreshNow());
  }
}

class _TripCard extends StatelessWidget {
  const _TripCard({required this.trip, required this.onTap});
  final DriverTrip trip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = trip;
    return SoftCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(t.routeName ?? 'Trip',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ),
              tripStatusPill(t.status),
            ],
          ),
          const SizedBox(height: 8),
          Row(children: [
            const Icon(Icons.schedule, size: 16, color: DropzyColors.inkSoft),
            const SizedBox(width: 6),
            Text(t.departureAt == null ? 'Departure time not set' : 'Departs ${Fmt.dateTime(t.departureAt!)}',
                style: const TextStyle(color: DropzyColors.inkSoft)),
            if (t.delayMinutes > 0) ...[
              const SizedBox(width: 8),
              Text('+${t.delayMinutes} min', style: const TextStyle(color: DropzyColors.warning)),
            ],
          ]),
          const SizedBox(height: 4),
          Row(children: [
            const Icon(Icons.directions_bus_outlined, size: 16, color: DropzyColors.inkSoft),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                  [t.vehicleReg ?? 'Vehicle not set', if (t.operatorName != null) t.operatorName!].join(' · '),
                  style: const TextStyle(color: DropzyColors.inkSoft)),
            ),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 6, children: [
            Pill(
                icon: Icons.inventory_2_outlined,
                text: '${t.shipmentCount} parcels',
                color: DropzyColors.info,
                dense: true),
            if (t.unpaidSurchargeCount > 0)
              Pill(
                  icon: Icons.hourglass_empty,
                  text: '${t.unpaidSurchargeCount} awaiting payment',
                  color: DropzyColors.warning,
                  dense: true),
            if (t.assignmentRole == 'ATTENDANT')
              const Pill(icon: Icons.person_outline, text: 'Attendant', color: kNeutral, dense: true),
          ]),
        ],
      ),
    );
  }
}
