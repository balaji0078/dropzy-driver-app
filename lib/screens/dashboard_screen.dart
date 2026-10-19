import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/shipment.dart';
import '../state/auth_provider.dart';
import '../state/services.dart';
import '../widgets/common.dart';
import '../widgets/scenery.dart';
import '../widgets/status_chip.dart';
import 'parcel_detail_screen.dart';

/// Driver home — today's route, workload stats and the assigned parcels.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late Future<List<Shipment>> _shipments;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() =>
      _shipments = context.read<Services>().shipments.list(limit: 100).catchError((_) => <Shipment>[]);

  Future<void> _refresh() async {
    setState(_load);
    await _shipments;
  }

  @override
  Widget build(BuildContext context) {
    final name = context.watch<AuthProvider>().user?.firstName ?? 'Driver';
    return Scaffold(
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          color: DropzyColors.primary,
          onRefresh: _refresh,
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              DropzyHero(
                title: 'Hi, $name 👋',
                subtitle: 'Today’s route · Chennai → Bangalore',
                overlay: IconButton(
                  onPressed: () => _confirmLogout(context),
                  icon: const Icon(Icons.logout_rounded, color: Colors.white),
                  tooltip: 'Sign out',
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
                child: FutureBuilder<List<Shipment>>(
                  future: _shipments,
                  builder: (context, snap) {
                    if (snap.connectionState == ConnectionState.waiting) {
                      return const Padding(
                        padding: EdgeInsets.only(top: 40),
                        child: LoadingView(message: 'Loading your parcels...'),
                      );
                    }
                    final all = snap.data ?? [];
                    final delivered = all.where((s) => s.isDelivered).length;
                    final pending = all.where((s) => s.isActive).length;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _stats(assigned: all.length, delivered: delivered, pending: pending),
                        const SizedBox(height: 24),
                        _capacityCard(all),
                        const SizedBox(height: 24),
                        const Text('Assigned parcels',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 12),
                        if (all.isEmpty)
                          const Padding(
                            padding: EdgeInsets.only(top: 30),
                            child: EmptyView(
                                icon: Icons.inbox_rounded,
                                title: 'No parcels assigned',
                                subtitle: 'Assigned parcels for your trip appear here.'),
                          )
                        else
                          for (final s in all) ...[
                            _ParcelTile(shipment: s, onChanged: _refresh),
                            const SizedBox(height: 12),
                          ],
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stats({required int assigned, required int delivered, required int pending}) {
    Widget tile(String label, String value, Color color) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
            decoration: BoxDecoration(
              color: DropzyColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: DropzyColors.line),
            ),
            child: Column(
              children: [
                Text(value, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: color)),
                const SizedBox(height: 2),
                Text(label, style: const TextStyle(color: DropzyColors.inkSoft, fontSize: 12.5)),
              ],
            ),
          ),
        );
    return Row(children: [
      tile('Assigned', '$assigned', DropzyColors.ink),
      const SizedBox(width: 12),
      tile('Pending', '$pending', DropzyColors.warning),
      const SizedBox(width: 12),
      tile('Delivered', '$delivered', DropzyColors.success),
    ]);
  }

  Widget _capacityCard(List<Shipment> all) {
    final usedKg = all.where((s) => s.isActive).fold<double>(0, (a, s) => a + s.weightKg);
    const totalKg = 300.0;
    final pct = (usedKg / totalKg).clamp(0.0, 1.0);
    return SoftCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.local_shipping_rounded, color: DropzyColors.primary, size: 20),
              const SizedBox(width: 8),
              const Text('Capacity utilisation',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              const Spacer(),
              Text('${usedKg.toStringAsFixed(usedKg % 1 == 0 ? 0 : 1)} / ${totalKg.toInt()} kg',
                  style: const TextStyle(color: DropzyColors.inkSoft, fontSize: 13)),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: pct,
              minHeight: 10,
              backgroundColor: DropzyColors.line,
              valueColor: const AlwaysStoppedAnimation(DropzyColors.primary),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text('You’ll need to verify your mobile number again.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      await context.read<AuthProvider>().logout();
    }
  }
}

class _ParcelTile extends StatelessWidget {
  const _ParcelTile({required this.shipment, required this.onChanged});
  final Shipment shipment;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context) {
    final s = shipment;
    return SoftCard(
      padding: const EdgeInsets.all(16),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => ParcelDetailScreen(shipment: s)),
      ).then((_) => onChanged()),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44, height: 44,
            decoration: BoxDecoration(
              color: DropzyColors.primaryTint, borderRadius: BorderRadius.circular(11)),
            child: const Icon(Icons.inventory_2_rounded, color: DropzyColors.primary, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.code.isEmpty ? 'Parcel' : s.code,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                const SizedBox(height: 4),
                Text(s.route,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: DropzyColors.inkSoft, fontSize: 13)),
                const SizedBox(height: 4),
                Text(
                  'Declared ${s.declaredKg.toStringAsFixed(s.declaredKg % 1 == 0 ? 0 : 1)} kg'
                  '${s.weightExceeded ? '  •  Actual ${s.actualKg.toStringAsFixed(s.actualKg % 1 == 0 ? 0 : 1)} kg ⚠' : ''}',
                  style: TextStyle(
                      color: s.weightExceeded ? DropzyColors.warning : DropzyColors.inkSoft,
                      fontSize: 12.5,
                      fontWeight: s.weightExceeded ? FontWeight.w700 : FontWeight.w400),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              StatusChip(s.status),
              const SizedBox(height: 18),
              const Icon(Icons.chevron_right_rounded, color: DropzyColors.inkSoft),
            ],
          ),
        ],
      ),
    );
  }
}
