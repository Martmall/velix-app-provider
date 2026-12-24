import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:velix_core/velix_core.dart';

import '../../core/routing/routes.dart';
import '../../providers/partner_app_providers.dart';
import 'booking_driver_strip.dart';

/// The partner's bookings, by what needs doing (backend booking-states.ts):
///   - Requests: waiting for the partner's answer, with the time left; accept or decline.
///   - Awaiting payment: accepted; the customer has a short hold to pay.
///   - Upcoming: paid and confirmed; hand the car over at pickup.
///   - On trip / Past.
/// Each booking is a compact claim ticket (DESIGN.md). Opens on Requests when any are waiting.
class PartnerBookingsScreen extends ConsumerStatefulWidget {
  const PartnerBookingsScreen({super.key});

  @override
  ConsumerState<PartnerBookingsScreen> createState() => _PartnerBookingsScreenState();
}

enum _Tab { requests, awaitingPayment, upcoming, onTrip, past }

extension on _Tab {
  String get label => switch (this) {
        _Tab.requests => 'Requests',
        _Tab.awaitingPayment => 'Awaiting payment',
        _Tab.upcoming => 'Upcoming',
        _Tab.onTrip => 'On trip',
        _Tab.past => 'Past',
      };

  bool includes(BookingStatus s) => switch (this) {
        _Tab.requests => s == BookingStatus.awaitingPartner,
        _Tab.awaitingPayment => s == BookingStatus.awaitingPayment,
        _Tab.upcoming => s == BookingStatus.confirmed,
        _Tab.onTrip => s == BookingStatus.active,
        _Tab.past => s.isClosed,
      };

  String get empty => switch (this) {
        _Tab.requests => "No requests waiting. When a customer asks for one of your cars, it appears here and you'll have a limited time to answer.",
        _Tab.awaitingPayment => 'Nothing waiting for payment.',
        _Tab.upcoming => 'No confirmed bookings coming up.',
        _Tab.onTrip => 'No cars out on a trip.',
        _Tab.past => 'No past bookings yet.',
      };
}

class _PartnerBookingsScreenState extends ConsumerState<PartnerBookingsScreen> {
  _Tab? _tab; // null until the first load decides (Requests if any are waiting)
  final Set<String> _busy = {};

  void _refresh() => ref.invalidate(partnerBookingsProvider);

  Future<void> _accept(BookingModel b) async {
    setState(() => _busy.add(b.id));
    try {
      await ref.read(bookingRepoProvider).confirmBooking(b.id);
      if (mounted) VelixToast.showSuccess(context, "Accepted. The customer has been asked to pay; it's confirmed once they do.");
    } catch (e) {
      if (mounted) VelixToast.showError(context, ApiClient.parseErrorMessage(e));
    } finally {
      _refresh();
      if (mounted) setState(() => _busy.remove(b.id));
    }
  }

