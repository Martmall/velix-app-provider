// Every partner screen outside the handover itself.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:velix_partner/features/auth/create_account_screen.dart';
import 'package:velix_partner/features/auth/partner_otp_verification_screen.dart';
import 'package:velix_partner/features/auth/partner_set_up_screen.dart';
import 'package:velix_partner/features/auth/partner_sign_in_screen.dart';
import 'package:velix_partner/features/bookings/partner_bookings_screen.dart';
import 'package:velix_partner/features/dashboard/add_vehicle_screen.dart';
import 'package:velix_partner/features/dashboard/my_vehicles_screen.dart';
import 'package:velix_partner/features/dashboard/partner_home_screen.dart';
import 'package:velix_partner/features/finance/earnings_screen.dart';
import 'package:velix_partner/features/finance/support_disputes_screen.dart';
import 'package:velix_partner/features/launch/launch_screen.dart';
import 'package:velix_partner/features/profile/partner_profile_screen.dart';
import 'package:velix_partner/features/profile/partner_notifications_screen.dart';
import 'package:velix_partner/features/profile/bank_account_sheet.dart';
import 'package:velix_partner/features/vendor_onboarding/vendor_onboarding1_screen.dart';

import 'harness.dart';

void main() {
  setUpAll(setUpShots);

  final screens = <String, (Widget Function(), bool)>{
    '01-launch': (() => const LaunchScreen(), false),
    '02-onboarding': (() => const VendorOnboarding1Screen(), false),
    '03-create-account': (() => const CreateAccountScreen(), false),
    '04-sign-in': (() => const PartnerSignInScreen(), false),
    '04b-email-code': (() => const PartnerOtpVerificationScreen(email: 'tunde@lekkiprestige.example'), false),
    '05-set-up': (() => const PartnerSetUpScreen(), true),
    '10-home': (() => const PartnerHomeScreen(), true),
    '20-bookings': (() => const PartnerBookingsScreen(), true),
    '30-fleet': (() => const MyVehiclesScreen(), true),
    '31-add-car': (() => const AddVehicleScreen(), true),
    '40-earnings': (() => const EarningsScreen(), true),
    '50-account': (() => const PartnerProfileScreen(), true),
    '51-support': (() => const SupportDisputesScreen(), true),
    '52-notifications': (() => const PartnerNotificationsScreen(), true),
    '53-bank-account': (() => const Scaffold(body: SafeArea(child: BankAccountSheet())), true),
  };
  for (final e in screens.entries) {
    testWidgets(e.key, (tester) async {
      final (screen, signedIn) = e.value;
      final tab = switch (e.key) { '10-home' => 0, '20-bookings' => 1, '30-fleet' => 2, '40-earnings' => 3, _ => null };
      await shoot(tester, e.key, screen, signedIn: signedIn, tab: shotSet == 'after' ? tab : null);
    });
  }
}
