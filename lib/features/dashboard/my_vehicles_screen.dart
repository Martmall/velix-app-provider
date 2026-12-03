// Cars: the partner's listings, each with where it stands (live, waiting for Velix's review,
// refused and why, or switched off), and what they can do with it: edit, switch it off for a
// while, put it back, or remove it. Every change waits for the server before saying it's done.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:velix_core/velix_core.dart';

import '../../core/routing/routes.dart';
import '../../providers/partner_app_providers.dart';

/// Where a listing stands, in the partner's words.
(String, VelixTagTone) listingState(CarModel car) {
  if (car.refused) return ('Not approved', VelixTagTone.alert);
  if (car.awaitingReview) return ('Waiting for review', VelixTagTone.warning);
  return switch (car.status) {
    'AVAILABLE' => ('Live', VelixTagTone.success),
    'BOOKED' => ('On a booking', VelixTagTone.brand),
    'MAINTENANCE' => ('In maintenance', VelixTagTone.neutral),
    _ => ('Switched off', VelixTagTone.neutral),
  };
}

class MyVehiclesScreen extends ConsumerStatefulWidget {
  const MyVehiclesScreen({super.key});

  @override
  ConsumerState<MyVehiclesScreen> createState() => _MyVehiclesScreenState();
}

class _MyVehiclesScreenState extends ConsumerState<MyVehiclesScreen> {
  Future<void> _setStatus(CarModel car, String status, String done) async {
    try {
      await ref.read(fleetRepoProvider).setVehicleStatus(car.id, status);
      ref.invalidate(partnerFleetProvider);
      if (mounted) VelixToast.showSuccess(context, done);
    } catch (e) {
      if (mounted) VelixToast.showError(context, ApiClient.parseErrorMessage(e));
    }
  }

  Future<void> _remove(CarModel car) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove ${car.name}?'),
        content: const Text("Customers won't see it any more. A car that has had bookings can't be removed, to keep its history; switch it off instead."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep it')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Theme.of(ctx).colorScheme.error),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await ref.read(fleetRepoProvider).removeVehicle(car.id);
      ref.invalidate(partnerFleetProvider);
      if (mounted) VelixToast.showSuccess(context, '${car.name} removed.');
    } catch (e) {
      if (mounted) VelixToast.showError(context, ApiClient.parseErrorMessage(e));
    }
  }

  Future<void> _actions(CarModel car) async {
    final live = car.status == 'AVAILABLE';
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(leading: const Icon(Icons.edit_outlined), title: const Text('Edit details and photos'), onTap: () => Navigator.pop(ctx, 'edit')),
            if (live)
              ListTile(
                leading: const Icon(Icons.pause_circle_outline_rounded),
                title: const Text('Switch off for now'),
                subtitle: const Text("Customers can't request it until you switch it back on"),
                onTap: () => Navigator.pop(ctx, 'off'),
              )
            else if (car.status != 'BOOKED')
              ListTile(leading: const Icon(Icons.play_circle_outline_rounded), title: const Text('Switch back on'), onTap: () => Navigator.pop(ctx, 'on')),
            if (car.status != 'MAINTENANCE' && car.status != 'BOOKED')
              ListTile(leading: const Icon(Icons.build_outlined), title: const Text('Mark as in maintenance'), onTap: () => Navigator.pop(ctx, 'maintenance')),
            ListTile(
              leading: Icon(Icons.delete_outline_rounded, color: Theme.of(ctx).colorScheme.error),
              title: Text('Remove', style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
              onTap: () => Navigator.pop(ctx, 'remove'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'edit':
        context.push(AppRoutes.addVehicle, extra: car);
      case 'off':
        await _setStatus(car, 'UNAVAILABLE', '${car.name} is switched off.');
      case 'on':
        await _setStatus(car, 'AVAILABLE', '${car.name} is live again.');
      case 'maintenance':
        await _setStatus(car, 'MAINTENANCE', '${car.name} is marked as in maintenance.');
      case 'remove':
        await _remove(car);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fleet = ref.watch(partnerFleetProvider);
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
              child: Row(
                children: [
                  Expanded(child: Text('Cars', style: text.headlineMedium)),
                  VelixButton.quiet('Add a car', icon: Icons.add_rounded, onPressed: () => context.push(AppRoutes.addVehicle)),
                ],
              ),
            ),
            Expanded(
              child: fleet.when(
                loading: () => const VelixListSkeleton(),
                error: (e, _) => Center(
                  child: VelixStatePanel.error(message: ApiClient.parseErrorMessage(e), onRetry: () => ref.invalidate(partnerFleetProvider)),
                ),
                data: (cars) {
                  if (cars.isEmpty) {
                    return Center(
                      child: VelixStatePanel(
                        icon: Icons.directions_car_outlined,
                        title: 'No cars yet',
                        message: 'Add your first car. Velix reviews each listing before customers can see it.',
                        action: 'Add a car',
                        onAction: () => context.push(AppRoutes.addVehicle),
                      ),
                    );
                  }
                  return RefreshIndicator(
                    onRefresh: () async => ref.invalidate(partnerFleetProvider),
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      itemCount: cars.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (_, i) {
                        final car = cars[i];
                        final (label, tone) = listingState(car);
                        return Material(
                          color: scheme.surfaceContainerLowest,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(VelixRadius.card),
                            side: BorderSide(color: scheme.outlineVariant),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => _actions(car),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      CarPhoto(car.imageUrl, width: 96, height: 72),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            VelixTag(label, tone: tone),
                                            const SizedBox(height: 6),
                                            Text(
                                              car.year != null ? '${car.name} ${car.year}' : car.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: text.titleSmall!.copyWith(fontSize: 15),
                                            ),
                                            const SizedBox(height: 2),
                                            if ((car.licensePlate ?? '').isNotEmpty)
                                              VelixNum(car.licensePlate!, style: text.bodySmall!.copyWith(color: scheme.onSurfaceVariant), weight: FontWeight.w500),
                                          ],
                                        ),
                                      ),
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.end,
                                        children: [
                                          CarDayPrice(car.pricePerDay),
                                          const SizedBox(height: 8),
                                          Icon(Icons.more_horiz_rounded, color: scheme.onSurfaceVariant),
                                        ],
                                      ),
                                    ],
                                  ),
                                  if (car.refused) ...[
                                    const SizedBox(height: 10),
                                    Text(
                                      (car.moderationReason ?? '').isEmpty
                                          ? 'Velix didn\'t approve this listing. Edit it and it goes back for review.'
                                          : 'Not approved: ${car.moderationReason}. Edit it and it goes back for review.',
                                      style: text.bodySmall!.copyWith(color: scheme.error),
                                    ),
                                  ] else if (car.awaitingReview) ...[
                                    const SizedBox(height: 10),
                                    Text(
                                      'Velix checks new and edited listings before customers can see them.',
                                      style: text.bodySmall!.copyWith(color: scheme.onSurfaceVariant),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
