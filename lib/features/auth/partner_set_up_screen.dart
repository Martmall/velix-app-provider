// Business verification: the business name and its CAC registration document, uploaded for
// Velix to review (POST /provider/documents). Until it's approved, the partner can set up their
// cars, but they don't go live. Reachable after sign-up and from Account.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:velix_core/velix_core.dart';

import '../../core/routing/routes.dart';
import '../../providers/partner_app_providers.dart';

class PartnerSetUpScreen extends ConsumerStatefulWidget {
  const PartnerSetUpScreen({super.key});

  @override
  ConsumerState<PartnerSetUpScreen> createState() => _PartnerSetUpScreenState();
}

class _PartnerSetUpScreenState extends ConsumerState<PartnerSetUpScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _businessName;
  UploadFile? _document;
  bool _isLoading = false;
  bool _sent = false;

  @override
  void initState() {
    super.initState();
    _businessName = TextEditingController(text: ref.read(partnerAuthProvider).user?.businessName ?? '');
  }

  @override
  void dispose() {
    _businessName.dispose();
    super.dispose();
  }

  Future<void> _pickDocument() async {
    final result = await ImagePickerModal.show(context: context, title: 'Your CAC registration document', isDocument: true, category: 'cac');
    if (result != null && mounted) setState(() => _document = result);
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final document = _document;
    if (document == null) {
      VelixToast.showInfo(context, 'Attach your CAC registration document (PDF or photo).');
      return;
    }
    setState(() => _isLoading = true);
    final status = await ref.read(partnerAuthProvider.notifier).submitBusinessDocuments([document], businessName: _businessName.text.trim());
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _sent = status != null;
    });
    if (status == null) {
      VelixToast.showError(context, ref.read(partnerAuthProvider).error ?? "The upload didn't go through. Please try again.");
    } else {
      ref.invalidate(partnerVerificationProvider);
    }
  }

  void _toHome() => context.go(AppRoutes.partnerHome);

  @override
  Widget build(BuildContext context) {
    if (_sent) {
      return Scaffold(
        bottomNavigationBar: VelixDock(child: VelixButton('Add your first car', onPressed: () {
          context.go(AppRoutes.partnerHome);
          context.push(AppRoutes.addVehicle);
        })),
        body: SafeArea(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const VelixStatePanel(
                  icon: Icons.hourglass_top_rounded,
                  title: 'Your business is in review',
                  message: "We'll tell you when it's checked. Meanwhile you can add your cars; they go live once you're verified and each listing is approved.",
                ),
                VelixButton.quiet('Go to Home', onPressed: _toHome),
              ],
            ),
          ),
        ),
      );
    }

    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final doc = _document;
    return Scaffold(
      appBar: VelixTopBar(actions: [VelixButton.quiet('Skip for now', onPressed: _toHome)]),
      bottomNavigationBar: VelixDock(child: VelixButton('Send for review', busy: _isLoading, onPressed: _submit)),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            const VelixPageTitle(
              'Verify your business',
              subtitle: 'Velix checks every partner before their cars go live. It usually takes a day.',
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: VelixField(
                label: 'Business name',
                controller: _businessName,
                textCapitalization: TextCapitalization.words,
                hint: 'As registered with the CAC',
                validator: (v) => (v ?? '').trim().length < 2 ? 'Enter your business name' : null,
              ),
            ),
            const SizedBox(height: 16),
            VelixGroup(
              children: [
                VelixRow(
                  icon: doc == null ? Icons.description_outlined : Icons.check_rounded,
                  title: 'CAC registration document',
                  subtitle: doc == null ? 'PDF or a clear photo, up to 10 MB' : '${doc.name} · tap to replace',
                  trailing: doc == null ? const VelixTag('Attach', tone: VelixTagTone.brand) : const VelixTag('Attached', tone: VelixTagTone.success),
                  onTap: _pickDocument,
                ),
              ],
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'Only the Velix team reviewing your business sees this document.',
                style: text.bodySmall!.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
