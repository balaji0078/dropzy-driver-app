import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core_api/api_client.dart';
import '../../core_api/api_error.dart';
import '../../core_api/connectivity.dart';
import '../../core_api/copy.dart';
import '../../core_api/core_services.dart';
import '../../core_api/models.dart';
import '../../core_api/poller.dart';
import '../../widgets/common.dart';
import 'photo_capture.dart';
import 'widgets.dart';

/// D11 — Deliver to receiver. Entirely online: fresh shipment (5 s), receiver
/// OTP, collector name, optional POD photo, confirm dialog, custody
/// DELIVERED_TO_RECEIVER. Never queued.
class DeliverScreen extends StatefulWidget {
  const DeliverScreen({super.key, required this.shipmentId});
  final String shipmentId;
  @override
  State<DeliverScreen> createState() => _DeliverScreenState();
}

class _DeliverScreenState extends State<DeliverScreen> {
  late final Poller _poller;
  ShipmentView? _view;
  String? _loadError;
  ReceiverOtpIssued? _otpInfo;
  final _otp = TextEditingController();
  final _collector = TextEditingController();
  String? _photo;
  String? _podEvidenceId;
  String? _podKey;
  String? _deliverKey;
  bool _busy = false;
  String? _error;
  int _resendIn = 0;
  Timer? _timer;

  CoreServices get _s => context.read<CoreServices>();

  @override
  void initState() {
    super.initState();
    void inputsChanged() => setState(() => _deliverKey = null); // new payload = new action
    _otp.addListener(inputsChanged);
    _collector.addListener(inputsChanged);
    _poller = Poller(interval: () => const Duration(seconds: 5), task: _load);
    WidgetsBinding.instance.addPostFrameCallback((_) => _poller.start());
  }

