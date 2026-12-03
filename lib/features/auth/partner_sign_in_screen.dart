import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:velix_core/velix_core.dart';
import '../../core/routing/routes.dart';
import '../../providers/partner_app_providers.dart';

class PartnerSignInScreen extends ConsumerStatefulWidget {
  const PartnerSignInScreen({super.key});

  @override
  ConsumerState<PartnerSignInScreen> createState() => _PartnerSignInScreenState();
}

class _PartnerSignInScreenState extends ConsumerState<PartnerSignInScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;
  bool _biometricsEnabled = false;

  @override
  void initState() {
    super.initState();
    _checkBiometrics();
  }

  Future<void> _checkBiometrics() async {
    final enabled = await BiometricAuthService.isBiometricEnabled();
    final enrolledEmail = await BiometricAuthService.getEnrolledUserEmail();
    if (mounted) {
      setState(() {
        _biometricsEnabled = enabled && enrolledEmail != null && enrolledEmail.isNotEmpty;
      });
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_formKey.currentState!.validate()) {
      setState(() => _isLoading = true);
      try {
        final success = await ref.read(partnerAuthProvider.notifier).signIn(
          _emailController.text.trim(),
          _passwordController.text,
        );
        if (success && mounted) {
          setState(() => _isLoading = false);
          final user = ref.read(partnerAuthProvider).user;
          VelixToast.showSuccess(context, 'Welcome back, ${user?.fullName ?? 'partner'}.');
          context.go(AppRoutes.partnerHome);
        } else if (mounted) {
          setState(() => _isLoading = false);
          final msg = ref.read(partnerAuthProvider).error ?? 'Invalid partner email or password.';
          VelixToast.showError(context, msg, title: 'Sign In Failed');
          // Registered but never confirmed the emailed code: send a fresh one and go confirm it.
          if (msg.toLowerCase().contains('verify your email')) {
            final email = _emailController.text.trim();
            await ref.read(partnerAuthProvider.notifier).resendVerificationEmail(email);
            if (mounted) context.push(AppRoutes.otpVerification, extra: email);
          }
        }
      } catch (e) {
        if (mounted) {
          setState(() => _isLoading = false);
          final message = e.toString().replaceAll('Exception:', '').trim();
          VelixToast.showError(
            context,
            message.isNotEmpty ? message : 'Invalid partner email or password.',
            title: 'Sign In Failed',
          );
        }
      }
    }
  }

  Future<void> _googleSignIn() async {
    setState(() => _isLoading = true);
    final ok = await ref.read(partnerAuthProvider.notifier).signInWithGoogle();
    if (!mounted) return;
    setState(() => _isLoading = false);
    if (ok) {
      context.go(AppRoutes.partnerHome);
    } else {
      VelixToast.showError(context, ref.read(partnerAuthProvider).error ?? 'Google sign-in failed.', title: 'Sign In Failed');
    }
  }

  Future<void> _handleBiometricSignIn() async {
    final isEnabled = await BiometricAuthService.isBiometricEnabled();
    final enrolledEmail = await BiometricAuthService.getEnrolledUserEmail();
    final enrolledName = await BiometricAuthService.getEnrolledUserName();

    if (!mounted) return;

    if (!isEnabled || enrolledEmail == null || enrolledEmail.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Fingerprint sign-in is off on this phone. Sign in with your password, then turn it on in Account.'),
          duration: Duration(seconds: 4),
        ),
      );
      return;
    }

    final success = await BiometricAuthService.authenticate(
      context: context,
      title: 'Sign in with your fingerprint',
      localizedReason: 'Sign in as $enrolledEmail',
      actionName: 'Sign in as ${enrolledName ?? enrolledEmail}',
    );

    if (!success || !mounted) return;

    // Biometrics only unlock a session already stored on this device; they never stand in for
    // the password. No stored (or a revoked) session means a normal sign-in is needed.
    await ref.read(partnerAuthProvider.notifier).refreshUser();
    if (!mounted) return;
    final partner = ref.read(partnerAuthProvider).user;
    if (partner != null && partner.email.toLowerCase() == enrolledEmail.toLowerCase()) {
      context.go(AppRoutes.partnerHome);
    } else {
      VelixToast.showInfo(context, 'Your session has expired. Please sign in with your password.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: VelixTopBar(onBack: () => context.canPop() ? context.pop() : context.go(AppRoutes.vendorOnboarding1)),
      bottomNavigationBar: VelixDock(child: VelixButton('Sign in', busy: _isLoading, onPressed: _submit)),
      body: Form(
        key: _formKey,
        child: AutofillGroup(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              const VelixPageTitle('Welcome back', subtitle: 'Sign in to answer requests and manage your cars.', padding: EdgeInsets.only(bottom: 24)),
              VelixField(
                label: 'Email',
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                validator: (v) => (v ?? '').trim().contains('@') ? null : 'Enter your email',
              ),
              const SizedBox(height: 16),
              VelixField(
                label: 'Password',
                controller: _passwordController,
                password: true,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.password],
                onSubmitted: (_) => _submit(),
                validator: (v) => (v ?? '').isEmpty ? 'Enter your password' : null,
              ),
              if (_biometricsEnabled) ...[
                const SizedBox(height: 16),
                VelixButton.outlined('Use fingerprint', icon: Icons.fingerprint_rounded, onPressed: _isLoading ? null : _handleBiometricSignIn),
              ],
              const SizedBox(height: 24),
              const VelixOrDivider('or'),
              const SizedBox(height: 16),
              VelixButton.outlined('Continue with Google', onPressed: _isLoading ? null : _googleSignIn),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('New partner?', style: text.bodyMedium!.copyWith(color: scheme.onSurfaceVariant)),
                  VelixButton.quiet('Create an account', onPressed: () => context.pushReplacement(AppRoutes.createAccount)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
