import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:velix_core/velix_core.dart';

/// The partner app's four hubs: Home, Bookings, Cars, Earnings (Account opens from Home).
/// The shell owns the navigation bar; screens inside it never draw their own. Each tab keeps
/// its own stack and scroll position.
///
/// The phone's Back button: inside a tab it goes back a screen; on the other tabs
/// it returns to Home; on Home it asks for a second press before closing the app.
class PartnerAppShell extends StatefulWidget {
  const PartnerAppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  static const destinations = [
    VelixDestination(label: 'Home', icon: Icons.home_outlined, selectedIcon: Icons.home_rounded),
    VelixDestination(label: 'Bookings', icon: Icons.confirmation_number_outlined, selectedIcon: Icons.confirmation_number),
    VelixDestination(label: 'Cars', icon: Icons.directions_car_outlined, selectedIcon: Icons.directions_car),
    VelixDestination(label: 'Earnings', icon: Icons.account_balance_wallet_outlined, selectedIcon: Icons.account_balance_wallet),
  ];

  static const exitWindow = Duration(seconds: 2);

  @override
  State<PartnerAppShell> createState() => _PartnerAppShellState();
}

class _PartnerAppShellState extends State<PartnerAppShell> {
  DateTime? _lastBack;

  void _onBack() {
    final shell = widget.shell;
    if (shell.currentIndex != 0) {
      shell.goBranch(0);
      return;
    }
    final now = DateTime.now();
    if (_lastBack != null && now.difference(_lastBack!) < PartnerAppShell.exitWindow) {
      SystemNavigator.pop();
      return;
    }
    _lastBack = now;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Press back again to close Velix Partner'), duration: PartnerAppShell.exitWindow));
  }

  @override
  Widget build(BuildContext context) {
    final shell = widget.shell;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        body: shell,
        bottomNavigationBar: VelixNavBar(
          destinations: PartnerAppShell.destinations,
          selectedIndex: shell.currentIndex,
          // Tapping the current tab again goes back to its first screen.
          onSelected: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
        ),
      ),
    );
  }
}
