// Home: what needs the partner now (requests to answer, today's pickups and returns), their
// balance and where it's paid, and their cars at a glance. Account opens from the avatar.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:velix_core/velix_core.dart';

import '../../core/routing/routes.dart';
import '../../providers/partner_app_providers.dart';
import '../../shared/formats.dart';

class PartnerHomeScreen extends ConsumerWidget {
  const PartnerHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(partnerAuthProvider);
    final user = auth.user;
    final bookingsAsync = ref.watch(partnerBookingsProvider);
    final bookings = bookingsAsync.valueOrNull ?? const <BookingModel>[];
    final fleet = ref.watch(partnerFleetProvider).valueOrNull ?? const <CarModel>[];
    final balance = ref.watch(partnerBalanceProvider).valueOrNull;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final now = DateTime.now();

    final requests = bookings.where((b) => b.status == BookingStatus.awaitingPartner).toList()
      ..sort((a, b) => (a.partnerRespondBy ?? a.startDate).compareTo(b.partnerRespondBy ?? b.startDate));
    final pickups = bookings.where((b) => b.status == BookingStatus.confirmed && sameDay(b.startDate, now)).toList()
      ..sort((a, b) => a.startDate.compareTo(b.startDate));
    final returns = bookings.where((b) => b.status == BookingStatus.active && sameDay(b.endDate, now)).toList()
      ..sort((a, b) => a.endDate.compareTo(b.endDate));
    final onTrip = bookings.where((b) => b.status == BookingStatus.active).length;
    final available = fleet.where((c) => c.isAvailable).length;
    final business = (user?.businessName?.trim().isNotEmpty ?? false) ? user!.businessName! : (user?.fullName ?? 'Partner');

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(partnerBookingsProvider);
            ref.invalidate(partnerFleetProvider);
            ref.invalidate(partnerBalanceProvider);
          },
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(shortDate(now), style: text.labelMedium!.copyWith(color: scheme.onSurfaceVariant)),
                          const SizedBox(height: 2),
                          Text(business, maxLines: 1, overflow: TextOverflow.ellipsis, style: text.headlineSmall),
                        ],
                      ),
                    ),
                    Semantics(
                      button: true,
                      label: 'Account',
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => context.push(AppRoutes.partnerProfile),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: VelixAvatar(name: user?.fullName ?? business, imageUrl: user?.avatarUrl, size: 44),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              if (requests.isNotEmpty) ...[
                const SizedBox(height: 8),
                InkWell(
                  onTap: () => context.go(AppRoutes.partnerBookings),
                  child: VelixBanner(
                    tone: BannerTone.warning,
                    icon: Icons.notifications_active_outlined,
                    title: requests.length == 1 ? '1 booking request to answer' : '${requests.length} booking requests to answer',
                    body: requests.first.partnerRespondBy == null
                        ? 'Accept or decline it in Bookings.'
                        : 'Answer by ${clock(requests.first.partnerRespondBy!)} or it expires.',
                    trailing: const Icon(Icons.chevron_right_rounded),
                  ),
                ),
              ],

              VelixSection(
                title: 'Today',
                padChild: false,
                child: pickups.isEmpty && returns.isEmpty
                    ? VelixGroup(
                        children: [
                          VelixRow(
                            icon: Icons.event_available_outlined,
                            title: 'No pickups or returns today',
                            subtitle: onTrip == 0 ? 'Nothing on the road right now' : (onTrip == 1 ? '1 car on a trip' : '$onTrip cars on trips'),
                          ),
                        ],
                      )
                    : VelixGroup(
                        children: [
                          for (final b in pickups)
                            VelixRow(
                              icon: Icons.key_outlined,
                              title: 'Pickup at ${clock(b.startDate)} · ${b.carName}',
                              subtitle: b.userName.isEmpty ? bookingReference(b.id) : '${b.userName} · ${bookingReference(b.id)}',
                              trailing: VelixButton.quiet('Check in', onPressed: () => context.push(AppRoutes.verifyPickup1)),
                            ),
                          for (final b in returns)
                            VelixRow(
                              icon: Icons.assignment_return_outlined,
                              title: 'Return at ${clock(b.endDate)} · ${b.carName}',
                              subtitle: b.userName.isEmpty ? bookingReference(b.id) : '${b.userName} · ${bookingReference(b.id)}',
                              trailing: VelixButton.quiet('Check back', onPressed: () => context.push(AppRoutes.verifyReturn1)),
                            ),
                        ],
                      ),
              ),

              VelixSection(
                title: 'Your balance',
                action: 'Earnings',
                onAction: () => context.go(AppRoutes.earnings),
                padChild: false,
                child: VelixGroup(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          balance == null
                              ? const VelixSkeleton(height: 32, width: 140)
                              : VelixNum(formatNaira(balance.balance), style: text.headlineMedium, weight: FontWeight.w700),
                          const SizedBox(height: 6),
                          Text(
                            (user?.accountNumber ?? '').isEmpty
                                ? 'Add your bank account to get paid.'
                                : 'Paid out by Velix to ${user!.bankName ?? 'your bank'} ${maskedAccount(user.accountNumber)}.',
                            style: text.bodySmall!.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              VelixSection(
                title: 'Your cars',
                action: 'Manage',
                onAction: () => context.go(AppRoutes.myVehicles),
                padChild: false,
                child: VelixGroup(
                  children: [
                    VelixRow(
                      icon: Icons.directions_car_outlined,
                      title: fleet.isEmpty ? 'No cars listed yet' : (fleet.length == 1 ? '1 car listed' : '${fleet.length} cars listed'),
                      subtitle: fleet.isEmpty ? 'Add your first car to start getting requests' : '$available available · $onTrip on a trip',
                      onTap: () => fleet.isEmpty ? context.push(AppRoutes.addVehicle) : context.go(AppRoutes.myVehicles),
                    ),
                    VelixRow(icon: Icons.add_rounded, title: 'Add a car', onTap: () => context.push(AppRoutes.addVehicle)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
