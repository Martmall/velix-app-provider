// First run for partners: what Velix does for them in three short panels (earn from your cars;
// you accept every request before the customer pays; you're paid to your bank), then create
// an account or sign in.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:velix_core/velix_core.dart';

import '../../core/routing/routes.dart';

class VendorOnboarding1Screen extends StatefulWidget {
  const VendorOnboarding1Screen({super.key});

  @override
  State<VendorOnboarding1Screen> createState() => _VendorOnboarding1ScreenState();
}

class _VendorOnboarding1ScreenState extends State<VendorOnboarding1Screen> {
  final _pages = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final panels = <(String, String, Widget)>[
      (
        'Earn from your cars',
        'List your cars on Velix. Customers in Lagos and Abuja, checked by Velix, request them for the dates they need.',
        const _PhotoPanel(),
      ),
      (
        'Every request comes to you first',
        "You accept or decline before the customer pays. Nobody drives your car without your yes.",
        const _StepsPanel(),
      ),
      (
        'Paid to your bank',
        'Your share of each booking goes on your balance, and Velix pays it out to your bank account.',
        const _PayoutPanel(),
      ),
    ];

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const Padding(padding: EdgeInsets.only(top: 16, bottom: 8), child: VelixLogo(height: 44)),
            Text('PARTNER', style: text.labelMedium!.copyWith(letterSpacing: 2, color: scheme.secondary)),
            Expanded(
              child: PageView.builder(
                controller: _pages,
                itemCount: panels.length,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (_, i) {
                  final (title, body, visual) = panels[i];
                  return ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    children: [
                      SizedBox(height: 260, child: visual),
                      const SizedBox(height: 24),
                      Text(title, style: text.headlineSmall),
                      const SizedBox(height: 8),
                      Text(body, style: text.bodyLarge!.copyWith(color: scheme.onSurfaceVariant)),
                    ],
                  );
                },
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < panels.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _page ? 20 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: i == _page ? scheme.secondary : scheme.outlineVariant,
                      borderRadius: BorderRadius.circular(VelixRadius.full),
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
              child: Column(
                children: [
                  VelixButton('Become a partner', onPressed: () => context.push(AppRoutes.createAccount)),
                  const SizedBox(height: 10),
                  VelixButton.outlined('Sign in', onPressed: () => context.push(AppRoutes.partnerSignIn)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PhotoPanel extends StatelessWidget {
  const _PhotoPanel();

  @override
  Widget build(BuildContext context) => const CarPhoto('assets/images/range_rover_sunset.jpg', radius: VelixRadius.card, width: double.infinity);
}

class _StepsPanel extends StatelessWidget {
  const _StepsPanel();

  @override
  Widget build(BuildContext context) => const Center(
        child: StepList([
          ('A customer requests your car', 'With their dates', TicketStep.done),
          ('You accept or decline', 'Within the time shown', TicketStep.current),
          ('They pay, it is confirmed', 'Then you hand over the keys', TicketStep.upcoming),
        ]),
      );
}

class _PayoutPanel extends StatelessWidget {
  const _PayoutPanel();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Center(
      child: VelixGroup(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Example', style: text.labelMedium),
                const SizedBox(height: 4),
                VelixNum(formatNaira(170000), style: text.headlineSmall, weight: FontWeight.w700),
                Text('Your share of a 2-day booking at ₦85,000 a day', style: text.bodySmall),
              ],
            ),
          ),
          const VelixRow(icon: Icons.event_repeat_rounded, title: 'Scheduled payout', subtitle: 'To your bank account', value: 'Paid'),
        ],
      ),
    );
  }
}
