import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core_api/api_client.dart';
import '../../core_api/api_error.dart';
import '../../core_api/connectivity.dart';
import '../../core_api/copy.dart';
import '../../core_api/core_services.dart';
import '../../core_api/driver_api.dart';
import '../../core_api/formatting.dart';
import '../../core_api/local/sync_engine.dart';
import '../../core_api/models.dart';
import '../../core_api/weight_input.dart';
import '../../widgets/common.dart';
import 'photo_capture.dart';
import 'widgets.dart';

/// D6 (entry) + D7 (server preview & confirm). There is no amount field
/// anywhere: the server computes every number shown here.
class VerifyWeightScreen extends StatefulWidget {
  const VerifyWeightScreen({super.key, required this.shipment});
  final ShipmentView shipment;

  @override
  State<VerifyWeightScreen> createState() => _VerifyWeightScreenState();
}

class _VerifyWeightScreenState extends State<VerifyWeightScreen> {
  final _value = TextEditingController(); // never prefilled
  WeightUnit _unit = WeightUnit.kg;
  String? _photo;
  bool _touched = false;
  bool _busy = false;
  bool _offlineMode = false;
  String? _error;
  MeasurementPreview? _preview;

  ShipmentView get _sh => widget.shipment;

  @override
  void initState() {
    super.initState();
    _value.addListener(() => setState(() {
          _touched = true;
          _preview = null;
        }));
  }

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  WeightParse get _parse => WeightRules.parse(_value.text, _unit);

  Future<void> _takePhoto() async {
    final p = await captureEvidencePhoto(context);
    if (p != null && mounted) setState(() => _photo = p);
  }

  Future<void> _next() async {
    if (!_parse.isValid || _busy) return;
    FocusScope.of(context).unfocus();
    final offline = context.read<ConnectivityMonitor>().offline;
    if (offline) {
      setState(() => _offlineMode = true);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final p = await context.read<CoreServices>().driver.previewWeight(_sh.id,
          value: _value.text, unit: _unit.api, idempotencyKey: CoreApiClient.newIdempotencyKey());
      if (!mounted) return;
      setState(() {
        _preview = p;
        _offlineMode = false;
      });
    } on CoreApiException catch (e) {
      if (!mounted) return;
      if (e.isNetwork) {
        setState(() => _offlineMode = true); // preview unavailable → queue
      } else {
        setState(() => _error = DriverCopy.forError(e, warehouseName: _sh.warehouseName));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool get _photoRequired => _offlineMode || (_preview?.evidenceRequired ?? false);

  /// "Confirm & request payment" / "Confirm weight" (online) and "Save
  /// weight" (offline). Keys are generated here, at the confirm tap.
  Future<void> _confirm() async {
    if (_busy || !_parse.isValid) return;
    if (_photoRequired && _photo == null) {
      setState(() => _error = 'Take a photo of the scale reading to continue.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final sync = context.read<SyncEngine>();
    final now = DateTime.now();
    try {
      final deps = <String>[];
      if (_photo != null) {
        final ev = await sync.enqueueOnly(DriverCommands.evidence(
          shipmentId: _sh.id,
          tripId: _sh.tripId,
          filePath: _photo!,
          kind: 'WEIGHT_SCALE_PHOTO',
          capturedAt: now,
          dcn: _sh.dcn,
          idempotencyKey: CoreApiClient.newIdempotencyKey(),
        ));
        deps.add(ev.id);
      }
      final out = await sync.submit(
        DriverCommands.measurement(
          shipmentId: _sh.id,
          tripId: _sh.tripId,
          value: _value.text,
          unit: _unit.api,
          measuredAt: now,
          dcn: _sh.dcn,
          idempotencyKey: CoreApiClient.newIdempotencyKey(),
        ),
        dependsOn: deps,
      );
      if (!mounted) return;
      if (out.synced) {
        final text = out.response?.map['driverLabelText'];
        showCopy(context, text == null ? 'Weight recorded.' : 'Weight recorded. Payment status: $text.');
        Navigator.of(context).pop(true);
      } else if (out.rejected) {
        setState(() => _error = out.item.lastErrorMessage);
      } else {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Saved on this phone'),
            content: const Text(DriverCopy.offlineWeight),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
          ),
        );
        if (mounted) Navigator.of(context).pop(true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_preview == null ? 'Verify weight' : 'Confirm weight')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          _declared(),
          const SizedBox(height: 14),
          if (_preview == null) ..._entry() else ..._confirmStep(_preview!),
          if (_error != null) ...[
            const SizedBox(height: 12),
            NoticeBanner(text: _error!, icon: Icons.error_outline, color: DropzyColors.danger),
          ],
        ],
      ),
    );
  }

  Widget _declared() => SoftCard(
        child: Row(children: [
          const Icon(Icons.inventory_2_outlined, color: DropzyColors.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_sh.declaredWeightDisplay ?? '—',
                  style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
              const Text('Declared by customer', style: TextStyle(color: DropzyColors.inkSoft)),
            ]),
          ),
          if (_sh.dcn != null) Text(_sh.dcn!, style: const TextStyle(color: DropzyColors.inkSoft, fontSize: 12)),
        ]),
      );

