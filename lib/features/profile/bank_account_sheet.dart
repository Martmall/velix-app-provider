// The payout account: the partner picks their bank and types the 10-digit account number; the
// bank's own name for the account appears, and only then can it be saved. The server checks it
// again on save (velix-web finance.service.ts updateBankDetails), so payouts can't go to a
// mistyped or made-up account.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:velix_core/velix_core.dart';

import '../../providers/partner_app_providers.dart';

class BankAccountSheet extends ConsumerStatefulWidget {
  const BankAccountSheet({super.key});

  static Future<void> show(BuildContext context) => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => const BankAccountSheet(),
      );

  @override
  ConsumerState<BankAccountSheet> createState() => _BankAccountSheetState();
}

class _BankAccountSheetState extends ConsumerState<BankAccountSheet> {
  Bank? _bank;
  final _number = TextEditingController();
  BankDetails? _confirmed;
  String? _problem;
  bool _checking = false;
  bool _saving = false;
  int _lookup = 0;

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  Future<void> _pickBank(List<Bank> banks) async {
    final picked = await showModalBottomSheet<Bank>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _BankPicker(banks: banks),
    );
    if (picked != null && mounted) {
      setState(() => _bank = picked);
      _check();
    }
  }

  /// Looks the name up once a bank is chosen and all 10 digits are in.
  Future<void> _check() async {
    final bank = _bank;
    final number = _number.text.trim();
    setState(() {
      _confirmed = null;
      _problem = null;
    });
    if (bank == null || number.length != 10) return;
    final ticket = ++_lookup;
    setState(() => _checking = true);
    try {
      final details = await ref.read(paymentRepoProvider).resolveBankAccount(bankCode: bank.code, accountNumber: number);
      if (!mounted || ticket != _lookup) return;
      setState(() => _confirmed = details);
    } catch (e) {
      if (!mounted || ticket != _lookup) return;
      setState(() => _problem = ApiClient.parseErrorMessage(e));
    } finally {
      if (mounted && ticket == _lookup) setState(() => _checking = false);
    }
  }

  Future<void> _save() async {
    final d = _confirmed;
    if (d == null) return;
    setState(() => _saving = true);
    final ok = await ref.read(partnerAuthProvider.notifier).updateBankDetails(
          bankName: d.bankName,
          bankCode: d.bankCode,
          accountNumber: d.accountNumber,
          accountName: d.accountName,
        );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      Navigator.pop(context);
      VelixToast.showSuccess(context, 'Payout account confirmed and saved.');
    } else {
      VelixToast.showError(context, ref.read(partnerAuthProvider).error ?? "Couldn't save the account.");
    }
  }

  @override
  Widget build(BuildContext context) {
    final banks = ref.watch(banksProvider);
    final user = ref.watch(partnerAuthProvider).user;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final v = VelixColors.of(context);

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom + MediaQuery.paddingOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Payout account', style: text.titleLarge),
            const SizedBox(height: 4),
            Text(
              (user?.accountNumber ?? '').isEmpty
                  ? 'Where Velix sends your money. The bank confirms the account name before it is saved.'
                  : 'Now: ${user!.bankName ?? 'Bank'} ••${user.accountNumber!.substring(user.accountNumber!.length - 4)} (${user.accountName ?? ''}).',
              style: text.bodySmall!.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            Text('Bank', style: text.labelMedium!.copyWith(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 6),
            banks.when(
              loading: () => const VelixSkeleton(height: 52),
              error: (e, _) => VelixBanner(
                tone: BannerTone.alert,
                icon: Icons.error_outline_rounded,
                title: "Couldn't load the banks",
                body: ApiClient.parseErrorMessage(e),
                trailing: VelixButton.quiet('Retry', onPressed: () => ref.invalidate(banksProvider)),
              ),
              data: (list) => Material(
                color: scheme.surfaceContainerLowest,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(VelixRadius.control), side: BorderSide(color: scheme.outlineVariant)),
                child: InkWell(
                  borderRadius: BorderRadius.circular(VelixRadius.control),
                  onTap: () => _pickBank(list),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                    child: Row(
                      children: [
                        Icon(Icons.account_balance_outlined, size: 20, color: scheme.onSurfaceVariant),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _bank?.name ?? 'Choose your bank',
                            style: text.titleSmall!.copyWith(fontSize: 15, color: _bank == null ? scheme.onSurfaceVariant : scheme.onSurface),
                          ),
                        ),
                        Icon(Icons.expand_more_rounded, color: scheme.onSurfaceVariant),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            VelixField(
              label: 'Account number',
              controller: _number,
              keyboardType: TextInputType.number,
              hint: '10 digits',
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
              onChanged: (_) => _check(),
            ),
            const SizedBox(height: 16),
            if (_checking)
              Row(
                children: [
                  const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                  const SizedBox(width: 12),
                  Text('Checking with the bank…', style: text.bodyMedium!.copyWith(color: scheme.onSurfaceVariant)),
                ],
              )
            else if (_confirmed != null)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: v.successContainer, borderRadius: BorderRadius.circular(VelixRadius.control)),
                child: Row(
                  children: [
                    Icon(Icons.verified_rounded, color: v.onSuccessContainer),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_confirmed!.accountName, style: text.titleSmall!.copyWith(fontSize: 15, color: v.onSuccessContainer)),
                          Text('Name confirmed by ${_confirmed!.bankName}', style: text.bodySmall!.copyWith(color: v.onSuccessContainer)),
                        ],
                      ),
                    ),
                  ],
                ),
              )
            else if (_problem != null)
              VelixBanner(tone: BannerTone.alert, icon: Icons.error_outline_rounded, title: _problem!)
            else
              Text('The account name appears here once the bank confirms it.', style: text.bodySmall!.copyWith(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 8),
            if (_confirmed != null)
              Text(
                'Is this your business or your name? Payouts go only to this account.',
                style: text.bodySmall!.copyWith(color: scheme.onSurfaceVariant),
              ),
            const SizedBox(height: 16),
            VelixButton('Save payout account', busy: _saving, onPressed: _confirmed == null ? null : _save),
          ],
        ),
      ),
    );
  }
}

class _BankPicker extends StatefulWidget {
  const _BankPicker({required this.banks});

  final List<Bank> banks;

  @override
  State<_BankPicker> createState() => _BankPickerState();
}

class _BankPickerState extends State<_BankPicker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final shown = widget.banks.where((b) => b.name.toLowerCase().contains(_q.toLowerCase())).toList();
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.75,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              autofocus: true,
              onChanged: (v) => setState(() => _q = v),
              decoration: const InputDecoration(hintText: 'Search banks', prefixIcon: Icon(Icons.search_rounded, size: 20)),
            ),
          ),
          Expanded(
            child: shown.isEmpty
                ? const VelixStatePanel(icon: Icons.search_off_rounded, title: 'No bank by that name')
                : ListView.builder(
                    itemCount: shown.length,
                    itemBuilder: (_, i) => ListTile(title: Text(shown[i].name), onTap: () => Navigator.pop(context, shown[i])),
                  ),
          ),
        ],
      ),
    );
  }
}
