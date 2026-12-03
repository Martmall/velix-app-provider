// Support and disputes: raise a dispute on a booking (damage, late return, fines...), see the
// partner's disputes and their status, or message Velix support about anything else.
// (The full dispute flow with return evidence comes with the return handover.)
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:velix_core/velix_core.dart';

import '../../providers/partner_app_providers.dart';
import '../../shared/formats.dart';

const _reasons = ['Vehicle Damage', 'Late Return Penalty', 'Traffic Fine / Toll Charge', 'Fuel Refill Fee', 'Cleanliness / Detailing Fee'];

class SupportDisputesScreen extends ConsumerStatefulWidget {
  const SupportDisputesScreen({super.key});

  @override
  ConsumerState<SupportDisputesScreen> createState() => _SupportDisputesScreenState();
}

class _SupportDisputesScreenState extends ConsumerState<SupportDisputesScreen> {
  final _subject = TextEditingController();
  final _message = TextEditingController();
  bool _sending = false;
  bool _loading = true;
  final List<DisputeModel> _disputes = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _subject.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final list = await ref.read(supportRepoProvider).getMyDisputes();
      if (mounted) setState(() => _disputes..clear()..addAll(list));
    } catch (_) {
      // The list stays empty; raising a dispute still works.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _send() async {
    final message = _message.text.trim();
    if (message.isEmpty) {
      VelixToast.showInfo(context, 'Write your message first.');
      return;
    }
    setState(() => _sending = true);
    try {
      await ref.read(supportRepoProvider).createSupportTicket(
            subject: _subject.text.trim().isNotEmpty ? _subject.text.trim() : 'Partner support request',
            category: 'Partner Inquiry',
            description: message,
          );
      if (!mounted) return;
      _message.clear();
      _subject.clear();
      VelixToast.showSuccess(context, "Sent. We'll reply by email or in the app.");
    } catch (e) {
      if (mounted) VelixToast.showError(context, ApiClient.parseErrorMessage(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _newDispute(List<BookingModel> bookings) async {
    if (bookings.isEmpty) {
      VelixToast.showInfo(context, 'Disputes are raised on a booking. Use the message form for anything else.');
      return;
    }
    final dispute = await showModalBottomSheet<DisputeModel>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _DisputeSheet(bookings: bookings),
    );
    if (dispute != null && mounted) {
      setState(() => _disputes.insert(0, dispute));
      VelixToast.showSuccess(context, 'Dispute raised. Velix support will review it.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final bookings = (ref.watch(partnerBookingsProvider).valueOrNull ?? const <BookingModel>[])
        .where((b) => b.status == BookingStatus.completed || b.status == BookingStatus.active)
        .toList();
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: const VelixTopBar(title: 'Support and disputes'),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          VelixSection(
            title: 'Disputes',
            action: 'Raise a dispute',
            onAction: () => _newDispute(bookings),
            padChild: false,
            child: _loading
                ? const VelixListSkeleton(rows: 1)
                : _disputes.isEmpty
                    ? const VelixGroup(children: [
                        VelixRow(
                          icon: Icons.gavel_rounded,
                          title: 'No disputes',
                          subtitle: 'If a rental ends with damage, a late return or unpaid charges, raise it here.',
                        ),
                      ])
                    : VelixGroup(
                        children: [
                          for (final d in _disputes)
                            VelixRow(
                              title: d.reason,
                              subtitle: '${d.carName} · ${shortDate(d.createdAt)}',
                              trailing: VelixTag(
                                switch (d.status) {
                                  DisputeStatus.pending => 'Open',
                                  DisputeStatus.underReview => 'In review',
                                  DisputeStatus.resolved => 'Resolved',
                                  DisputeStatus.rejected => 'Closed',
                                },
                                tone: switch (d.status) {
                                  DisputeStatus.resolved => VelixTagTone.success,
                                  DisputeStatus.underReview => VelixTagTone.brand,
                                  _ => VelixTagTone.neutral,
                                },
                              ),
                            ),
                        ],
                      ),
          ),
          VelixSection(
            title: 'Message Velix support',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('For anything else: payouts, listings, a customer. We reply by email or in the app.',
                    style: text.bodySmall!.copyWith(color: scheme.onSurfaceVariant)),
                const SizedBox(height: 12),
                VelixField(label: 'Subject (optional)', controller: _subject, textCapitalization: TextCapitalization.sentences),
                const SizedBox(height: 12),
                VelixField(label: 'Message', controller: _message, maxLines: 5, textCapitalization: TextCapitalization.sentences),
                const SizedBox(height: 16),
                VelixButton('Send message', busy: _sending, onPressed: _send),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DisputeSheet extends ConsumerStatefulWidget {
  const _DisputeSheet({required this.bookings});

  final List<BookingModel> bookings;

  @override
  ConsumerState<_DisputeSheet> createState() => _DisputeSheetState();
}

class _DisputeSheetState extends ConsumerState<_DisputeSheet> {
  late BookingModel _booking = widget.bookings.first;
  String _reason = _reasons.first;
  final _details = TextEditingController();
  final _amount = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _details.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_details.text.trim().length < 10) {
      VelixToast.showInfo(context, 'Describe what happened.');
      return;
    }
    final amount = double.tryParse(_amount.text.trim());
    // The dispute API has no amount field; the claim travels in the description.
    final description = [
      _details.text.trim(),
      if (amount != null && amount > 0) 'Claimed amount: ₦${amount.toStringAsFixed(0)}',
    ].join('\n');
    setState(() => _busy = true);
    try {
      final dispute = await ref.read(supportRepoProvider).createDispute(bookingId: _booking.id, reason: _reason, description: description);
      if (mounted) Navigator.pop(context, dispute);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      VelixToast.showError(context, ApiClient.parseErrorMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom + MediaQuery.paddingOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Raise a dispute', style: text.titleLarge),
            const SizedBox(height: 16),
            Text('Booking', style: text.labelMedium),
            const SizedBox(height: 6),
            DropdownButtonFormField<BookingModel>(
              initialValue: _booking,
              isExpanded: true,
              items: [
                for (final b in widget.bookings)
                  DropdownMenuItem(value: b, child: Text('${bookingReference(b.id)} · ${b.carName}', overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (b) => setState(() => _booking = b ?? _booking),
            ),
            const SizedBox(height: 16),
            Text('What is it about?', style: text.labelMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [for (final r in _reasons) ChoiceChip(label: Text(r), selected: r == _reason, onSelected: (_) => setState(() => _reason = r))],
            ),
            const SizedBox(height: 16),
            VelixField(label: 'What happened', controller: _details, maxLines: 4, textCapitalization: TextCapitalization.sentences),
            const SizedBox(height: 12),
            VelixField(
              label: 'Amount you are claiming (₦, optional)',
              controller: _amount,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            ),
            const SizedBox(height: 20),
            VelixButton('Raise dispute', busy: _busy, onPressed: _submit),
          ],
        ),
      ),
    );
  }
}
