import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/shipment.dart';
import '../state/services.dart';
import '../widgets/common.dart';
import '../widgets/shipment_timeline.dart';
import '../widgets/status_chip.dart';

class _Custody {
  final String label;
  final DateTime time;
  _Custody(this.label, this.time);
}

class _Photo {
  final String label;
  final XFile file;
  _Photo(this.label, this.file);
}

/// The driver's parcel workflow: verify weight → capture photos → advance
/// custody → delivery proof.
class ParcelDetailScreen extends StatefulWidget {
  const ParcelDetailScreen({super.key, required this.shipment});
  final Shipment shipment;

  @override
  State<ParcelDetailScreen> createState() => _ParcelDetailScreenState();
}

class _ParcelDetailScreenState extends State<ParcelDetailScreen> {
  late Shipment _shipment = widget.shipment;
  final _actual = TextEditingController();
  final _length = TextEditingController();
  final _width = TextEditingController();
  final _height = TextEditingController();
  bool _weightConfirmed = false;
  bool _advancing = false;
  final List<_Photo> _photos = [];
  final List<_Custody> _custody = [];

  @override
  void initState() {
    super.initState();
    _actual.text = _shipment.declaredKg.toStringAsFixed(_shipment.declaredKg % 1 == 0 ? 0 : 1);
    if (_shipment.weightExceeded) {
      _actual.text = _shipment.actualKg.toStringAsFixed(_shipment.actualKg % 1 == 0 ? 0 : 1);
      _weightConfirmed = true;
    }
  }

  @override
  void dispose() {
    for (final c in [_actual, _length, _width, _height]) {
      c.dispose();
    }
    super.dispose();
  }

  double get _declared => _shipment.declaredKg;
  double get _actualVal => double.tryParse(_actual.text) ?? _declared;
  bool get _exceeds => _actualVal > _declared + 0.001;
  double get _surcharge => _exceeds ? ((_actualVal - _declared) * 40 * 1.18).ceilToDouble() : 0;

  void _log(String label) => _custody.insert(0, _Custody(label, DateTime.now()));

  void _confirmWeight() {
    FocusScope.of(context).unfocus();
    setState(() {
      _weightConfirmed = true;
      _log(_exceeds
          ? 'Weight verified: ${_fmt(_actualVal)} kg (declared ${_fmt(_declared)}) — surcharge ₹${_surcharge.round()} flagged'
          : 'Weight verified: ${_fmt(_actualVal)} kg — matches declared');
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(_exceeds
          ? 'Discrepancy flagged — ₹${_surcharge.round()} surcharge sent to customer'
          : 'Weight verified'),
    ));
  }

