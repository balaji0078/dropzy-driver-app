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

/// D9 — Weighing problem (`POST /shipments/{id}/weight-exceptions`). Online
/// only; never invents a weight.
class WeighingProblemScreen extends StatefulWidget {
  const WeighingProblemScreen({super.key, required this.shipment});
  final ShipmentView shipment;
  @override
  State<WeighingProblemScreen> createState() => _WeighingProblemScreenState();
}

class _WeighingProblemScreenState extends State<WeighingProblemScreen> {
  String? _reason;
  final _notes = TextEditingController();
  String? _photo;
  bool _busy = false;
  String? _error;
  // Keys are created once per user action and reused for retries of it.
  String? _evidenceKey;
  String? _commandKey;
  String? _evidenceId;

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_reason == null || _busy) return;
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
            kind: 'WEIGHT_SCALE_PHOTO',
            shipmentId: widget.shipment.id,
            capturedAt: DateTime.now(),
            idempotencyKey: _evidenceKey!);
        _evidenceId = ev.map['id']?.toString();
      }
      await s.driver.weightException(widget.shipment.id,
          reasonCode: _reason!,
          notes: _notes.text.trim(),
          evidenceId: _evidenceId,
          idempotencyKey: _commandKey!);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Reported'),
          content: const Text(DriverCopy.weightExceptionSent),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
        ),
      );
      if (mounted) Navigator.of(context).pop(true);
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
      appBar: AppBar(title: const Text('Report weighing problem')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (offline) ...[
            NoticeBanner.offline(DriverCopy.needsInternet),
            const SizedBox(height: 12),
          ],
          Text(widget.shipment.dcn ?? '', style: const TextStyle(color: DropzyColors.inkSoft)),
          const SizedBox(height: 8),
          const Text('What is the problem?', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 6),
          RadioGroup<String>(
            groupValue: _reason,
            onChanged: (v) => setState(() => _reason = v),
            child: Column(children: [
              for (final e in DriverCopy.weightExceptionReasons.entries)
                RadioListTile<String>(value: e.key, title: Text(e.value), contentPadding: EdgeInsets.zero),
            ]),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _notes,
            maxLength: 500,
            maxLines: 3,
            decoration: const InputDecoration(hintText: 'Notes for operations (optional)'),
          ),
          const SizedBox(height: 8),
          PhotoSlot(
            label: 'Photo (optional)',
            path: _photo,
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
          ElevatedButton(
            onPressed: (_reason == null || _busy || offline) ? null : _submit,
            child: const Text('Send to operations'),
          ),
        ],
      ),
    );
  }
}
