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

/// D5 "Report safety issue" (PLACE_HOLD): Safety or Identity hold with a
/// mandatory note (≥ 5 chars) and optional photo. Online only.
Future<bool?> showReportIssueSheet(BuildContext context, ShipmentView shipment) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: DropzyColors.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (_) => _ReportIssueSheet(shipment: shipment),
  );
}

class _ReportIssueSheet extends StatefulWidget {
  const _ReportIssueSheet({required this.shipment});
  final ShipmentView shipment;
  @override
  State<_ReportIssueSheet> createState() => _ReportIssueSheetState();
}

class _ReportIssueSheetState extends State<_ReportIssueSheet> {
  String _type = 'SAFETY';
  String? _reason;
  final _note = TextEditingController();
  String? _photo;
  bool _busy = false;
  String? _error;
  String? _evidenceKey;
  String? _evidenceId;
  String? _commandKey;

  @override
  void initState() {
    super.initState();
    _note.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  bool get _valid => _reason != null && _note.text.trim().length >= 5;

  Future<void> _submit() async {
    if (!_valid || _busy) return;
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
            shipmentId: widget.shipment.id,
            capturedAt: DateTime.now(),
            idempotencyKey: _evidenceKey!);
        _evidenceId = ev.map['id']?.toString();
      }
      await s.driver.placeHold(widget.shipment.id,
          type: _type,
          reasonCode: _reason!,
          reason: _note.text.trim(),
          evidenceId: _evidenceId,
          idempotencyKey: _commandKey!);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop(true);
      messenger.showSnackBar(const SnackBar(content: Text(DriverCopy.holdPlaced)));
    } on CoreApiException catch (e) {
      setState(() => _error = DriverCopy.forError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final offline = context.watch<ConnectivityMonitor>().offline;
    final reasons = DriverCopy.holdReasons[_type]!;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Report safety issue', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(widget.shipment.dcn ?? '', style: const TextStyle(color: DropzyColors.inkSoft)),
              const SizedBox(height: 14),
              if (offline) ...[
                NoticeBanner.offline(DriverCopy.needsInternet),
                const SizedBox(height: 12),
              ],
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'SAFETY', label: Text('Safety'), icon: Icon(Icons.health_and_safety_outlined)),
                  ButtonSegment(value: 'IDENTITY', label: Text('Identity'), icon: Icon(Icons.badge_outlined)),
                ],
                selected: {_type},
                onSelectionChanged: (s) => setState(() {
                  _type = s.first;
                  _reason = null;
                }),
              ),
              const SizedBox(height: 8),
              RadioGroup<String>(
                groupValue: _reason,
                onChanged: (v) => setState(() => _reason = v),
                child: Column(children: [
                  for (final e in reasons.entries)
                    RadioListTile<String>(value: e.key, title: Text(e.value), contentPadding: EdgeInsets.zero),
                ]),
              ),
              TextField(
                controller: _note,
                maxLength: 500,
                maxLines: 3,
                decoration: const InputDecoration(hintText: 'What did you see? (at least 5 characters)'),
              ),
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
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: (_valid && !_busy && !offline) ? _submit : null,
                style: ElevatedButton.styleFrom(backgroundColor: DropzyColors.danger),
                child: const Text('Place hold'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
