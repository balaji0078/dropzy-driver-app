import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core_api/api_error.dart';
import '../../core_api/copy.dart';
import '../../core_api/core_services.dart';
import '../../widgets/common.dart';
import 'widgets.dart';

final RegExp _phone = RegExp(r'^[6-9][0-9]{9}$');

/// D1 — phone entry (`POST /auth/otp/request`).
class CoreLoginScreen extends StatefulWidget {
  const CoreLoginScreen({super.key});
  @override
  State<CoreLoginScreen> createState() => _CoreLoginScreenState();
}

class _CoreLoginScreenState extends State<CoreLoginScreen> {
  final _mobile = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _mobile.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _mobile.dispose();
    super.dispose();
  }

  bool get _valid => _phone.hasMatch(_mobile.text);

  Future<void> _getOtp() async {
    if (!_valid || _loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    FocusScope.of(context).unfocus();
    try {
      await context.read<CoreSession>().requestOtp(_mobile.text);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CoreOtpScreen()));
    } on CoreApiException catch (e) {
      setState(() => _error = DriverCopy.forError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final notice = context.watch<CoreSession>().notice;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 40, 24, 20),
          children: [
            const DropzyIconTile(size: 72),
            const SizedBox(height: 28),
            const Text('Dropzy Driver',
                style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800, color: DropzyColors.ink)),
            const SizedBox(height: 8),
            const Text('Sign in to start your route',
                style: TextStyle(fontSize: 16, color: DropzyColors.inkSoft)),
            const SizedBox(height: 28),
            if (notice != null) ...[
              NoticeBanner(text: notice, icon: Icons.info_outline, color: DropzyColors.warning),
              const SizedBox(height: 20),
            ],
            const Text('Mobile number',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: DropzyColors.ink)),
            const SizedBox(height: 10),
            TextField(
              controller: _mobile,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _getOtp(),
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(10),
              ],
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
              decoration: const InputDecoration(
                prefixIcon: Padding(
                  padding: EdgeInsets.only(left: 18, right: 8),
                  child: Text('+91',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: DropzyColors.ink)),
                ),
                prefixIconConstraints: BoxConstraints(minWidth: 0, minHeight: 0),
                hintText: '10-digit mobile number',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: DropzyColors.danger)),
            ],
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: (_valid && !_loading) ? _getOtp : null,
              child: _loading
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                  : const Text('Get OTP'),
            ),
          ],
        ),
      ),
    );
  }
}

/// D1 — OTP verification (`POST /auth/otp/verify`, appVariant "driver").
class CoreOtpScreen extends StatefulWidget {
  const CoreOtpScreen({super.key});
  @override
  State<CoreOtpScreen> createState() => _CoreOtpScreenState();
}

class _CoreOtpScreenState extends State<CoreOtpScreen> {
  final _otp = TextEditingController();
  final _focus = FocusNode();
  bool _loading = false;
  String? _error;
  int _resendIn = 0;
  Timer? _timer;

  int get _len => context.read<CoreSession>().challenge?.codeLength ?? 6;

  @override
  void initState() {
    super.initState();
    _otp.addListener(() => setState(() {}));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focus.requestFocus();
      _startCountdown(context.read<CoreSession>().challenge?.resendAfterSeconds ?? 30);
    });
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

  @override
  void dispose() {
    _timer?.cancel();
    _otp.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (_otp.text.length != _len || _loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final session = context.read<CoreSession>();
    final nav = Navigator.of(context);
    try {
      await session.verify(_otp.text);
      if (mounted) nav.popUntil((r) => r.isFirst);
    } on CoreApiException catch (e) {
      if (e.code == 'NOT_A_DRIVER') {
        // Login screen shows the notice; the session was logged out.
        if (mounted) nav.popUntil((r) => r.isFirst);
        return;
      }
      setState(() {
        _error = DriverCopy.forError(e);
        _otp.clear();
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resend() async {
    final session = context.read<CoreSession>();
    setState(() => _error = null);
    try {
      final c = await session.requestOtp(session.phone ?? '');
      _otp.clear();
      _startCountdown(c.resendAfterSeconds);
    } on CoreApiException catch (e) {
      setState(() => _error = DriverCopy.forError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<CoreSession>();
    final masked = session.challenge?.phoneMasked ?? '+91 ${session.phone ?? ''}';
    final len = session.challenge?.codeLength ?? 6;
    return Scaffold(
      appBar: AppBar(title: const Text('Verify OTP')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
        children: [
          Text('Enter the $len-digit code sent to $masked',
              style: const TextStyle(fontSize: 16, color: DropzyColors.inkSoft)),
          const SizedBox(height: 28),
          Stack(
            children: [
              Opacity(
                opacity: 0,
                child: TextField(
                  controller: _otp,
                  focusNode: _focus,
                  keyboardType: TextInputType.number,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(len),
                  ],
                  onChanged: (v) {
                    if (v.length == len) _verify();
                  },
                ),
              ),
              GestureDetector(
                onTap: () => _focus.requestFocus(),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(len, (i) {
                    final has = i < _otp.text.length;
                    final active = i == _otp.text.length;
                    return Container(
                      width: len > 4 ? 44 : 56,
                      height: 58,
                      margin: const EdgeInsets.symmetric(horizontal: 5),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: DropzyColors.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: active ? DropzyColors.primary : DropzyColors.line,
                            width: active ? 1.6 : 1),
                      ),
                      child: Text(has ? _otp.text[i] : '',
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                    );
                  }),
                ),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 14),
            Text(_error!, style: const TextStyle(color: DropzyColors.danger)),
          ],
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: (_otp.text.length == len && !_loading) ? _verify : null,
            child: _loading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                : const Text('Verify & Continue'),
          ),
          const SizedBox(height: 12),
          Center(
            child: TextButton(
              onPressed: (_loading || _resendIn > 0) ? null : _resend,
              child: Text(_resendIn > 0 ? 'Resend OTP in $_resendIn s' : 'Resend OTP'),
            ),
          ),
        ],
      ),
    );
  }
}