  List<Widget> _entry() {
    final parse = _parse;
    return [
      const NoticeBanner(text: DriverCopy.scaleInstructions, icon: Icons.scale, color: DropzyColors.info),
      const SizedBox(height: 16),
      const Text('Scale reading', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
      const SizedBox(height: 8),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: TextField(
            key: const Key('actualWeightField'),
            controller: _value,
            autofocus: true,
            keyboardType: TextInputType.numberWithOptions(decimal: _unit == WeightUnit.kg),
            inputFormatters: [WeightInputFormatter(_unit)],
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
            decoration: InputDecoration(
              hintText: _unit == WeightUnit.kg ? 'e.g. 0.80' : 'e.g. 800',
              suffixText: _unit.api,
            ),
            onSubmitted: (_) => _next(),
          ),
        ),
        const SizedBox(width: 10),
        SegmentedButton<WeightUnit>(
          segments: const [
            ButtonSegment(value: WeightUnit.g, label: Text('g')),
            ButtonSegment(value: WeightUnit.kg, label: Text('kg')),
          ],
          selected: {_unit},
          onSelectionChanged: (s) => setState(() {
            _unit = s.first;
            _value.clear(); // never convert or prefill
            _touched = false;
          }),
        ),
      ]),
      if (_touched && _value.text.isNotEmpty && !parse.isValid) ...[
        const SizedBox(height: 8),
        Text(parse.error!, style: const TextStyle(color: DropzyColors.warning)),
      ],
      const SizedBox(height: 16),
      PhotoSlot(
        label: 'Photo of scale reading',
        path: _photo,
        required: _photoRequired,
        hint: 'Show the parcel on the scale with the reading visible',
        onCapture: _busy ? null : _takePhoto,
      ),
      const SizedBox(height: 18),
      if (_offlineMode) ...[
        const NoticeBanner(text: DriverCopy.offlineWeight, icon: Icons.cloud_off, color: kOrange),
        const SizedBox(height: 14),
        ElevatedButton(
          onPressed: (parse.isValid && !_busy && _photo != null) ? _confirm : null,
          child: const Text('Save weight'),
        ),
        TextButton(
          onPressed: _busy ? null : () => setState(() => _offlineMode = false),
          child: const Text('Try online again'),
        ),
      ] else
        ElevatedButton(
          onPressed: (parse.isValid && !_busy) ? _next : null,
          child: _busy
              ? const SizedBox(
                  width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
              : const Text('Next'),
        ),
    ];
  }

  List<Widget> _confirmStep(MeasurementPreview p) {
    final e = p.evaluation;
    final b = p.surcharge;
    final total = b?.display['total'] ?? (b?.totalPaise == null ? null : Fmt.inr(b!.totalPaise!));
    return [
      SoftCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const CardTitle('Weight check'),
          const SizedBox(height: 8),
          BreakdownTable(
            declared: e.display['declared'] ?? (e.declaredWeightGrams == null ? '—' : Fmt.kg(e.declaredWeightGrams!)),
            actual: e.display['actual'] ?? (e.actualWeightGrams == null ? '—' : Fmt.kg(e.actualWeightGrams!)),
            rawDifference:
                e.display['rawDifference'] ?? (e.rawDifferenceGrams == null ? '—' : Fmt.signedKg(e.rawDifferenceGrams!)),
            toleranceGrams: e.toleranceGrams,
            billableDifference: e.display['billableDifference'] ??
                (e.billableDifferenceGrams == null ? null : Fmt.kg(e.billableDifferenceGrams!)),
            breakdown: p.chargeable ? b : null,
            tariffVersion: p.tariffVersion ?? b?.tariffVersion,
            totalLabel: 'Total surcharge',
          ),
        ]),
      ),
      const SizedBox(height: 12),
      NoticeBanner(
        text: DriverCopy.outcomeText(e.outcome, total: total),
        icon: p.chargeable ? Icons.warning_amber_rounded : Icons.check_circle_outline,
        color: p.chargeable ? DropzyColors.warning : DropzyColors.success,
        bold: true,
      ),
      const SizedBox(height: 14),
      PhotoSlot(
        label: 'Photo of scale reading',
        path: _photo,
        required: _photoRequired,
        onCapture: _busy ? null : _takePhoto,
      ),
      const SizedBox(height: 18),
      ElevatedButton(
        onPressed: (_busy || (_photoRequired && _photo == null)) ? null : _confirm,
        child: _busy
            ? const SizedBox(
                width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
            : Text(p.chargeable ? DriverCopy.confirmAndRequestPayment : DriverCopy.confirmWeight),
      ),
      TextButton(
        onPressed: _busy ? null : () => setState(() => _preview = null),
        child: const Text('Change reading'),
      ),
    ];
  }
}
