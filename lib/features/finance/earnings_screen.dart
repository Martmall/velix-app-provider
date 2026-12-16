// Earnings: the partner's balance (their share of earned bookings, less payouts), the bank
// account it's paid to, payout history (Velix's scheduled payouts and withdrawals they asked
// for), and a withdrawal request for money they want before the next payout.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:velix_core/velix_core.dart';

import '../../providers/partner_app_providers.dart';
import '../../shared/formats.dart';
import '../profile/bank_account_sheet.dart';

class EarningsScreen extends ConsumerWidget {
  const EarningsScreen({super.key});

  Future<void> _withdraw(BuildContext context, WidgetRef ref, double balance) async {
    final user = ref.read(partnerAuthProvider).user;
    // Paid to the saved payout account; the API refuses without one.
    if (user?.accountNumber?.isNotEmpty != true) {
      VelixToast.showInfo(context, 'Add the bank account to pay you first.');
      await BankAccountSheet.show(context);
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _WithdrawSheet(balance: balance, bank: '${user!.bankName ?? 'Bank'} ${maskedAccount(user.accountNumber)}'),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(partnerAuthProvider).user;
    final balanceAsync = ref.watch(partnerBalanceProvider);
    final historyAsync = ref.watch(partnerWalletProvider);
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final balance = balanceAsync.valueOrNull?.balance ?? 0;
    final hasBank = (user?.accountNumber ?? '').isNotEmpty;

    return Scaffold(
      body: Column(
        children: [
          const VelixHeaderBand('Earnings'),
          Expanded(
            child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(partnerBalanceProvider);
            ref.invalidate(partnerWalletProvider);
          },
          child: ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              const SizedBox(height: 16),
              VelixGroup(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Your balance', style: text.labelMedium!.copyWith(color: scheme.onSurfaceVariant)),
                        const SizedBox(height: 6),
                        balanceAsync.isLoading && balanceAsync.valueOrNull == null
                            ? const VelixSkeleton(height: 34, width: 160)
                            : VelixNum(formatNaira(balance), style: text.headlineMedium, weight: FontWeight.w700),
                        const SizedBox(height: 8),
                        Text(
                          'Your share of each booking is added once the rental is earned. Velix pays your balance out in scheduled payouts.',
                          style: text.bodySmall!.copyWith(color: scheme.onSurfaceVariant),
                        ),
                        const SizedBox(height: 16),
                        VelixButton.outlined(
                          'Withdraw now',
                          onPressed: balance > 0 ? () => _withdraw(context, ref, balance) : null,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              VelixSection(
                title: 'Paid to',
                padChild: false,
                child: VelixGroup(
                  children: [
                    hasBank
                        ? VelixRow(
                            icon: Icons.account_balance_outlined,
                            title: '${user!.bankName ?? 'Bank'} ${maskedAccount(user.accountNumber)}',
                            subtitle: user.accountName,
                            trailing: VelixButton.quiet('Change', onPressed: () => BankAccountSheet.show(context)),
                          )
                        : VelixRow(
                            icon: Icons.account_balance_outlined,
                            title: 'Add your bank account',
                            subtitle: "Payouts can't be sent until you do",
                            onTap: () => BankAccountSheet.show(context),
                          ),
                  ],
                ),
              ),
              VelixSection(
                title: 'Payouts',
                padChild: false,
                child: historyAsync.when(
                  loading: () => const VelixListSkeleton(rows: 2),
                  error: (e, _) => VelixStatePanel.error(message: ApiClient.parseErrorMessage(e), onRetry: () => ref.invalidate(partnerWalletProvider)),
                  data: (items) => items.isEmpty
                      ? const VelixStatePanel(
                          icon: Icons.payments_outlined,
                          title: 'No payouts yet',
                          message: 'Each payout to your bank shows here, with its status.',
                        )
                      : VelixGroup(
                          children: [
                            for (final t in items)
                              VelixRow(
                                icon: t.title == 'Scheduled payout' ? Icons.event_repeat_rounded : Icons.call_received_rounded,
                                title: t.title,
                                subtitle: '${shortDate(t.timestamp)} · ${t.status}',
                                trailing: VelixNum(
                                  formatNaira(t.amount),
                                  style: text.titleSmall!.copyWith(
                                    color: t.status == 'Rejected' || t.status == 'Back on your balance' ? scheme.onSurfaceVariant : scheme.onSurface,
                                    decoration: t.status == 'Rejected' ? TextDecoration.lineThrough : null,
                                  ),
                                  weight: FontWeight.w700,
                                ),
                              ),
                          ],
                        ),
                ),
              ),
            ],
          ),
        ),
          ),
        ],
      ),
    );
  }
}

class _WithdrawSheet extends ConsumerStatefulWidget {
  const _WithdrawSheet({required this.balance, required this.bank});

  final double balance;
  final String bank;

  @override
  ConsumerState<_WithdrawSheet> createState() => _WithdrawSheetState();
}

class _WithdrawSheetState extends ConsumerState<_WithdrawSheet> {
  final _amount = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final amount = double.tryParse(_amount.text.replaceAll(',', '').trim());
    if (amount == null || amount <= 0) {
      VelixToast.showInfo(context, 'Enter how much to withdraw.');
      return;
    }
    if (amount > widget.balance) {
      VelixToast.showInfo(context, "That's more than your balance of ${formatNaira(widget.balance)}.");
      return;
    }
    setState(() => _busy = true);
    final ok = await ref.read(partnerAuthProvider.notifier).requestPayout(amount: amount);
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      ref.invalidate(partnerWalletProvider);
      ref.invalidate(partnerBalanceProvider);
      Navigator.pop(context);
      VelixToast.showSuccess(context, 'Withdrawal of ${formatNaira(amount)} requested. Velix pays it once it is approved.');
    } else {
      VelixToast.showError(context, ref.read(partnerAuthProvider).error ?? "The request didn't go through.");
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom + MediaQuery.paddingOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Withdraw', style: text.titleLarge),
          const SizedBox(height: 4),
          Text('To ${widget.bank}. Velix approves withdrawals before paying them.', style: text.bodySmall!.copyWith(color: scheme.onSurfaceVariant)),
          const SizedBox(height: 16),
          VelixField(
            label: 'Amount (₦)',
            controller: _amount,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            helper: 'Up to ${formatNaira(widget.balance)}',
          ),
          const SizedBox(height: 8),
          VelixButton.quiet('Withdraw everything', onPressed: () => _amount.text = widget.balance.truncate().toString()),
          const SizedBox(height: 8),
          VelixButton('Request withdrawal', busy: _busy, onPressed: _submit),
        ],
      ),
    );
  }
}