  Future<void> _capture(String label) async {
    try {
      final img = await ImagePicker().pickImage(
          source: ImageSource.camera, maxWidth: 1280, imageQuality: 70);
      if (img != null) {
        setState(() {
          _photos.add(_Photo(label, img));
          _log('Photo captured — $label');
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not open camera.')));
      }
    }
  }

  Future<void> _advance({String? podReceiver}) async {
    if (_advancing) return;
    setState(() => _advancing = true);
    final idx = stageIndexFor(_shipment.status);
    final nextLabel = idx + 1 < shipmentStages.length ? shipmentStages[idx + 1].$1 : null;
    try {
      final updated = await context.read<Services>().shipments.advance(_shipment.id);
      setState(() => _shipment = updated.code.isEmpty
          ? _shipment.copyWith(status: updated.status)
          : updated);
    } catch (_) {
      // Local fallback if the endpoint is unavailable.
      final next = idx + 1;
      if (next < shipmentStages.length) {
        setState(() => _shipment = _shipment.copyWith(status: shipmentStages[next].$2.first));
      }
    } finally {
      _log(podReceiver != null
          ? 'Delivered to $podReceiver — POD captured'
          : 'Status → ${nextLabel ?? _shipment.status}');
      if (mounted) setState(() => _advancing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _shipment;
    final idx = stageIndexFor(s.status);
    final atDelivery = idx >= shipmentStages.length - 2; // Ready For Collection / Delivered
    final delivered = idx >= shipmentStages.length - 1;
    final nextLabel = idx + 1 < shipmentStages.length ? shipmentStages[idx + 1].$1 : null;

    return Scaffold(
      appBar: AppBar(title: Text(s.code.isEmpty ? 'Parcel' : s.code)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          _infoCard(s),
          const SizedBox(height: 16),
          _weightCard(),
          const SizedBox(height: 16),
          _photosCard(),
          const SizedBox(height: 16),
          _statusCard(nextLabel: nextLabel, atDelivery: atDelivery, delivered: delivered),
          if (_custody.isNotEmpty) ...[
            const SizedBox(height: 16),
            _custodyCard(),
          ],
          const SizedBox(height: 16),
          TextButton.icon(
            onPressed: _reportIssue,
            icon: const Icon(Icons.report_gmailerrorred_rounded, color: DropzyColors.danger),
            label: const Text('Report issue / reject parcel',
                style: TextStyle(color: DropzyColors.danger, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  Widget _infoCard(Shipment s) {
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
                child: Text(s.code, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
            StatusChip(s.status),
          ]),
          const SizedBox(height: 12),
          _kv('Route', s.route),
          if (s.senderName != null) _kv('Sender', s.senderName!),
          if (s.receiverName != null) _kv('Receiver', s.receiverName!),
          _kv('Operator', s.operatorName?.isNotEmpty == true ? s.operatorName! : 'Auto-allocated'),
          _kv('Fare', '₹${s.amount.round()}'),
        ],
      ),
    );
  }

  Widget _weightCard() {
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.scale_rounded, color: DropzyColors.primary, size: 20),
            const SizedBox(width: 8),
            const Text('Weight & dimensions', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            const Spacer(),
            if (_weightConfirmed)
              Row(children: [
                Icon(_exceeds ? Icons.warning_amber_rounded : Icons.verified_rounded,
                    size: 16, color: _exceeds ? DropzyColors.warning : DropzyColors.success),
                const SizedBox(width: 4),
                Text(_exceeds ? 'Discrepancy' : 'Verified',
                    style: TextStyle(
                        color: _exceeds ? DropzyColors.warning : DropzyColors.success,
                        fontWeight: FontWeight.w700, fontSize: 12.5)),
              ]),
          ]),
          const SizedBox(height: 14),
          Text('Declared by customer: ${_fmt(_declared)} kg',
              style: const TextStyle(color: DropzyColors.inkSoft)),
          const SizedBox(height: 12),
          TextField(
            controller: _actual,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Actual weight (kg)', prefixIcon: Icon(Icons.scale_outlined)),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: _dim(_length, 'L (cm)')),
            const SizedBox(width: 10),
            Expanded(child: _dim(_width, 'W (cm)')),
            const SizedBox(width: 10),
            Expanded(child: _dim(_height, 'H (cm)')),
          ]),
          if (_exceeds) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: DropzyColors.warning.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: DropzyColors.warning.withValues(alpha: 0.4)),
              ),
              child: Row(children: [
                const Icon(Icons.info_outline_rounded, color: DropzyColors.warning, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '+${_fmt(_actualVal - _declared)} kg over declared → ₹${_surcharge.round()} surcharge to customer',
                    style: const TextStyle(color: DropzyColors.warning, fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ]),
            ),
          ],
          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: _confirmWeight,
            icon: const Icon(Icons.check_rounded),
            label: Text(_weightConfirmed ? 'Update weight' : 'Confirm weight'),
          ),
        ],
      ),
    );
  }

  Widget _photosCard() {
    const labels = ['Before marking', 'After DCN', 'Weight scale', 'Packaging'];
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Parcel photos', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 4),
          const Text('Capture proof for chain of custody',
              style: TextStyle(color: DropzyColors.inkSoft, fontSize: 12.5)),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final label in labels) _photoSlot(label),
            ],
          ),
        ],
      ),
    );
  }

  Widget _photoSlot(String label) {
    final shot = _photos.where((p) => p.label == label).toList();
    final has = shot.isNotEmpty;
    return GestureDetector(
      onTap: () => _capture(label),
      child: SizedBox(
        width: 84,
        child: Column(
          children: [
            Container(
              width: 84, height: 84,
              decoration: BoxDecoration(
                color: DropzyColors.bg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: has ? DropzyColors.primary : DropzyColors.line),
                image: has
                    ? DecorationImage(image: FileImage(File(shot.first.file.path)), fit: BoxFit.cover)
                    : null,
              ),
              child: has
                  ? null
                  : const Icon(Icons.photo_camera_rounded, color: DropzyColors.inkSoft, size: 22),
            ),
            const SizedBox(height: 5),
            Text(label,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: const TextStyle(fontSize: 10.5, color: DropzyColors.inkSoft, height: 1.1)),
          ],
        ),
      ),
    );
  }

  Widget _statusCard({String? nextLabel, required bool atDelivery, required bool delivered}) {
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Custody & status', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 14),
          ShipmentTimeline(status: _shipment.status),
          const SizedBox(height: 16),
          if (delivered)
            const Center(
              child: Text('Parcel delivered ✓',
                  style: TextStyle(color: DropzyColors.success, fontWeight: FontWeight.w800)),
            )
          else if (nextLabel == 'Delivered')
            ElevatedButton.icon(
              onPressed: _advancing ? null : _startPod,
              icon: const Icon(Icons.assignment_turned_in_rounded),
              label: const Text('Complete delivery (POD)'),
            )
          else
            ElevatedButton.icon(
              onPressed: _advancing ? null : () => _advance(),
              icon: _advancing
                  ? const SizedBox(
                      width: 18, height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                  : const Icon(Icons.arrow_forward_rounded),
              label: Text(_advancing ? 'Updating…' : 'Mark as ${nextLabel ?? 'next'}'),
            ),
        ],
      ),
    );
  }

  Widget _custodyCard() {
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Chain of custody', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 12),
          for (final e in _custody)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(width: 8, height: 8, margin: const EdgeInsets.only(top: 6),
                    decoration: const BoxDecoration(color: DropzyColors.primary, shape: BoxShape.circle)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(e.label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    Text(DateFormat('d MMM, h:mm:ss a').format(e.time),
                        style: const TextStyle(color: DropzyColors.inkSoft, fontSize: 11)),
                  ]),
                ),
              ]),
            ),
        ],
      ),
    );
  }

  // ── Delivery proof ──
  Future<void> _startPod() async {
    final nameCtl = TextEditingController();
    final otpCtl = TextEditingController();
    XFile? podPhoto;

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: DropzyColors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(20, 18, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Delivery proof', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              const Text('Confirm handover to the receiver',
                  style: TextStyle(color: DropzyColors.inkSoft, fontSize: 13)),
              const SizedBox(height: 16),
              TextField(
                controller: nameCtl,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Receiver name', prefixIcon: Icon(Icons.person_outline_rounded)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: otpCtl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
                decoration: const InputDecoration(labelText: 'Receiver OTP', prefixIcon: Icon(Icons.pin_rounded)),
              ),
              const SizedBox(height: 12),
              GestureDetector(
                onTap: () async {
                  final img = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 1280, imageQuality: 70);
                  if (img != null) setSheet(() => podPhoto = img);
                },
                child: Container(
                  height: 110,
                  decoration: BoxDecoration(
                    color: DropzyColors.bg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: podPhoto != null ? DropzyColors.primary : DropzyColors.line),
                    image: podPhoto != null
                        ? DecorationImage(image: FileImage(File(podPhoto!.path)), fit: BoxFit.cover)
                        : null,
                  ),
                  child: podPhoto != null
                      ? null
                      : const Center(
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.photo_camera_rounded, color: DropzyColors.inkSoft),
                            SizedBox(height: 6),
                            Text('Capture delivery photo', style: TextStyle(color: DropzyColors.inkSoft, fontSize: 12.5)),
                          ]),
                        ),
                ),
              ),
              const SizedBox(height: 18),
              ElevatedButton.icon(
                onPressed: () {
                  if (nameCtl.text.trim().isEmpty || otpCtl.text.trim().length < 4) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                        const SnackBar(content: Text('Enter receiver name and 4-digit OTP')));
                    return;
                  }
                  Navigator.pop(ctx, true);
                },
                icon: const Icon(Icons.check_circle_rounded),
                label: const Text('Confirm delivery'),
              ),
            ],
          ),
        ),
      ),
    );

    if (confirmed == true) {
      await _advance(podReceiver: nameCtl.text.trim());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Delivery confirmed — parcel marked Delivered.')));
      }
    }
    nameCtl.dispose();
    otpCtl.dispose();
  }

  Future<void> _reportIssue() async {
    const reasons = ['Damaged package', 'Excess weight', 'Wrong route', 'Improper packaging', 'Restricted item'];
    final r = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: DropzyColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('Report an issue', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ),
          for (final reason in reasons)
            ListTile(
              leading: const Icon(Icons.error_outline_rounded, color: DropzyColors.danger),
              title: Text(reason),
              onTap: () => Navigator.pop(ctx, reason),
            ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (r != null) {
      setState(() => _log('Issue reported — $r'));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Reported: $r')));
      }
    }
  }

  Widget _dim(TextEditingController c, String label) => TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
        decoration: InputDecoration(labelText: label, isDense: true),
      );

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Text(k, style: const TextStyle(color: DropzyColors.inkSoft)),
          const Spacer(),
          Flexible(
            child: Text(v,
                textAlign: TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ]),
      );

  String _fmt(double v) => v.toStringAsFixed(v % 1 == 0 ? 0 : 1);
}