  @override
  void dispose() {
    _poller.stop();
    _timer?.cancel();
    _otp.dispose();
    _collector.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final v = await _s.driver.shipment(widget.shipmentId);
      await _s.cache.putShipment(v.raw);
      if (mounted) {
        setState(() {
          _view = v;
          _loadError = null;
        });
      }
    } on CoreApiException catch (e) {
      if (mounted) {
        setState(() => _loadError = e.isNetwork ? DriverCopy.deliveryNeedsInternet : DriverCopy.forError(e));
      }
      rethrow;
    }
  }

  Future<void> _sendOtp() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // Every send / resend is a new user action → new key.
      final info = await _s.driver.issueReceiverOtp(widget.shipmentId,
          idempotencyKey: CoreApiClient.newIdempotencyKey());
      if (!mounted) return;
      _otp.clear();
      setState(() => _otpInfo = info);
      _startCountdown(info.resendAfterSeconds);
    } on CoreApiException catch (e) {
      setState(() => _error = e.isNetwork
          ? DriverCopy.deliveryNeedsInternet
          : DriverCopy.forError(e, receiverOtp: true, warehouseName: _view?.warehouseName));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _startCountdown(int seconds) {
    _timer?.cancel();
    setState(() => _resendIn = seconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _resendIn = _resendIn > 0 ? _resendIn - 1 : 0);
      if (_resendIn == 0) t.cancel();
    });
  }

  bool get _ready =>
      _otpInfo != null && _otp.text.length == _otpInfo!.codeLength && _collector.text.trim().isNotEmpty;

  Future<void> _deliver() async {
    final v = _view;
    if (v == null || !_ready || _busy) return;
    final collector = _collector.text.trim();
    final ok = await confirmDialog(context,
        title: 'Deliver to receiver',
        body: DriverCopy.handOverConfirm(v.dcn ?? '', collector),
        confirm: 'Hand over');
    if (!ok || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    _deliverKey ??= CoreApiClient.newIdempotencyKey();
    try {
      if (_photo != null && _podEvidenceId == null) {
        _podKey ??= CoreApiClient.newIdempotencyKey();
        final ev = await _s.driver.uploadEvidence(
            filePath: _photo!,
            kind: 'POD_PHOTO',
            shipmentId: v.id,
            capturedAt: DateTime.now(),
            idempotencyKey: _podKey!);
        _podEvidenceId = ev.map['id']?.toString();
      }
      final res = await _s.driver.custody(
          v.id,
          {
            'type': 'DELIVERED_TO_RECEIVER',
            'tripId': v.tripId,
            'stopId': v.destination?.id,
            'receiver': {
              'otpCode': _otp.text,
              'collectorName': collector,
              if (_podEvidenceId != null) 'podEvidenceId': _podEvidenceId,
            },
            'deviceTime': DateTime.now().toUtc().toIso8601String(),
          },
          idempotencyKey: _deliverKey!);
      final shipment = res.map['shipment'];
      if (shipment is Map) await _s.cache.putShipment(shipment.cast<String, dynamic>());
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Delivered'),
          content: Text('Parcel ${v.dcn ?? ''} handed to $collector.'),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done'))],
        ),
      );
      if (mounted) Navigator.of(context).pop(true);
    } on CoreApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.isNetwork
            ? DriverCopy.deliveryNeedsInternet
            : DriverCopy.forError(e, warehouseName: v.warehouseName, amountDisplay: v.surcharge?.amountDueDisplay);
        if (e.code == 'RECEIVER_VERIFICATION_FAILED') _otp.clear();
      });
      if (!e.isNetwork) _poller.refreshNow();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final offline = context.watch<ConnectivityMonitor>().offline;
    return Scaffold(
      appBar: AppBar(title: const Text('Deliver to receiver')),
      body: offline
          ? const EmptyView(icon: Icons.cloud_off, title: DriverCopy.deliveryNeedsInternet)
          : (_view == null
              ? (_loadError != null
                  ? EmptyView(icon: Icons.error_outline, title: _loadError!, onRetry: _poller.refreshNow)
                  : const LoadingView(message: 'Checking payment and holds...'))
              : _body(_view!)),
    );
  }

  Widget _body(ShipmentView v) {
    final blocked = v.blocked('DELIVER');
    final allowed = v.allows('DELIVER') && blocked == null && !v.warehouseRequired;
    final receiver = v.receiver;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        SoftCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(v.dcn ?? '', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 10),
            KeyValueRow('Receiver', receiver?.name ?? '—'),
            KeyValueRow('Phone', receiver?.phone ?? '—'),
            KeyValueRow('Stop', v.destination?.display ?? '—'),
          ]),
        ),
        const SizedBox(height: 12),
        if (v.warehouseRequired)
          NoticeBanner(
            text: DriverCopy.doNotHandOver(v.warehouseName),
            detail: DriverCopy.warehouseReason(v.warehouseRequiredReason),
            icon: Icons.warehouse,
            color: DropzyColors.danger,
            bold: true,
          )
        else if (!allowed)
          NoticeBanner(
            text: blocked?.message ?? 'Delivery is not available for this parcel right now.',
            icon: Icons.block,
            color: DropzyColors.danger,
            bold: true,
          )
        else ...[
          ElevatedButton.icon(
            onPressed: (_busy || _resendIn > 0) ? null : _sendOtp,
            icon: const Icon(Icons.sms_outlined),
            label: Text(_otpInfo == null
                ? 'Send OTP to receiver'
                : (_resendIn > 0 ? 'Resend OTP in $_resendIn s' : 'Resend OTP')),
          ),
          if (_otpInfo != null) ...[
            const SizedBox(height: 8),
            Text(
              [
                'OTP sent to ${_otpInfo!.sentTo ?? 'the receiver'}',
                if (_otpInfo!.issuesLeft24h != null) '${_otpInfo!.issuesLeft24h} resends left today',
              ].join(' · '),
              style: const TextStyle(color: DropzyColors.inkSoft),
            ),
            const SizedBox(height: 16),
            const Text('Receiver OTP', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            _OtpBoxes(controller: _otp, length: _otpInfo!.codeLength),
          ],
          const SizedBox(height: 16),
          TextField(
            controller: _collector,
            textCapitalization: TextCapitalization.words,
            maxLength: 120,
            decoration: const InputDecoration(labelText: 'Name of the person collecting'),
          ),
          PhotoSlot(
            label: 'Proof of delivery photo (optional)',
            hint: DriverCopy.podConsent,
            path: _photo,
            onCapture: _busy
                ? null
                : () async {
                    final p = await captureEvidencePhoto(context);
                    if (p != null && mounted) {
                      setState(() {
                        _photo = p;
                        _podEvidenceId = null;
                        _podKey = null;
                        _deliverKey = null;
                      });
                    }
                  },
          ),
          const SizedBox(height: 18),
          ElevatedButton(
            onPressed: (_ready && !_busy) ? _deliver : null,
            child: _busy
                ? const SizedBox(
                    width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                : const Text('Hand over parcel'),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 12),
          NoticeBanner(text: _error!, icon: Icons.error_outline, color: DropzyColors.danger),
        ],
      ],
    );
  }
}

/// `codeLength` boxes over a hidden numeric field.
class _OtpBoxes extends StatefulWidget {
  const _OtpBoxes({required this.controller, required this.length});
  final TextEditingController controller;
  final int length;
  @override
  State<_OtpBoxes> createState() => _OtpBoxesState();
}

class _OtpBoxesState extends State<_OtpBoxes> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.controller.text;
    return Stack(children: [
      Opacity(
        opacity: 0,
        child: TextField(
          controller: widget.controller,
          focusNode: _focus,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(widget.length),
          ],
        ),
      ),
      GestureDetector(
        onTap: () => _focus.requestFocus(),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(widget.length, (i) {
            final active = i == text.length;
            return Container(
              width: widget.length > 4 ? 44 : 56,
              height: 56,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: DropzyColors.surfaceAlt,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: active ? DropzyColors.primary : DropzyColors.line),
              ),
              child: Text(i < text.length ? text[i] : '',
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            );
          }),
        ),
      ),
    ]);
  }
}
