import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:velix_core/velix_core.dart';
import '../../core/routing/routes.dart';
import '../../providers/partner_app_providers.dart';

class VerifyPickup2Screen extends ConsumerStatefulWidget {
  final BookingModel? booking;

  const VerifyPickup2Screen({super.key, this.booking});

  @override
  ConsumerState<VerifyPickup2Screen> createState() => _VerifyPickup2ScreenState();
}

class _VerifyPickup2ScreenState extends ConsumerState<VerifyPickup2Screen> {
  final TextEditingController _code = TextEditingController();
  bool _isLoading = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _pasteCode() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty) {
      if (mounted) VelixToast.showInfo(context, 'Nothing to paste. Copy the booking number first.');
      return;
    }
    _code.text = text.toUpperCase();
    _code.selection = TextSelection.collapsed(offset: _code.text.length);
    setState(() {});
  }

  /// Handover handshake: the customer reads out the booking reference shown in their app
  /// ("BK-" + last 6 characters of the booking id). Matching it confirms the person collecting
  /// the car holds *this* booking; the server then moves it CONFIRMED -> ACTIVE.
  Future<void> _verifyCode(BookingModel? currentBooking) async {
    if (currentBooking == null) {
      VelixToast.showInfo(context, 'There is no confirmed booking awaiting pickup.');
      return;
    }
    if (!referenceMatches(_code.text, currentBooking.id)) {
      VelixToast.showError(context, "That booking number doesn't match this booking. Ask the customer to check the number on their booking (BK-...).");
      return;
    }
    setState(() => _isLoading = true);
    try {
      await ref.read(bookingRepoProvider).startRental(currentBooking.id);
      ref.invalidate(partnerBookingsProvider);
      if (!mounted) return;
      VelixToast.showSuccess(context, 'Pickup confirmed. The rental is now active.');
      context.go(AppRoutes.partnerTripUpdates);
    } catch (e) {
      if (mounted) VelixToast.showError(context, ApiClient.parseErrorMessage(e));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scaffoldBg = isDark ? VelixPalette.nightStone : VelixPalette.stone;
    final cardBg = isDark ? VelixPalette.nightPaper : VelixPalette.paper;
    final textColor = isDark ? VelixPalette.paper : VelixPalette.ink;
    final subtextColor = isDark ? VelixPalette.nightMuted : VelixPalette.muted;
    final borderColor = isDark ? VelixPalette.nightLine : VelixPalette.line;
    final innerBg = isDark ? VelixPalette.nightStone3 : VelixPalette.stone;

    final allBookings = ref.watch(partnerBookingsProvider).value ?? [];
    final booking = widget.booking ?? allBookings.where((b) => b.status == BookingStatus.confirmed).firstOrNull;

    final customerName = booking?.userName.isNotEmpty == true ? booking!.userName : 'Customer';
    final vehicleName = booking?.carName.isNotEmpty == true ? booking!.carName : 'Selected Vehicle';
    final refCode = booking == null ? '' : bookingReference(booking.id);
    final location = booking?.pickupLocation ?? '';
    final carImg = booking?.carImage.isNotEmpty == true ? booking!.carImage : CarImageCatalog.toyotaCamry;

    return Scaffold(
      backgroundColor: scaffoldBg,
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new, color: textColor, size: 16),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go(AppRoutes.verifyPickup1);
            }
          },
        ),
        title: Text(
          'Pickup Verification',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: textColor),
        ),
        actions: [
          IconButton(
            icon: Icon(isDark ? Icons.light_mode_outlined : Icons.brightness_2_outlined, color: textColor),
            onPressed: () {
              ref.read(appThemeModeProvider.notifier).state = isDark ? ThemeMode.light : ThemeMode.dark;
            },
          ),
          Stack(
            children: [
              IconButton(
                icon: Icon(Icons.notifications_none, color: textColor),
                onPressed: () => context.go(AppRoutes.partnerTripUpdates),
              ),
              Positioned(
                right: 12,
                top: 12,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(color: VelixPalette.copper, shape: BoxShape.circle),
                ),
              ),
            ],
          ),
        ],
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          children: [
            // Selected Customer Summary Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: borderColor),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.network(
                          carImg,
                          width: 55,
                          height: 44,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => CircleAvatar(
                            radius: 20,
                            backgroundColor: const Color(0xFFFCE7F3),
                            child: Text(
                              customerName.isNotEmpty ? customerName[0] : 'C',
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFFDB2777)),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              customerName,
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: textColor),
                            ),
                            Text(
                              vehicleName,
                              style: TextStyle(fontSize: 12, color: subtextColor),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: innerBg,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: borderColor),
                        ),
                        child: Text(
                          refCode,
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: textColor),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(child: _buildDetailTile('Location', location, innerBg, textColor, subtextColor)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // OTP Input Card
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: borderColor),
              ),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: VelixPalette.copper.withValues(alpha: isDark ? 0.2 : 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.pin_outlined, color: VelixPalette.copper, size: 30),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Enter Booking Reference',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: textColor),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Ask $customerName for the booking number on their booking in the Velix app (it starts with BK-). '
                    'Type it or paste it; with or without "BK-" is fine.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: subtextColor, height: 1.4),
                  ),
                  const SizedBox(height: 24),

                  // One field: accepts the whole number pasted or typed (BK-7LVXAT, 7lvxat, "bk 7lv xat").
                  TextField(
                    controller: _code,
                    textAlign: TextAlign.center,
                    keyboardType: TextInputType.visiblePassword,
                    textCapitalization: TextCapitalization.characters,
                    autocorrect: false,
                    enableSuggestions: false,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9\- ]')),
                      LengthLimitingTextInputFormatter(16),
                      TextInputFormatter.withFunction(
                        (_, next) => next.copyWith(text: next.text.toUpperCase()),
                      ),
                    ],
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => _verifyCode(booking),
                    style: VelixTypography.number(
                      TextStyle(fontSize: 22, color: textColor, letterSpacing: 3),
                      weight: FontWeight.w700,
                    ),
                    decoration: InputDecoration(
                      hintText: 'BK-XXXXXX',
                      hintStyle: TextStyle(color: subtextColor, letterSpacing: 3),
                      filled: true,
                      fillColor: innerBg,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: borderColor)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: borderColor)),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: VelixPalette.copper, width: 2)),
                      suffixIcon: IconButton(
                        tooltip: 'Paste',
                        icon: const Icon(Icons.content_paste_rounded),
                        onPressed: _pasteCode,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton(
                      onPressed: _isLoading || _code.text.trim().isEmpty ? null : () => _verifyCode(booking),
                      style: FilledButton.styleFrom(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(VelixRadius.control)),
                      ),
                      child: _isLoading
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('Hand over the car', textAlign: TextAlign.center),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: AppBottomNavBar(
        currentIndex: 2,
        isPartner: true,
        onTap: (index) {
          switch (index) {
            case 0:
              context.go(AppRoutes.partnerHome);
              break;
            case 1:
              context.go(AppRoutes.myVehicles);
              break;
            case 2:
              context.go(AppRoutes.partnerBookings);
              break;
            case 3:
              context.go(AppRoutes.earnings);
              break;
            case 4:
              context.go(AppRoutes.partnerProfile);
              break;
          }
        },
      ),
    );
  }

  Widget _buildDetailTile(String label, String value, Color innerBg, Color textColor, Color subtextColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: innerBg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 10, color: subtextColor)),
          const SizedBox(height: 2),
          Text(value, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: textColor), overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }
}

/// True when [entered] is this booking's number, however it was typed or pasted: "BK-7LVXAT",
/// "7lvxat", "bk 7lv xat". The number is "BK-" plus the last 6 characters of the booking id.
bool referenceMatches(String entered, String bookingId) {
  var code = entered.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
  if (code.length == 8 && code.startsWith('BK')) code = code.substring(2);
  final id = bookingId.toUpperCase();
  final expected = id.length > 6 ? id.substring(id.length - 6) : id;
  return code.isNotEmpty && code == expected;
}
