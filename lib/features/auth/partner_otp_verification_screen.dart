import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:velix_core/velix_core.dart';
import '../../core/routing/routes.dart';
import '../../providers/partner_app_providers.dart';

/// Confirms the 6-digit code the backend emails after registration. Confirming it is what
/// creates the first session (register itself returns no tokens).
class PartnerOtpVerificationScreen extends ConsumerStatefulWidget {
  final String? email;
  const PartnerOtpVerificationScreen({super.key, this.email});

  @override
  ConsumerState<PartnerOtpVerificationScreen> createState() => _PartnerOtpVerificationScreenState();
}

class _PartnerOtpVerificationScreenState extends ConsumerState<PartnerOtpVerificationScreen> {
  final _code = TextEditingController();
  String get _otp => _code.text;
  bool _isLoading = false;
  int _countdown = 59;
  Timer? _timer;

  bool get _canResend => _countdown == 0;
  String get _email => widget.email?.trim() ?? '';

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _countdown = 59);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      if (_countdown > 0) {
        setState(() => _countdown--);
      } else {
        t.cancel();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  Future<void> _resendCode() async {
    if (!_canResend || _email.isEmpty) return;
    _startTimer();
    final notifier = ref.read(partnerAuthProvider.notifier);
    final ok = await notifier.resendVerificationEmail(_email);
    if (!mounted) return;
    if (ok) {
      VelixToast.showSuccess(context, 'A new code has been sent to $_email');
    } else {
      VelixToast.showError(context, ref.read(partnerAuthProvider).error ?? 'Could not resend the code.');
    }
  }

  Future<void> _verifyCode() async {
    if (_email.isEmpty) {
      VelixToast.showError(context, 'Please create your account again to get a new code.');
      return;
    }
    if (_otp.length < 6) {
      VelixToast.showInfo(context, 'Please enter the full 6-digit code.');
      return;
    }
    setState(() => _isLoading = true);
    final ok = await ref.read(partnerAuthProvider.notifier).verifyRegistration(_email, _otp);
    if (!mounted) return;
    setState(() => _isLoading = false);
    if (ok) {
      VelixToast.showSuccess(context, 'Email verified. Welcome to Velix!');
      context.go(AppRoutes.partnerSetUp);
    } else {
      VelixToast.showError(context, ref.read(partnerAuthProvider).error ?? 'Invalid code. Please try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: VelixTopBar(onBack: () => context.canPop() ? context.pop() : context.go(AppRoutes.createAccount)),
      bottomNavigationBar: VelixDock(child: VelixButton('Confirm', busy: _isLoading, onPressed: _verifyCode)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          VelixPageTitle(
            'Check your email',
            subtitle: _email.isEmpty ? 'Enter the 6-digit code we sent you.' : 'Enter the 6-digit code we sent to $_email.',
            padding: const EdgeInsets.only(bottom: 24),
          ),
          VelixCodeField(controller: _code, onCompleted: (_) => _verifyCode()),
          const SizedBox(height: 16),
          Center(
            child: _canResend
                ? VelixButton.quiet('Send a new code', onPressed: _resendCode)
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Send a new code in ', style: text.bodyMedium!.copyWith(color: scheme.onSurfaceVariant)),
                      VelixNum('0:${_countdown.toString().padLeft(2, '0')}', style: text.bodyMedium!.copyWith(color: scheme.onSurfaceVariant)),
                    ],
                  ),
          ),
          const SizedBox(height: 8),
          Text("Can't find it? Check your spam folder.", textAlign: TextAlign.center, style: text.bodySmall!.copyWith(color: scheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}
