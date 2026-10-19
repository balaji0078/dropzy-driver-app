import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core_api/api_client.dart';
import '../../core_api/api_error.dart';
import '../../core_api/connectivity.dart';
import '../../core_api/copy.dart';
import '../../core_api/core_services.dart';
import '../../core_api/models.dart';
import 'photo_capture.dart';
import 'widgets.dart';

/// D10 — Reject parcel: `POST /evidence` then custody `REJECTED_AT_ORIGIN`
/// (online only; photo required for prohibited / unsafe).
class RejectParcelScreen extends StatefulWidget {
  const RejectParcelScreen({super.key, required this.shipment});
  final ShipmentView shipment;
  @override
  State<RejectParcelScreen> createState() => _RejectParcelScreenState();
}

class _RejectParcelScreenState extends State<RejectParcelScreen> {
  String? _reason;
  final _notes = TextEditingController();
  String? _photo;
  bool _busy = false;
  String? _error;
  String? _evidenceKey;
  String? _evidenceId;
  String? _commandKey;

  bool get _photoRequired => DriverCopy.rejectPhotoRequired.contains(_reason);

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final sh = widget.shipment;
    if (_reason == null || _busy) return;
    if (_photoRequired && _photo == null) {
      setState(() => _error = 'Take a photo of the parcel to continue.');
      return;
    }
    final ok = await confirmDialog(context,
        title: 'Reject parcel',
        body: 'Reject parcel ${sh.dcn ?? ''}? The booking will be cancelled and the customer told why.',
        confirm: 'Reject',
        danger: true);
    if (!ok || !mounted) return;
    final s = context.read<CoreServices>();
    setState(() {
      _busy = true;
      _error = null;
    });
    _commandKey ??= CoreApiClient.newIdempotencyKey();
    try {
      if (_photo != null && _evidenceId == null) {
        _evidenceKey ??= CoreApiClient.newIdempotencyKey();
        final ev = await s.driver.uploadEvidence(
            filePath: _photo!,
            kind: 'CONDITION_PHOTO',
            shipmentId: sh.id,
            capturedAt: DateTime.now(),
            idempotencyKey: _evidenceKey!);
        _evidenceId = ev.map['id']?.toString();
      }
      final res = await s.driver.custody(
          sh.id,
          {
            'type': 'REJECTED_AT_ORIGIN',
            'tripId': sh.tripId,
            'reasonCode': _reason,
            if (_evidenceId != null) 'evidenceId': _evidenceId,
            if (_notes.text.trim().isNotEmpty) 'notes': _notes.text.trim(),
            'deviceTime': DateTime.now().toUtc().toIso8601String(),
          },
          idempotencyKey: _commandKey!);
      final shipment = res.map['shipment'];
      if (shipment is Map) await s.cache.putShipment(shipment.cast<String, dynamic>());
      if (!mounted) return;
      showCopy(context, 'Parcel rejected. The customer has been informed.');
      Navigator.of(context).pop(true);
    } on CoreApiException catch (e) {
      setState(() => _error = DriverCopy.forError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final offline = context.watch<ConnectivityMonitor>().offline;
    return Scaffold(
      appBar: AppBar(title: const Text('Reject parcel')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (offline) ...[
            NoticeBanner.offline(DriverCopy.needsInternet),
            const SizedBox(height: 12),
          ],
          Text(widget.shipment.dcn ?? '', style: const TextStyle(color: DropzyColors.inkSoft)),
          const SizedBox(height: 8),
          const Text('Reason', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          RadioGroup<String>(
            groupValue: _reason,
            onChanged: (v) => setState(() => _reason = v),
            child: Column(children: [
              for (final e in DriverCopy.rejectReasons.entries)
                RadioListTile<String>(value: e.key, title: Text(e.value), contentPadding: EdgeInsets.zero),
            ]),
          ),
          TextField(
            controller: _notes,
            maxLength: 500,
            maxLines: 3,
            decoration: const InputDecoration(hintText: 'Notes (optional)'),
          ),
          const SizedBox(height: 8),
          PhotoSlot(
            label: 'Photo of the parcel',
            path: _photo,
            required: _photoRequired,
            onCapture: _busy
                ? null
                : () async {
                    final p = await captureEvidencePhoto(context);
                    if (p != null && mounted) {
                      setState(() {
                        _photo = p;
                        _evidenceId = null;
                        _evidenceKey = null;
                      });
                    }
                  },
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            NoticeBanner(text: _error!, icon: Icons.error_outline, color: DropzyColors.danger),
          ],
          const SizedBox(height: 18),
          OutlinedButton(
            onPressed: (_reason == null || _busy || offline || (_photoRequired && _photo == null))
                ? null
                : _submit,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              foregroundColor: DropzyColors.danger,
              side: const BorderSide(color: DropzyColors.danger),
            ),
            child: const Text('Reject parcel'),
          ),
        ],
      ),
    );
  }
}
