// The partner's notifications: new requests, payments, payouts, listing reviews. Tapping one
// about a booking opens Bookings and marks it read.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:velix_core/velix_core.dart';

import '../../core/routing/routes.dart';
import '../../providers/partner_app_providers.dart';

class PartnerNotificationsScreen extends ConsumerWidget {
  const PartnerNotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(partnerNotificationsProvider);
    final unread = (async.valueOrNull ?? const <NotificationModel>[]).where((n) => !n.isRead).toList();
    return Scaffold(
      appBar: VelixTopBar(
        title: 'Notifications',
        actions: [
          if (unread.isNotEmpty)
            VelixButton.quiet('Mark all read', onPressed: () async {
              await ref.read(supportRepoProvider).markAllNotificationsRead(unread);
              ref.invalidate(partnerNotificationsProvider);
            }),
        ],
      ),
      body: VelixNotificationList(
        notifications: async,
        onRefresh: () async => ref.invalidate(partnerNotificationsProvider),
        emptyMessage: "New booking requests, payments and payouts show here.",
        onOpen: (n) {
          if (!n.isRead) {
            ref.read(supportRepoProvider).markNotificationRead(n.id).then((_) => ref.invalidate(partnerNotificationsProvider)).ignore();
          }
          if (n.bookingId != null && n.bookingId!.isNotEmpty) context.go(AppRoutes.partnerBookings);
        },
      ),
    );
  }
}
