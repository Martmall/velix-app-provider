import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:velix_core/velix_core.dart';
import '../../core/routing/routes.dart';
import '../../providers/partner_app_providers.dart';

class CreateAccountScreen extends ConsumerStatefulWidget {
  const CreateAccountScreen({super.key});

  @override
  ConsumerState<CreateAccountScreen> createState() => _CreateAccountScreenState();
}

class _CreateAccountScreenState extends ConsumerState<CreateAccountScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  CountryCode _selectedCountry = CountryCode.defaultCountry;
  bool _agreeTerms = false;
  bool _isLoading = false;

  Future<void> _pickCountryCode() async {
    final picked = await CountryCodePickerModal.show(
      context: context,
      selectedCountry: _selectedCountry,
    );
    if (picked != null && mounted) {
      setState(() => _selectedCountry = picked);
    }
  }

  Future<void> _submit() async {
    if (_formKey.currentState!.validate()) {
      if (!_agreeTerms) {
        VelixToast.showInfo(context, 'Please accept the terms and privacy policy to continue.');
        return;
      }
      setState(() => _isLoading = true);
      try {
        final rawPhone = _phoneController.text.trim();
        final formattedPhone = rawPhone.startsWith('+') ? rawPhone : '${_selectedCountry.dialCode} $rawPhone';

        final result = await ref.read(partnerAuthProvider.notifier).register(
          fullName: _nameController.text.trim(),
          email: _emailController.text.trim(),
          phone: formattedPhone,
          password: _passwordController.text,
        );

        if (!mounted) return;
        setState(() => _isLoading = false);
        if (result != null) {
          VelixToast.showSuccess(context, result.message);
          // No session yet: the account becomes usable once the emailed code is confirmed.
          context.push(AppRoutes.otpVerification, extra: result.email);
        } else {
          VelixToast.showError(
            context,
            ref.read(partnerAuthProvider).error ?? 'Partner registration failed. Please check your details.',
            title: 'Registration Failed',
          );
        }
      } catch (e) {
        if (mounted) {
          setState(() => _isLoading = false);
          final message = e.toString().replaceAll('Exception:', '').trim();
          VelixToast.showError(
            context,
            message.isNotEmpty ? message : 'Partner registration failed. Please check your details.',
            title: 'Registration Failed',
          );
        }
      }
    }
  }

  Future<void> _socialSignUp(String provider) async {
    try {
      final user = await SocialAuthModal.show(
        context: context,
        provider: provider,
        isPartner: true,
      );
      if (user != null && mounted) {
        // A Google account is already email-verified, so there is no code to confirm.
        ref.read(partnerAuthProvider.notifier).updateUser(user);
        VelixToast.showSuccess(context, 'Welcome, ${user.fullName}!', title: 'Account Connected');
        context.go(AppRoutes.partnerSetUp);
      }
    } catch (e) {
      if (mounted) VelixToast.showError(context, ApiClient.parseErrorMessage(e));
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: VelixTopBar(onBack: () => context.canPop() ? context.pop() : context.go(AppRoutes.vendorOnboarding1)),
      bottomNavigationBar: VelixDock(child: VelixButton('Create account', busy: _isLoading, onPressed: _submit)),
      body: Form(
        key: _formKey,
        child: AutofillGroup(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              const VelixPageTitle(
                'List your cars on Velix',
                subtitle: "Create your partner account. We'll email you a code to confirm it's you, then ask about your business.",
                padding: EdgeInsets.only(bottom: 24),
              ),
              VelixField(
                label: 'Your full name',
                controller: _nameController,
                textInputAction: TextInputAction.next,
                textCapitalization: TextCapitalization.words,
                autofillHints: const [AutofillHints.name],
                validator: (v) => (v ?? '').trim().length < 2 ? 'Enter your full name' : null,
              ),
              const SizedBox(height: 16),
              VelixField(
                label: 'Email',
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                validator: (v) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch((v ?? '').trim()) ? null : 'Enter a valid email',
              ),
              const SizedBox(height: 16),
              VelixField(
                label: 'Phone number',
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.telephoneNumberNational],
                hint: '801 234 5678',
                prefix: GestureDetector(
                  onTap: _pickCountryCode,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text('${_selectedCountry.dialCode} ▾', style: text.titleSmall!.copyWith(fontSize: 15)),
                  ),
                ),
                validator: (v) => (v ?? '').replaceAll(RegExp(r'\D'), '').length < 7 ? 'Enter your phone number' : null,
              ),
              const SizedBox(height: 16),
              VelixField(
                label: 'Password',
                controller: _passwordController,
                password: true,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.newPassword],
                helper: 'At least 8 characters',
                validator: (v) => (v ?? '').length < 8 ? 'Use at least 8 characters' : null,
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Checkbox(value: _agreeTerms, onChanged: (v) => setState(() => _agreeTerms = v ?? false)),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text('I agree to the ', style: text.bodyMedium),
                          InkWell(
                            onTap: () => LegalTermsModal.showTermsOfService(context),
                            child: Text('terms', style: text.bodyMedium!.copyWith(color: scheme.secondary, fontWeight: FontWeight.w700)),
                          ),
                          Text(' and ', style: text.bodyMedium),
                          InkWell(
                            onTap: () => LegalTermsModal.showPrivacyPolicy(context),
                            child: Text('privacy policy', style: text.bodyMedium!.copyWith(color: scheme.secondary, fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const VelixOrDivider('or'),
              const SizedBox(height: 16),
              VelixButton.outlined('Continue with Google', onPressed: _isLoading ? null : () => _socialSignUp('google')),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('Already a partner?', style: text.bodyMedium!.copyWith(color: scheme.onSurfaceVariant)),
                  VelixButton.quiet('Sign in', onPressed: () => context.pushReplacement(AppRoutes.partnerSignIn)),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Want to rent a car instead? Use the Velix app.',
                textAlign: TextAlign.center,
                style: text.bodySmall!.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
