class AppRoutes {
  static const String launch = '/launch';
  static const String vendorOnboarding1 = '/';
  static const String vendorOnboarding2 = '/onboarding-2';
  static const String vendorOnboarding3 = '/onboarding-3';
  static const String vendorOnboarding4 = '/onboarding-4';
  
  static const String partnerSignIn = '/auth/partner-signin';
  static const String createAccount = '/auth/create-account';
  static const String otpVerification = '/auth/otp-verification';
  static const String partnerSetUp = '/auth/partner-setup';
  
  static const String partnerHome = '/partner/home';
  static const String myVehicles = '/partner/fleet';
  static const String addVehicle = '/partner/add-vehicle';
  static const String partnerBookings = '/partner/bookings';
  static const String pickup = '/partner/pickup';
  static String pickupFor(String bookingId) => '$pickup/$bookingId';
  static const String carReturn = '/partner/return';
  static String returnFor(String bookingId) => '$carReturn/$bookingId';
  static const String partnerTripUpdates = '/partner/trip-updates';
  
  static const String earnings = '/partner/earnings';
  static const String supportDisputes = '/partner/disputes';
  static const String partnerProfile = '/partner/profile';
  static const String partnerNotifications = '/partner/notifications';
  static const String devPreview = '/dev-preview';
}
