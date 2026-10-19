import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core_api/api_client.dart';
import '../../core_api/api_error.dart';
import '../../core_api/copy.dart';
import '../../core_api/core_services.dart';
import '../../core_api/formatting.dart';
import '../../core_api/models.dart';
import '../../core_api/poller.dart';
import '../../widgets/common.dart';
import 'parcel_detail_screen.dart';
import 'widgets.dart';

/// D13 — Notifications (`GET /me/notifications`, read / read-all; 30 s).
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late final Poller _poller;
  List<AppNotification>? _items;
  String? _error;

  CoreServices get _s => context.read<CoreServices>();

  @override
  void initState() {
    super.initState();
    _poller = Poller(interval: () => const Duration(seconds: 30), task: _load);
    WidgetsBinding.instance.addPostFrameCallback((_) => _poller.start());
  }

  @override
  void dispose() {
    _poller.stop();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final items = await _s.driver.notifications();
      if (mounted) {
        setState(() {
          _items = items;
          _error = null;
        });
      }
    } on CoreApiException catch (e) {
      if (mounted) setState(() => _error = DriverCopy.forError(e));
      rethrow;
    }
  }

  Future<void> _open(AppNotification n) async {
    if (n.unread) {
      try {
        await _s.driver.markRead(n.id, idempotencyKey: CoreApiClient.newIdempotencyKey());
        if (mounted) {
          setState(() => _items = _items?.map((x) => x.id == n.id ? x.markRead(DateTime.now()) : x).toList());
        }
      } on CoreApiException {/* stays unread; next poll shows truth */}
    }
    final id = n.targetShipmentId;
    if (id == null || !mounted) return;
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => ParcelDetailScreen(shipmentId: id)));
  }

  Future<void> _readAll() async {
    try {
      await _s.driver.markAllRead(idempotencyKey: CoreApiClient.newIdempotencyKey());
      await _poller.refreshNow();
    } on CoreApiException catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (items != null && items.any((n) => n.unread))
            TextButton(onPressed: _readAll, child: const Text('Mark all read')),
        ],
      ),
      body: RefreshIndicator(
        color: DropzyColors.primary,
        onRefresh: () => _poller.refreshNow(),
        child: items == null
            ? ListView(children: [
                const SizedBox(height: 80),
                if (_error != null)
                  EmptyView(icon: Icons.error_outline, title: _error!, onRetry: _poller.refreshNow)
                else
                  const LoadingView(message: 'Loading notifications...'),
              ])
            : items.isEmpty
                ? ListView(children: const [
                    SizedBox(height: 80),
                    EmptyView(icon: Icons.notifications_none_rounded, title: 'No notifications yet'),
                  ])
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                    itemCount: items.length,
                    separatorBuilder: (context, index) => const SizedBox(height: 10),
                    itemBuilder: (_, i) {
                      final n = items[i];
                      return SoftCard(
                        onTap: () => _open(n),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Icon(n.unread ? Icons.circle : Icons.circle_outlined,
                              size: 12, color: n.unread ? DropzyColors.primary : DropzyColors.line),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(n.title,
                                  style: TextStyle(
                                      fontWeight: n.unread ? FontWeight.w800 : FontWeight.w600)),
                              const SizedBox(height: 4),
                              Text(n.body, style: const TextStyle(color: DropzyColors.inkSoft, height: 1.35)),
                              if (n.createdAt != null) ...[
                                const SizedBox(height: 6),
                                Text(Fmt.dateTime(n.createdAt!),
                                    style: const TextStyle(color: DropzyColors.inkSoft, fontSize: 12)),
                              ],
                            ]),
                          ),
                          if (n.targetShipmentId != null)
                            const Icon(Icons.chevron_right, color: DropzyColors.inkSoft),
                        ]),
                      );
                    },
                  ),
      ),
    );
  }
}
