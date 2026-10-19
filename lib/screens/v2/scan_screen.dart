import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core_api/api_error.dart';
import '../../core_api/connectivity.dart';
import '../../core_api/copy.dart';
import '../../core_api/core_services.dart';
import '../../core_api/models.dart';
import 'parcel_detail_screen.dart';
import 'widgets.dart';

final RegExp qrTokenPattern = RegExp(r'^dzq1\.[A-Za-z0-9_-]{32}$');

/// D4 — Scan (camera → `GET /scan/resolve?qr=`, manual DCN →
/// `GET /scan/resolve?dcn=`; offline: DCN against the cached manifest).
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key, this.tripId});
  final String? tripId;

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final MobileScannerController _camera = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  final _dcn = TextEditingController();
  bool _busy = false;
  String? _message;
  bool _offlineResult = false;

  CoreServices get _s => context.read<CoreServices>();

  @override
  void initState() {
    super.initState();
    _dcn.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _camera.dispose();
    _dcn.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_busy) return;
    for (final b in capture.barcodes) {
      final v = b.rawValue?.trim();
      if (v != null && v.isNotEmpty) {
        _resolve(v, fromCamera: true);
        return;
      }
    }
  }

  Future<void> _resolve(String raw, {required bool fromCamera}) async {
    final isQr = qrTokenPattern.hasMatch(raw);
    setState(() {
      _busy = true;
      _message = null;
      _offlineResult = false;
    });
    final offline = context.read<ConnectivityMonitor>().offline;
    try {
      if (offline) {
        await _offlineLookup(raw, isQr: isQr);
        return;
      }
      final ShipmentView view =
          isQr ? await _s.driver.scanQr(raw) : await _s.driver.scanDcn(raw.toUpperCase());
      await _s.cache.putShipment(view.raw);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      await _open(view.id, view.dcn, initial: view);
    } on CoreApiException catch (e) {
      if (e.isNetwork) {
        await _offlineLookup(raw, isQr: isQr);
      } else if (e.code == 'TRIP_ASSIGNMENT_MISMATCH' || e.statusCode == 403) {
        setState(() => _message = DriverCopy.notOnTrip);
      } else if (e.statusCode == 404 || e.statusCode == 422) {
        setState(() => _message = DriverCopy.parcelNotFound);
      } else {
        setState(() => _message = DriverCopy.forError(e));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The QR token hash lives on the server, so offline only the DCN printed
  /// under the QR can be matched against the cached manifest.
  Future<void> _offlineLookup(String raw, {required bool isQr}) async {
    if (isQr) {
      setState(() {
        _offlineResult = true;
        _message = DriverCopy.offlineScanQr;
      });
      return;
    }
    final id = await _s.cache.shipmentIdForDcn(raw);
    if (!mounted) return;
    if (id == null) {
      setState(() {
        _offlineResult = true;
        _message = 'Offline — ${DriverCopy.parcelNotFound}';
      });
      return;
    }
    await _open(id, raw.toUpperCase());
  }

  Future<void> _open(String id, String? dcn, {ShipmentView? initial}) async {
    await _camera.stop();
    if (!mounted) return;
    await Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) => ParcelDetailScreen(shipmentId: id, dcn: dcn, initial: initial)));
  }

  @override
  Widget build(BuildContext context) {
    final offline = context.watch<ConnectivityMonitor>().offline;
    return Scaffold(
      appBar: AppBar(title: const Text('Scan parcel'), actions: const [SyncStatusButton()]),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          if (offline) ...[
            NoticeBanner.offline('Offline — type the DCN to find the parcel in the saved manifest.'),
            const SizedBox(height: 12),
          ],
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: AspectRatio(
              aspectRatio: 1,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  MobileScanner(
                    controller: _camera,
                    onDetect: _onDetect,
                    errorBuilder: (context, error) => Container(
                      color: DropzyColors.surface,
                      padding: const EdgeInsets.all(24),
                      alignment: Alignment.center,
                      child: Text(
                        error.errorCode == MobileScannerErrorCode.permissionDenied
                            ? 'Camera permission is needed to scan. You can still type the DCN below.'
                            : 'Camera unavailable. Type the DCN below.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: DropzyColors.inkSoft),
                      ),
                    ),
                  ),
                  IgnorePointer(
                    child: Center(
                      child: Container(
                        width: 220,
                        height: 220,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: DropzyColors.primary, width: 3),
                        ),
                      ),
                    ),
                  ),
                  if (_busy)
                    Container(
                      color: Colors.black45,
                      alignment: Alignment.center,
                      child: const CircularProgressIndicator(color: DropzyColors.primary),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          const Text('Point the camera at the parcel QR code.',
              textAlign: TextAlign.center, style: TextStyle(color: DropzyColors.inkSoft)),
          if (_message != null) ...[
            const SizedBox(height: 14),
            NoticeBanner(
              text: _message!,
              icon: _offlineResult ? Icons.cloud_off : Icons.error_outline,
              color: _offlineResult ? kOrange : DropzyColors.danger,
            ),
          ],
          const SizedBox(height: 22),
          const Text('Enter DCN', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 8),
          TextField(
            controller: _dcn,
            textCapitalization: TextCapitalization.characters,
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9-]'))],
            decoration: const InputDecoration(hintText: 'DCN-MAA-BLR-2610-000123'),
            onSubmitted: (v) => v.trim().isEmpty ? null : _resolve(v.trim(), fromCamera: false),
          ),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: (_busy || _dcn.text.trim().isEmpty)
                ? null
                : () => _resolve(_dcn.text.trim(), fromCamera: false),
            child: const Text('Find parcel'),
          ),
        ],
      ),
    );
  }
}
