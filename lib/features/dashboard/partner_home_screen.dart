// Home: what needs the partner now (requests to answer, today's pickups and returns, returned
// cars to clear), their balance and where it's paid, and their cars at a glance. Account opens
// from the avatar.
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
    final toClear = ref.watch(unclearedReturnsProvider).valueOrNull ?? const <UnclearedReturn>[];
    final unread = (ref.watch(partnerNotificationsProvider).valueOrNull ?? const <NotificationModel>[]).where((n) => !n.isRead).length;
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
      // No SafeArea on top: the header plate runs under the status bar and pads itself.
      body: SizedBox.expand(
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(partnerNotificationsProvider);
            ref.invalidate(partnerBookingsProvider);
            ref.invalidate(partnerFleetProvider);
            ref.invalidate(partnerBalanceProvider);
            ref.invalidate(unclearedReturnsProvider);
          },
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              _HeaderPlate(
                business: business,
                ownerName: user?.fullName ?? business,
                avatarUrl: user?.avatarUrl,
                unread: unread,
                balance: balance?.balance,
                payoutTo: (user?.accountNumber ?? '').isEmpty ? null : '${user!.bankName ?? 'your bank'} ${maskedAccount(user.accountNumber)}',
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
                              trailing: VelixButton.quiet('Start pickup', onPressed: () => context.push(AppRoutes.pickupFor(b.id), extra: b)),
                            ),
                          for (final b in returns)
                            VelixRow(
                              icon: Icons.assignment_return_outlined,
                              title: 'Return at ${clock(b.endDate)} · ${b.carName}',
                              subtitle: b.userName.isEmpty ? bookingReference(b.id) : '${b.userName} · ${bookingReference(b.id)}',
                              trailing: VelixButton.quiet('Start return', onPressed: () => context.push(AppRoutes.returnFor(b.id), extra: b)),
                            ),
                        ],
                      ),
              ),

              if (toClear.isNotEmpty)
                VelixSection(
                  title: 'Cars to clear',
                  padChild: false,
                  child: VelixGroup(
                    children: [
                      for (final r in toClear)
                        VelixRow(
                          icon: r.disputed ? Icons.gavel_outlined : Icons.cleaning_services_outlined,
                          title: r.vehicleName.isEmpty ? bookingReference(r.bookingId) : r.vehicleName,
                          subtitle: [
                            if ((r.plateNumber ?? '').isNotEmpty) r.plateNumber!,
                            r.disputed ? 'Customer disagreed with the return' : 'Back from its trip',
                          ].join(' · '),
                          trailing: VelixButton.quiet('Clear', onPressed: () => context.push(AppRoutes.returnFor(r.bookingId))),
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

/// The top of Home: who you are, your notifications, and your balance on the dark "held" plate
/// (DESIGN.md vault: stays dark in night mode too).
class _HeaderPlate extends StatelessWidget {
  const _HeaderPlate({
    required this.business,
    required this.ownerName,
    required this.avatarUrl,
    required this.unread,
    required this.balance,
    required this.payoutTo,
  });

  final String business;
  final String ownerName;
  final String? avatarUrl;
  final int unread;
  final double? balance;
  final String? payoutTo;

  String _greeting() {
    final h = DateTime.now().hour;
    return h < 12 ? 'Good morning' : (h < 17 ? 'Good afternoon' : 'Good evening');
  }

  @override
  Widget build(BuildContext context) {
    final v = VelixColors.of(context);
    final text = Theme.of(context).textTheme;
    final first = ownerName.trim().split(RegExp(r'\s+')).first;
    return Container(
      padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 12, 12, 20),
      decoration: BoxDecoration(
        color: v.vault,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              InkWell(
                customBorder: const CircleBorder(),
                onTap: () => context.push(AppRoutes.partnerProfile),
                child: VelixAvatar(name: ownerName, imageUrl: avatarUrl, size: 48),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${_greeting()}, $first', style: text.bodySmall!.copyWith(color: v.onVaultMuted)),
                    Text(business, maxLines: 1, overflow: TextOverflow.ellipsis, style: text.titleLarge!.copyWith(color: v.onVault, fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
              VelixBellButton(unread: unread, onPhoto: true, onPressed: () => context.push(AppRoutes.partnerNotifications)),
            ],
          ),
          const SizedBox(height: 24),
          Text('Your balance', style: text.labelMedium!.copyWith(color: v.onVaultMuted)),
          const SizedBox(height: 4),
          balance == null
              ? Container(height: 40, width: 170, decoration: BoxDecoration(color: v.onVault.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)))
              : VelixNum(formatNaira(balance!), style: text.displaySmall!.copyWith(color: v.onVault), weight: FontWeight.w700),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(payoutTo == null ? Icons.info_outline_rounded : Icons.account_balance_outlined, size: 15, color: v.tertiaryOnVault),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  payoutTo == null ? 'Add your bank account to get paid' : 'Paid out to $payoutTo',
                  style: text.bodySmall!.copyWith(color: v.onVaultMuted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: () => context.go(AppRoutes.earnings),
                  style: FilledButton.styleFrom(
                    backgroundColor: VelixPalette.paper,
                    foregroundColor: VelixPalette.ink,
                    minimumSize: const Size(0, 44),
                  ),
                  child: const Text('Withdraw'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => context.go(AppRoutes.earnings),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: v.onVault,
                    side: BorderSide(color: v.onVault.withValues(alpha: 0.4)),
                    minimumSize: const Size(0, 44),
                  ),
                  child: const Text('Payouts'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
