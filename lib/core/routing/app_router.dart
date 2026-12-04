import 'package:go_router/go_router.dart';
import '../../features/launch/launch_screen.dart';
import '../../features/vendor_onboarding/vendor_onboarding1_screen.dart';
import '../../features/auth/partner_sign_in_screen.dart';
import '../../features/auth/create_account_screen.dart';
import '../../features/auth/partner_otp_verification_screen.dart';
import '../../features/auth/partner_set_up_screen.dart';
import '../../features/dashboard/partner_home_screen.dart';
import '../../features/dashboard/my_vehicles_screen.dart';
import '../../features/dashboard/add_vehicle_screen.dart';
import '../../features/bookings/partner_bookings_screen.dart';
import '../../features/bookings/verify_pickup1_screen.dart';
import '../../features/bookings/verify_pickup2_screen.dart';
import '../../features/bookings/partner_trip_updates_screen.dart';
import '../../features/bookings/verify_return1_screen.dart';
import '../../features/bookings/verify_return2_screen.dart';
import '../../features/finance/earnings_screen.dart';
import '../../features/finance/support_disputes_screen.dart';
import 'package:velix_core/velix_core.dart';
import '../../features/profile/partner_profile_screen.dart';
import '../../features/profile/partner_notifications_screen.dart';
import '../../features/dev_preview_screen.dart';
import 'app_shell.dart';
import 'routes.dart';

/// The app's router. Tests build their own with [createPartnerAppRouter].
final GoRouter partnerAppRouter = createPartnerAppRouter();

GoRouter createPartnerAppRouter({String initialLocation = AppRoutes.launch}) => GoRouter(
  initialLocation: initialLocation,
  routes: [
    // The four hubs, under one navigation bar (app_shell.dart).
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => PartnerAppShell(shell: shell),
      branches: [
        StatefulShellBranch(routes: [GoRoute(path: AppRoutes.partnerHome, builder: (context, state) => const PartnerHomeScreen())]),
        StatefulShellBranch(routes: [GoRoute(path: AppRoutes.partnerBookings, builder: (context, state) => const PartnerBookingsScreen())]),
        StatefulShellBranch(routes: [GoRoute(path: AppRoutes.myVehicles, builder: (context, state) => const MyVehiclesScreen())]),
        StatefulShellBranch(routes: [GoRoute(path: AppRoutes.earnings, builder: (context, state) => const EarningsScreen())]),
      ],
    ),
    GoRoute(path: AppRoutes.devPreview, builder: (context, state) => const DevPreviewScreen()),
    GoRoute(path: AppRoutes.launch, builder: (context, state) => const LaunchScreen()),
    GoRoute(path: AppRoutes.vendorOnboarding1, builder: (context, state) => const VendorOnboarding1Screen()),
    GoRoute(path: AppRoutes.vendorOnboarding2, redirect: (_, __) => AppRoutes.vendorOnboarding1),
    GoRoute(path: AppRoutes.vendorOnboarding3, redirect: (_, __) => AppRoutes.vendorOnboarding1),
    GoRoute(path: AppRoutes.vendorOnboarding4, redirect: (_, __) => AppRoutes.vendorOnboarding1),
    
    GoRoute(path: AppRoutes.partnerSignIn, builder: (context, state) => const PartnerSignInScreen()),
    GoRoute(path: AppRoutes.createAccount, builder: (context, state) => const CreateAccountScreen()),
    GoRoute(
      path: AppRoutes.otpVerification,
      builder: (context, state) => PartnerOtpVerificationScreen(
        email: state.extra is String ? state.extra as String : null,
      ),
    ),
    GoRoute(path: AppRoutes.partnerSetUp, builder: (context, state) => const PartnerSetUpScreen()),
    
    GoRoute(
      path: AppRoutes.addVehicle,
      builder: (context, state) => AddVehicleScreen(
        initialCar: state.extra is CarModel ? state.extra as CarModel : null,
      ),
    ),
    
    GoRoute(path: AppRoutes.verifyPickup1, builder: (context, state) => const VerifyPickup1Screen()),
    GoRoute(
      path: AppRoutes.verifyPickup2,
      builder: (context, state) => VerifyPickup2Screen(
        booking: state.extra is BookingModel ? state.extra as BookingModel : null,
      ),
    ),
    GoRoute(path: AppRoutes.partnerTripUpdates, builder: (context, state) => const PartnerTripUpdatesScreen()),
    GoRoute(path: AppRoutes.verifyReturn1, builder: (context, state) => const VerifyReturn1Screen()),
    GoRoute(
      path: AppRoutes.verifyReturn2,
      builder: (context, state) => VerifyReturn2Screen(
        booking: state.extra is BookingModel ? state.extra as BookingModel : null,
      ),
    ),
    
    GoRoute(path: AppRoutes.supportDisputes, builder: (context, state) => const SupportDisputesScreen()),
    GoRoute(path: AppRoutes.partnerProfile, builder: (context, state) => const PartnerProfileScreen()),
    GoRoute(path: AppRoutes.partnerNotifications, builder: (context, state) => const PartnerNotificationsScreen()),
  ],
);
