import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:velix_core/velix_core.dart';

import '../../providers/partner_app_providers.dart';

/// The partner's own active drivers, to choose from.
final partnerDriversProvider = FutureProvider.autoDispose<List<PartnerDriver>>(
  (ref) => ref.watch(driverRepoProvider).partnerDrivers(),
);

/// A booking's driver tasks (velix-web driver-tasks.service.ts).
final bookingDriverTasksProvider = FutureProvider.autoDispose.family<List<DriverTask>, String>(
  (ref, bookingId) => ref.watch(driverRepoProvider).forBooking(bookingId),
);

/// On a confirmed or on-trip booking: send one of your drivers, see where they are, or take them
/// off. The driver runs the pickup or return in the Velix Driver app; you still can yourself.
class BookingDriverStrip extends ConsumerStatefulWidget {
  final BookingModel booking;
  const BookingDriverStrip({super.key, required this.booking});

  @override
  ConsumerState<BookingDriverStrip> createState() => _BookingDriverStripState();
}

class _BookingDriverStripState extends ConsumerState<BookingDriverStrip> {
  bool _busy = false;

  BookingModel get _b => widget.booking;
  bool get _forReturn => _b.status == BookingStatus.active;

  void _refresh() {
    ref.invalidate(bookingDriverTasksProvider(_b.id));
    ref.invalidate(partnerBookingsProvider);
  }

  Future<void> _assign() async {
    final driver = await showModalBottomSheet<PartnerDriver>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _ChooseDriverSheet(),
    );
    if (driver == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(driverRepoProvider).assign(_b.id, driver.id);
      if (!mounted) return;
      VelixToast.showSuccess(
        context,
        driver.hasAccount
            ? '${driver.firstName} has the job in the Velix Driver app.'
            : "${driver.firstName} is assigned. They haven't set up the Velix Driver app yet, so send them the details.",
      );
    } catch (e) {
      if (mounted) VelixToast.showError(context, ApiClient.parseErrorMessage(e));
    } finally {
      _refresh();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(String name) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Take $name off this booking?'),
        content:
            const Text("Their job is cancelled and they're told. You can then send someone else, or do it yourself."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Theme.of(ctx).colorScheme.error),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(driverRepoProvider).unassign(_b.id);
      if (mounted) VelixToast.showSuccess(context, '$name removed.');
    } catch (e) {
      if (mounted) VelixToast.showError(context, ApiClient.parseErrorMessage(e));
    } finally {
      _refresh();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    if (_b.driverId == null) {
      return OutlinedButton.icon(
        onPressed: _busy ? null : _assign,
        icon: const Icon(Icons.badge_outlined, size: 18),
        label: Text(_forReturn ? 'Send a driver for the return' : 'Send a driver'),
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(44)),
      );
    }

    final tasks = ref.watch(bookingDriverTasksProvider(_b.id));
    final task = tasks.valueOrNull?.openFor(isReturn: _forReturn);
    final name = task?.driverName.isNotEmpty == true ? task!.driverName : 'Your driver';
    final line = task == null
        ? (tasks.isLoading ? 'Loading the driver…' : 'A driver is on this booking.')
        : '$name · ${_forReturn ? 'Return' : 'Pickup'}: ${driverStepLabel(task.status)}';

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(VelixRadius.strip),
      ),
      child: Row(
        children: [
          Icon(Icons.badge_outlined, size: 18, color: scheme.onSecondaryContainer),
          const SizedBox(width: 8),
          Expanded(child: Text(line, style: text.bodyMedium!.copyWith(color: scheme.onSecondaryContainer))),
          TextButton(
            onPressed: _busy ? null : () => _remove(name),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
  }
}

class _ChooseDriverSheet extends ConsumerWidget {
  const _ChooseDriverSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final drivers = ref.watch(partnerDriversProvider);
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Choose a driver', style: text.titleLarge),
            const SizedBox(height: 4),
            Text('They get the job in the Velix Driver app and run the handover there.',
                style: text.bodySmall!.copyWith(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 12),
            drivers.when(
              loading: () =>
                  const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
              error: (e, _) => VelixStatePanel.error(
                  message: ApiClient.parseErrorMessage(e), onRetry: () => ref.invalidate(partnerDriversProvider)),
              data: (list) {
                final usable = list.where((d) => d.licenceValid).toList();
                if (usable.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                        'You have no active drivers with a valid licence. Add drivers on the VELIX website, under Drivers.'),
                  );
                }
                return Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final d in usable)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(child: Text(d.firstName.isEmpty ? '?' : d.firstName[0])),
                          title: Text(d.fullName),
                          subtitle: Text(d.hasAccount ? 'Has the driver app' : "Hasn't set up the driver app yet"),
                          onTap: () => Navigator.pop(context, d),
                        ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