  Future<void> _decline(BookingModel b) async {
    final reason = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => _DeclineSheet(carName: b.carName),
    );
    if (reason == null || !mounted) return;
    setState(() => _busy.add(b.id));
    try {
      await ref.read(bookingRepoProvider).rejectBooking(b.id, reason: reason);
      if (mounted) VelixToast.showSuccess(context, 'Declined. The customer has been told.');
    } catch (e) {
      if (mounted) VelixToast.showError(context, ApiClient.parseErrorMessage(e));
    } finally {
      _refresh();
      if (mounted) setState(() => _busy.remove(b.id));
    }
  }

  Future<void> _cancel(BookingModel b) async {
    final paid = b.status == BookingStatus.confirmed;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel this booking?'),
        content: Text(paid
            ? 'The customer has paid and will get a full refund. Cancelling confirmed bookings affects your standing with Velix.'
            : "The customer hasn't paid yet, so nothing is charged. The car becomes free again."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep booking')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Theme.of(ctx).colorScheme.error),
            child: const Text('Cancel booking'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy.add(b.id));
    try {
      await ref.read(bookingRepoProvider).cancelBooking(b.id, reason: 'Cancelled by the partner');
      if (mounted) VelixToast.showSuccess(context, 'Booking cancelled. The customer has been told.');
    } catch (e) {
      if (mounted) VelixToast.showError(context, ApiClient.parseErrorMessage(e));
    } finally {
      _refresh();
      if (mounted) setState(() => _busy.remove(b.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bookingsAsync = ref.watch(partnerBookingsProvider);
    final all = bookingsAsync.valueOrNull ?? const <BookingModel>[];
    final requests = all.where((b) => b.status == BookingStatus.awaitingPartner).length;
    final tab = _tab ?? (bookingsAsync.hasValue && requests == 0 ? _Tab.upcoming : _Tab.requests);
    final shown = all.where((b) => tab.includes(b.status)).toList()
      ..sort((a, b) => tab == _Tab.past ? b.startDate.compareTo(a.startDate) : a.startDate.compareTo(b.startDate));

    return Scaffold(
      backgroundColor: scheme.surface,
      body: SafeArea(
        top: false,
        bottom: false,
        child: Column(
        children: [
          const VelixHeaderBand('Bookings'),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: VelixSpacing.gutter, vertical: 12),
            child: Row(
              children: [
                for (final t in _Tab.values) ...[
                  _TabChip(
                    label: t == _Tab.requests && requests > 0 ? '${t.label} ($requests)' : t.label,
                    selected: t == tab,
                    attention: t == _Tab.requests && requests > 0,
                    onTap: () => setState(() => _tab = t),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          Expanded(
            child: bookingsAsync.isLoading && !bookingsAsync.hasValue
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: () async => _refresh(),
                    child: shown.isEmpty
                        ? ListView(children: [
                            Padding(
                              padding: const EdgeInsets.all(32),
                              child: Text(
                                bookingsAsync.hasError ? ApiClient.parseErrorMessage(bookingsAsync.error!) : tab.empty,
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.bodyMedium!.copyWith(color: scheme.onSurfaceVariant),
                              ),
                            ),
                          ])
                        : ListView.separated(
                            padding: const EdgeInsets.only(top: 4, bottom: 24),
                            itemCount: shown.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 14),
                            itemBuilder: (_, i) => _BookingTicket(
                              booking: shown[i],
                              busy: _busy.contains(shown[i].id),
                              onAccept: _accept,
                              onDecline: _decline,
                              onCancel: _cancel,
                              onDeadlinePassed: _refresh,
                            ),
                          ),
                  ),
          ),
        ],
        ),
      ),
    );
  }
}

/// DESIGN.md chip: 32px, 8px radius, line-strong outline; selected is copper-soft with a check.
class _TabChip extends StatelessWidget {
  final String label;
  final bool selected;
  final bool attention;
  final VoidCallback onTap;
  const _TabChip({required this.label, required this.selected, required this.attention, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(VelixRadius.chip),
      onTap: onTap,
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: selected ? scheme.secondaryContainer : null,
          borderRadius: BorderRadius.circular(VelixRadius.chip),
          border: Border.all(color: selected ? scheme.secondaryContainer : scheme.outline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected) ...[Icon(Icons.check, size: 16, color: scheme.onSecondaryContainer), const SizedBox(width: 6)],
            if (!selected && attention) ...[
              Container(width: 8, height: 8, decoration: BoxDecoration(color: scheme.secondary, shape: BoxShape.circle)),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: Theme.of(context).textTheme.labelLarge!.copyWith(
                    color: selected ? scheme.onSecondaryContainer : scheme.onSurface,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One booking as a compact claim ticket, with what the partner can do at this point.
class _BookingTicket extends StatelessWidget {
  final BookingModel booking;
  final bool busy;
  final void Function(BookingModel) onAccept;
  final void Function(BookingModel) onDecline;
  final void Function(BookingModel) onCancel;
  final VoidCallback onDeadlinePassed;

  const _BookingTicket({
    required this.booking,
    required this.busy,
    required this.onAccept,
    required this.onDecline,
    required this.onCancel,
    required this.onDeadlinePassed,
  });

  @override
  Widget build(BuildContext context) {
    final b = booking;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final when = DateFormat('EEE d MMM, HH:mm');
    final days = '${b.days} day${b.days == 1 ? '' : 's'}';

    return ClaimTicket(
      children: [
        TicketSection(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text(b.carName.isEmpty ? 'Vehicle' : b.carName, style: text.titleLarge)),
                  ClaimNumberTag(bookingReference(b.id)),
                ],
              ),
              const SizedBox(height: 4),
              Text(partnerStatusLabel(b.status), style: text.bodySmall!.copyWith(color: scheme.onSurfaceVariant)),
            ],
          ),
        ),
        const TicketPerforation(),
        TicketSection(
          padding: const EdgeInsets.fromLTRB(VelixSpacing.ticketPad, 12, VelixSpacing.ticketPad, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TicketFacts([
                ('Pickup', when.format(b.startDate)),
                ('Return', when.format(b.endDate)),
              ]),
              const SizedBox(height: 10),
              PriceLine('Customer pays ($days)', formatNaira(b.totalPrice), muted: true),
              // The partner's share is the rental subtotal (finance.service.ts providerPayout).
              PriceLine('You receive', formatNaira(b.subtotal), total: true),
            ],
          ),
        ),
        _Actions(
          booking: b,
          busy: busy,
          onAccept: onAccept,
          onDecline: onDecline,
          onCancel: onCancel,
          onDeadlinePassed: onDeadlinePassed,
        ),
      ],
    );
  }
}

class _Actions extends StatelessWidget {
  final BookingModel booking;
  final bool busy;
  final void Function(BookingModel) onAccept;
  final void Function(BookingModel) onDecline;
  final void Function(BookingModel) onCancel;
  final VoidCallback onDeadlinePassed;

  const _Actions({
    required this.booking,
    required this.busy,
    required this.onAccept,
    required this.onDecline,
    required this.onCancel,
    required this.onDeadlinePassed,
  });

  @override
  Widget build(BuildContext context) {
    final b = booking;
    final scheme = Theme.of(context).colorScheme;
    final colors = VelixColors.of(context);
    final text = Theme.of(context).textTheme;
    const pad = EdgeInsets.fromLTRB(VelixSpacing.ticketPad, 0, VelixSpacing.ticketPad, 16);

    Widget note(IconData icon, String message, {bool warn = false}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: warn ? colors.warningContainer : scheme.surfaceContainer,
            borderRadius: BorderRadius.circular(VelixRadius.strip),
          ),
          child: Row(
            children: [
              Icon(icon, size: 16, color: warn ? colors.onWarningContainer : scheme.onSurfaceVariant),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: text.bodySmall!.copyWith(color: warn ? colors.onWarningContainer : scheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
        );

    switch (b.status) {
      case BookingStatus.awaitingPartner:
        return Padding(
          padding: pad,
          child: Countdown(
            until: b.partnerRespondBy,
            onDone: onDeadlinePassed,
            builder: (left) {
              final over = left == Duration.zero;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  note(
                    Icons.hourglass_top_rounded,
                    over
                        ? 'The time to answer ran out.'
                        : left == null
                            ? 'Answer as soon as you can.'
                            : 'Answer within ${formatDuration(left)}, or the request expires.',
                    warn: true,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: busy || over ? null : () => onDecline(b),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                            foregroundColor: scheme.error,
                            side: BorderSide(color: scheme.outline),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(VelixRadius.control)),
                          ),
                          child: const Text('Decline'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed: busy || over ? null : () => onAccept(b),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(VelixRadius.control)),
                          ),
                          child: busy
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Text('Accept'),
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        );
      case BookingStatus.awaitingPayment:
        return Padding(
          padding: pad,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Countdown(
                until: b.paymentDueAt,
                onDone: onDeadlinePassed,
                builder: (left) => note(
                  Icons.timer_outlined,
                  left == null || left == Duration.zero
                      ? 'Waiting for the customer to pay.'
                      : 'Waiting for the customer to pay. The car is held for ${formatDuration(left)}; '
                          'if they don\'t pay, it is released.',
                ),
              ),
              _cancelLink(context, b),
            ],
          ),
        );
      case BookingStatus.confirmed:
        return Padding(
          padding: pad,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              note(Icons.check_circle_outline, 'Paid and confirmed. At pickup you photograph the car, the customer signs and shows you a code.'),
              const SizedBox(height: 12),
              BookingDriverStrip(booking: b),
              const SizedBox(height: 12),
              FilledButton(
                // push, so Back returns to this list.
                onPressed: () => context.push(AppRoutes.pickupFor(b.id), extra: b),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(VelixRadius.control)),
                ),
                child: const Text('Start pickup'),
              ),
              _cancelLink(context, b),
            ],
          ),
        );
      case BookingStatus.active:
        return Padding(
          padding: pad,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              BookingDriverStrip(booking: b),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => context.push(AppRoutes.partnerTripUpdates),
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                      child: const Text('Trip updates'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      // push, so Back returns to this list.
                      onPressed: () => context.push(AppRoutes.returnFor(b.id), extra: b),
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                      child: const Text('Start return'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      case BookingStatus.rejected:
      case BookingStatus.expired:
      case BookingStatus.cancelled:
        final why = switch (b.status) {
          BookingStatus.rejected => 'You declined this request.',
          BookingStatus.expired => "It expired: it wasn't answered or paid for in time.",
          _ => 'Cancelled${b.cancellationReason != null ? ': ${b.cancellationReason}' : '.'}',
        };
        return Padding(padding: pad, child: note(Icons.info_outline, why));
      case BookingStatus.completed:
        return const SizedBox(height: 4);
    }
  }

  Widget _cancelLink(BuildContext context, BookingModel b) => Align(
        alignment: Alignment.centerRight,
        child: TextButton(
          onPressed: busy ? null : () => onCancel(b),
          style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
          child: const Text('Cancel booking'),
        ),
      );
}

class _DeclineSheet extends StatefulWidget {
  final String carName;
  const _DeclineSheet({required this.carName});

  @override
  State<_DeclineSheet> createState() => _DeclineSheetState();
}

class _DeclineSheetState extends State<_DeclineSheet> {
  static const _reasons = [
    "The car isn't available on those dates",
    'The car needs maintenance',
    "I can't do the pickup time",
    'Other',
  ];
  String? _choice;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(VelixSpacing.gutter, 0, VelixSpacing.gutter, VelixSpacing.gutter),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Decline this request?', style: text.titleLarge),
            const SizedBox(height: 4),
            Text('The customer sees the reason and is not charged.', style: text.bodyMedium),
            const SizedBox(height: 8),
            RadioGroup<String>(
              groupValue: _choice,
              onChanged: (v) => setState(() => _choice = v),
              child: Column(
                children: [for (final r in _reasons) RadioListTile<String>(value: r, title: Text(r), contentPadding: EdgeInsets.zero)],
              ),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _choice == null ? null : () => Navigator.pop(context, _choice == 'Other' ? 'Declined by the partner' : _choice),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              child: const Text('Decline request'),
            ),
          ],
        ),
      ),
    );
  }
}

/// The booking's state from the partner's side (the shared labels are written for customers).
String partnerStatusLabel(BookingStatus s) => switch (s) {
      BookingStatus.awaitingPartner => 'Needs your answer',
      BookingStatus.awaitingPayment => 'Accepted, waiting for payment',
      _ => s.label,
    };
