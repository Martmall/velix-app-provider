// Account: the partner's business and its verification, personal details, the bank account
// payouts go to, settings (night mode, fingerprint sign-in), help and disputes, signing out.
// Only controls that do something are here.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:velix_core/velix_core.dart';

import '../../core/routing/routes.dart';
import '../../providers/partner_app_providers.dart';
import '../../shared/formats.dart';
import 'bank_account_sheet.dart';
import 'edit_personal_details_sheet.dart';

class PartnerProfileScreen extends ConsumerStatefulWidget {
  const PartnerProfileScreen({super.key});

  @override
  ConsumerState<PartnerProfileScreen> createState() => _PartnerProfileScreenState();
}

class _PartnerProfileScreenState extends ConsumerState<PartnerProfileScreen> {
  bool _fingerprint = false;

  @override
  void initState() {
    super.initState();
    BiometricAuthService.isBiometricEnabled().then((on) {
      if (mounted) setState(() => _fingerprint = on);
    }).catchError((_) {});
  }

  Future<void> _toggleFingerprint(UserModel user, bool enable) async {
    if (enable) {
      final ok = await BiometricAuthService.authenticate(
        context: context,
        title: 'Turn on fingerprint sign-in',
        localizedReason: 'Scan your fingerprint to sign in to Velix Partner on this phone',
        actionName: 'Turn on',
      );
      if (!ok || !mounted) return;
      await BiometricAuthService.registerBiometrics(email: user.email, fullName: user.fullName, role: 'partner');
      if (!mounted) return;
      setState(() => _fingerprint = true);
      VelixToast.showSuccess(context, 'Fingerprint sign-in is on for this phone.');
    } else {
      await BiometricAuthService.disableBiometrics();
      if (!mounted) return;
      setState(() => _fingerprint = false);
      VelixToast.showSuccess(context, 'Fingerprint sign-in is off.');
    }
  }

  Future<void> _signOut() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text("You won't get booking requests on this phone until you sign in again."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Theme.of(ctx).colorScheme.error),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    await ref.read(partnerAuthProvider.notifier).signOut();
    if (mounted) context.go(AppRoutes.partnerSignIn);
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(partnerAuthProvider).user;
    if (user == null) {
      return Scaffold(
        appBar: const VelixTopBar(title: 'Account'),
        body: Center(
          child: VelixStatePanel(
            icon: Icons.person_outline_rounded,
            title: 'Signed out',
            action: 'Sign in',
            onAction: () => context.go(AppRoutes.partnerSignIn),
          ),
        ),
      );
    }
    final verification = ref.watch(partnerVerificationProvider).valueOrNull;
    final night = ref.watch(appThemeModeProvider) == ThemeMode.dark;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final business = (user.businessName ?? '').trim();

    return Scaffold(
      appBar: const VelixTopBar(title: 'Account'),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          VelixGroup(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    VelixAvatar(name: user.fullName, imageUrl: user.avatarUrl, size: 56),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(business.isEmpty ? user.fullName : business, style: text.titleMedium!.copyWith(fontWeight: FontWeight.w800)),
                          if (business.isNotEmpty) Text(user.fullName, style: text.bodySmall!.copyWith(color: scheme.onSurfaceVariant)),
                          Text(user.email, maxLines: 1, overflow: TextOverflow.ellipsis, style: text.bodySmall!.copyWith(color: scheme.onSurfaceVariant)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Business verification: what lets the partner's cars go live.
          if (verification == null)
            const SizedBox.shrink()
          else if (verification.isApproved)
            const VelixBanner(tone: BannerTone.success, icon: Icons.verified_outlined, title: 'Business verified', body: 'Your cars can go live once each listing is approved.')
          else if (verification.isPending)
            const VelixBanner(
              tone: BannerTone.neutral,
              icon: Icons.hourglass_top_rounded,
              title: 'Business documents in review',
              body: "We'll tell you when they're checked.",
            )
          else
            VelixBanner(
              tone: verification.isRejected ? BannerTone.alert : BannerTone.warning,
              icon: verification.isRejected ? Icons.error_outline_rounded : Icons.business_outlined,
              title: verification.isRejected ? "Your documents weren't accepted" : 'Verify your business',
              body: verification.isRejected
                  ? (verification.rejectionReason ?? 'Send them again.')
                  : 'Send your CAC registration so your cars can go live.',
              trailing: VelixButton.quiet(verification.isRejected ? 'Send again' : 'Start', onPressed: () => context.push(AppRoutes.partnerSetUp)),
            ),

          VelixSection(
            title: 'Details',
            padChild: false,
            child: VelixGroup(
              children: [
                VelixRow(
                  icon: Icons.person_outline_rounded,
                  title: 'Personal details',
                  subtitle: user.phone.isEmpty ? 'Name and phone' : '${user.fullName} · ${user.phone}',
                  onTap: () => EditPersonalDetailsSheet.show(context),
                ),
                VelixRow(
                  icon: Icons.account_balance_outlined,
                  title: 'Bank account for payouts',
                  subtitle: (user.accountNumber ?? '').isEmpty ? 'Not added yet' : '${user.bankName ?? 'Bank'} ${maskedAccount(user.accountNumber)}',
                  onTap: () => BankAccountSheet.show(context),
                ),
              ],
            ),
          ),
          VelixSection(
            title: 'Settings',
            padChild: false,
            child: VelixGroup(
              children: [
                VelixRow(
                  icon: Icons.dark_mode_outlined,
                  title: 'Night mode',
                  trailing: Switch(
                    value: night,
                    onChanged: (on) => ref.read(appThemeModeProvider.notifier).state = on ? ThemeMode.dark : ThemeMode.light,
                  ),
                ),
                VelixRow(
                  icon: Icons.fingerprint_rounded,
                  title: 'Fingerprint sign-in',
                  subtitle: 'On this phone only',
                  trailing: Switch(value: _fingerprint, onChanged: (on) => _toggleFingerprint(user, on)),
                ),
              ],
            ),
          ),
          VelixSection(
            title: 'Help',
            padChild: false,
            child: VelixGroup(
              children: [
                VelixRow(
                  icon: Icons.support_agent_rounded,
                  title: 'Support and disputes',
                  subtitle: 'Message Velix or claim for damage or late returns',
                  onTap: () => context.push(AppRoutes.supportDisputes),
                ),
                VelixRow(icon: Icons.logout_rounded, title: 'Sign out', destructive: true, chevron: false, onTap: _signOut),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
