import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core_api/connectivity.dart';
import '../../core_api/copy.dart';
import '../../core_api/formatting.dart';
import '../../core_api/local/outbox_store.dart';
import '../../core_api/local/sync_engine.dart';
import '../../widgets/common.dart';
import 'widgets.dart';

/// D12 — Sync queue (local outbox). The engine retries on connectivity change
/// and every 30 s while records are pending.
class SyncQueueScreen extends StatefulWidget {
  const SyncQueueScreen({super.key});
  @override
  State<SyncQueueScreen> createState() => _SyncQueueScreenState();
}

class _SyncQueueScreenState extends State<SyncQueueScreen> {
  bool _retrying = false;

  Future<void> _retry() async {
    setState(() => _retrying = true);
    try {
      await context.read<SyncEngine>().retryNow();
    } finally {
      if (mounted) setState(() => _retrying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sync = context.watch<SyncEngine>();
    final offline = context.watch<ConnectivityMonitor>().offline;
    final items = sync.items.reversed.toList(); // newest first for reading; sending order is FIFO
    final old = sync.awaitingConfirmation;
    return Scaffold(
      appBar: AppBar(title: const Text('Sync queue')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (offline) ...[
            NoticeBanner.offline('Offline — records will be sent in order when you are back online.'),
            const SizedBox(height: 12),
          ],
          if (old != null) ...[
            SoftCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(DriverCopy.sendOldRecord(old.createdAtDevice),
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                const SizedBox(height: 4),
                Text([old.title ?? old.kind, if (old.dcn != null) old.dcn!].join(' · '),
                    style: const TextStyle(color: DropzyColors.inkSoft)),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => sync.confirmOld(old.id, send: false),
                      child: const Text('Discard'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => sync.confirmOld(old.id, send: true),
                      child: const Text('Send'),
                    ),
                  ),
                ]),
              ]),
            ),
            const SizedBox(height: 12),
          ],
          ElevatedButton.icon(
            onPressed: (_retrying || sync.openCount == 0) ? null : _retry,
            icon: const Icon(Icons.sync),
            label: Text(sync.openCount == 0 ? 'Nothing waiting to sync' : 'Retry now'),
          ),
          const SizedBox(height: 16),
          if (items.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 30),
              child: EmptyView(
                  icon: Icons.cloud_done_outlined,
                  title: 'All records synced',
                  subtitle: 'Actions saved while offline appear here until the server confirms them.'),
            )
          else
            for (final i in items) ...[
              _QueueTile(item: i, onDismiss: () => sync.dismiss(i.id)),
              const SizedBox(height: 10),
            ],
        ],
      ),
    );
  }
}

class _QueueTile extends StatelessWidget {
  const _QueueTile({required this.item, required this.onDismiss});
  final OutboxItem item;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final i = item;
    final Widget chip = switch (i.status) {
      OutboxStatus.pending => const Pill(icon: Icons.cloud_off, text: DriverCopy.waitingToSync, color: kOrange, dense: true),
      OutboxStatus.sending => const Pill(icon: Icons.sync, text: DriverCopy.syncing, color: DropzyColors.info, dense: true),
      OutboxStatus.synced => Pill(
          icon: Icons.cloud_done,
          text: DriverCopy.syncedAt(i.syncedAt ?? DateTime.now()),
          color: DropzyColors.success,
          dense: true),
      OutboxStatus.rejected => const RejectedChip(),
    };
    return SoftCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text(i.title ?? i.kind, style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
            chip,
          ]),
          const SizedBox(height: 4),
          Text(
            [if (i.dcn != null) i.dcn!, 'Saved ${Fmt.dateTime(i.createdAtDevice)}'].join(' · '),
            style: const TextStyle(color: DropzyColors.inkSoft, fontSize: 12.5),
          ),
          if (i.status == OutboxStatus.pending && i.lastErrorCode != null) ...[
            const SizedBox(height: 4),
            Text(
              'Last try failed (${i.attempts}×)${i.nextAttemptAt == null ? '' : ' · next ${Fmt.time(i.nextAttemptAt!)}'}',
              style: const TextStyle(color: DropzyColors.inkSoft, fontSize: 12.5),
            ),
          ],
          if (i.status == OutboxStatus.rejected) ...[
            const SizedBox(height: 8),
            Text(DriverCopy.rejectedNeedsReview(i.lastErrorMessage ?? i.lastErrorCode ?? ''),
                style: const TextStyle(color: DropzyColors.danger, height: 1.35)),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: onDismiss, child: const Text('Dismiss')),
            ),
          ],
          if (i.status == OutboxStatus.synced)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: onDismiss, child: const Text('Hide')),
            ),
        ],
      ),
    );
  }
}
