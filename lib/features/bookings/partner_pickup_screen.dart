import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:velix_core/velix_core.dart';

import '../../core/routing/routes.dart';
import '../../providers/partner_app_providers.dart';

/// Opens the camera (never the gallery) and returns the photo's path, or null if the partner
/// backed out. A provider so tests can stand in for the camera.
final pickupCameraProvider = Provider<Future<String?> Function()>((ref) => () async {
      final shot = await ImagePicker().pickImage(
        source: ImageSource.camera,
        imageQuality: 75,
        maxWidth: 1800,
        preferredCameraDevice: CameraDevice.rear,
      );
      return shot?.path;
    });

/// The partner's side of the pickup handover (velix-web pickup.service.ts) and, with [isReturn],
/// of the car return (return.service.ts): the same steps the other way round. The server checks
/// every step; this screen walks the partner through them in order:
///   1. start: opens a pickup for the booking (allowed from a few hours before pickup time).
///   2. photos: one camera photo per angle the admin asks for, each uploaded as it's taken.
///   3. inspection: mileage, fuel, the checklist (OK or a problem, with a note), and notes.
///   4. wait while the customer reads and signs in their app (checked every few seconds).
///   5. code: the customer shows a 6-digit code; it is checked by the server, which then
///      hands the car over (booking CONFIRMED -> ACTIVE). Wrong codes count down to a lock.
/// The partner can stop the pickup at any step before the handover, with a reason.
///
/// A return (booking ACTIVE) differs in: the customer agrees with the return statement or says
/// what's wrong (a dispute opens) instead of signing; their code closes the rental (ACTIVE ->
/// COMPLETED, earnings posted); and afterwards the partner clears the car, which its next pickup
/// waits for.
class PartnerPickupScreen extends ConsumerStatefulWidget {
  final String bookingId;

  /// Shown in the header while the pickup loads (e.g. the booking tapped in the list).
  final BookingModel? booking;

  /// The car return instead of the pickup.
  final bool isReturn;

  const PartnerPickupScreen({super.key, required this.bookingId, this.booking, this.isReturn = false});

  @override
  ConsumerState<PartnerPickupScreen> createState() => _PartnerPickupScreenState();
}

class _PartnerPickupScreenState extends ConsumerState<PartnerPickupScreen> {
  static const _every = Duration(seconds: 4);

  BookingPickup? _pickup;
  String? _error;
  bool _busy = false;
  String? _uploading;
  Timer? _poll;

  // Inspection form.
  final _odometer = TextEditingController();
  final _notes = TextEditingController();
  int? _fuel;
  final Map<String, bool> _ok = {};
  final Map<String, TextEditingController> _problem = {};

  final _code = TextEditingController();
  final _clearNotes = TextEditingController();

  bool get _return => widget.isReturn;
  String get _noun => _return ? 'return' : 'pickup';
  String get _nounTitle => _return ? 'Return' : 'Pickup';
  PickupSession? get _session => _pickup?.session;

  // The two repositories share these calls; the return adds clear().
  IPickupRepository get _pickups => ref.read(pickupRepoProvider);
  IReturnRepository get _returns => ref.read(returnRepoProvider);
  Future<BookingPickup> _forBooking(String id) => _return ? _returns.forBooking(id) : _pickups.forBooking(id);
  Future<PickupSession> _openCall(String id) => _return ? _returns.open(id) : _pickups.open(id);
  Future<PickupSession> _upload(String id, {required String angle, required String path, required DateTime capturedAt}) => _return
      ? _returns.uploadPhoto(id, angle: angle, path: path, capturedAt: capturedAt)
      : _pickups.uploadPhoto(id, angle: angle, path: path, capturedAt: capturedAt);
  Future<PickupSession> _inspect(String id,
          {required int odometerKm, required int fuelEighths, required Map<String, ChecklistAnswer> checklist, String? conditionNotes}) =>
      _return
          ? _returns.saveInspection(id, odometerKm: odometerKm, fuelEighths: fuelEighths, checklist: checklist, conditionNotes: conditionNotes)
          : _pickups.saveInspection(id, odometerKm: odometerKm, fuelEighths: fuelEighths, checklist: checklist, conditionNotes: conditionNotes);
  Future<PickupSession> _completeCall(String id, String code) => _return ? _returns.complete(id, code) : _pickups.complete(id, code);
  Future<PickupSession> _cancelCall(String id, String why) => _return ? _returns.cancel(id, why) : _pickups.cancel(id, why);

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(_every, (_) {
      // Only while waiting on the customer; elsewhere the partner's own taps change the state.
      final s = _session?.status;
      if (!_busy && (s == PickupStatus.inspected || s == PickupStatus.signed)) _load(quiet: true);
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _odometer.dispose();
    _notes.dispose();
    _code.dispose();
    _clearNotes.dispose();
    for (final c in _problem.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _show(PickupSession? s) {
    setState(() {
      _pickup = BookingPickup(session: s, canOpen: _pickup?.canOpen ?? false);
      _error = null;
    });
    _afterChange(s);
  }

  void _afterChange(PickupSession? s) {
    if (s?.status == PickupStatus.completed) {
      _poll?.cancel();
      ref.invalidate(partnerBookingsProvider);
      if (_return) ref.invalidate(unclearedReturnsProvider);
    }
  }

  Future<void> _load({bool quiet = false}) async {
    try {
      final pickup = await _forBooking(widget.bookingId);
      if (!mounted) return;
      setState(() {
        _pickup = pickup;
        _error = null;
      });
      _afterChange(pickup.session);
    } catch (e) {
      if (!mounted || quiet) return;
      setState(() => _error = ApiClient.parseErrorMessage(e));
    }
  }

  Future<void> _run(Future<PickupSession> Function() call, {String? done}) async {
    setState(() => _busy = true);
    try {
      final s = await call();
      if (!mounted) return;
      _show(s);
      if (done != null) VelixToast.showSuccess(context, done);
    } catch (e) {
      if (!mounted) return;
      VelixToast.showError(context, ApiClient.parseErrorMessage(e));
      _load(quiet: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open() => _run(() => _openCall(widget.bookingId));

  Future<void> _takePhoto(PickupSession s, String angle) async {
    final path = await ref.read(pickupCameraProvider)();
    if (path == null || !mounted) return;
    // The server checks the time against the pickup's own clock, so send when it was taken.
    final takenAt = DateTime.now();
    setState(() => _uploading = angle);
    try {
      final next = await _upload(s.id, angle: angle, path: path, capturedAt: takenAt);
      if (mounted) _show(next);
    } catch (e) {
      if (mounted) VelixToast.showError(context, ApiClient.parseErrorMessage(e));
    } finally {
      if (mounted) setState(() => _uploading = null);
    }
  }

  String? _inspectionProblem(PickupSession s) {
    final km = int.tryParse(_odometer.text.replaceAll(',', '').trim());
    if (km == null) return 'Enter the mileage on the dashboard.';
    if (_return && s.pickupOdometerKm != null && km < s.pickupOdometerKm!) {
      return 'The mileage can\'t be lower than at pickup (${_thousands(s.pickupOdometerKm!)} km).';
    }
    if (_fuel == null) return 'Choose the fuel level.';
    for (final item in s.checklistItems) {
      if (_ok[item.key] == false && (_problem[item.key]?.text.trim() ?? '').isEmpty) {
        return 'Say what is wrong with: ${item.label}.';
      }
    }
    return null;
  }

  Future<void> _saveInspection(PickupSession s) async {
    final problem = _inspectionProblem(s);
    if (problem != null) {
      VelixToast.showError(context, problem);
      return;
    }
    final checklist = {
      for (final item in s.checklistItems)
        item.key: ChecklistAnswer(ok: _ok[item.key] ?? true, note: _problem[item.key]?.text),
    };
    await _run(
      () => _inspect(
        s.id,
        odometerKm: int.parse(_odometer.text.replaceAll(',', '').trim()),
        fuelEighths: _fuel!,
        checklist: checklist,
        conditionNotes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
      ),
      done: _return ? 'Inspection saved. The customer can now confirm.' : 'Inspection saved. The customer can now sign.',
    );
  }

  Future<void> _complete(PickupSession s, String code) async {
    if (code.length != 6 || _busy) return;
    setState(() => _busy = true);
    try {
      final next = await _completeCall(s.id, code);
      if (!mounted) return;
      _show(next);
      HapticFeedback.mediumImpact();
    } catch (e) {
      if (!mounted) return;
      _code.clear();
      VelixToast.showError(context, ApiClient.parseErrorMessage(e));
      _load(quiet: true); // picks up a lock after too many wrong codes
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel(PickupSession s) async {
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Stop this $_noun?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('The photos and inspection are kept on record. You can start again later.'),
            const SizedBox(height: 12),
            TextField(
              controller: reason,
              autofocus: true,
              maxLength: 200,
              decoration: InputDecoration(
                labelText: 'Why?',
                hintText: _return ? 'e.g. Customer is keeping the car another hour' : 'e.g. Customer didn\'t bring their licence',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep going')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Theme.of(ctx).colorScheme.error),
            child: Text('Stop $_noun'),
          ),
        ],
      ),
    );
    final why = reason.text.trim();
    reason.dispose();
    if (ok != true || !mounted) return;
    if (why.length < 3) {
      VelixToast.showError(context, 'Say why you are stopping the $_noun.');
      return;
    }
    await _run(() => _cancelCall(s.id, why), done: '$_nounTitle stopped.');
  }

  Future<void> _clear(PickupSession s) async {
    final notes = _clearNotes.text.trim();
    await _run(() => _returns.clear(s.id, notes: notes.isEmpty ? null : notes), done: 'Car cleared. It can go out again.');
    ref.invalidate(unclearedReturnsProvider);
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.partnerBookings);
    }
  }

  bool _live(PickupSession? s) =>
      s != null && s.status != PickupStatus.completed && s.status != PickupStatus.cancelled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = _session;
    final b = widget.booking;
    return Scaffold(
      backgroundColor: scheme.surface,
      appBar: AppBar(
        backgroundColor: scheme.surface,
        leading: IconButton(icon: const Icon(Icons.arrow_back), tooltip: 'Back', onPressed: _back),
        title: Text(b == null ? _nounTitle : '$_nounTitle · ${bookingReference(b.id)}'),
        actions: [
          if (_live(s))
            TextButton(
              onPressed: _busy ? null : () => _cancel(s!),
              style: TextButton.styleFrom(foregroundColor: scheme.error),
              child: const Text('Stop'),
            ),
        ],
      ),
      body: _pickup == null
          ? (_error == null
              ? const Center(child: CircularProgressIndicator())
              : VelixStatePanel.error(message: _error, onRetry: _load))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.only(top: 8, bottom: 24),
                children: _content(s),
              ),
            ),
      bottomNavigationBar: _pickup == null ? null : _dock(s),
    );
  }

  Widget? _dock(PickupSession? s) {
    if (!_live(s)) {
      if (s?.status == PickupStatus.completed) {
        if (_return && !s!.cleared) {
          return VelixDockButton(label: 'Clear the car', busy: _busy, onPressed: () => _clear(s));
        }
        return VelixDockButton(label: 'Done', onPressed: () => context.go(AppRoutes.partnerBookings));
      }
      return VelixDockButton(label: 'Start $_noun', busy: _busy, onPressed: _pickup!.canOpen ? _open : null);
    }
    if (s!.status == PickupStatus.open && s.allPhotosTaken) {
      return VelixDockButton(label: 'Save inspection', busy: _busy, onPressed: () => _saveInspection(s));
    }
    return null;
  }

  List<Widget> _content(PickupSession? s) {
    const gap = SizedBox(height: 16);
    final b = widget.booking;
    final who = b == null || b.userName.isEmpty ? 'the customer' : b.userName;

    if (!_live(s) && s?.status != PickupStatus.completed) {
      return [
        if (s?.status == PickupStatus.cancelled)
          VelixBanner(
            tone: BannerTone.neutral,
            icon: Icons.restart_alt,
            title: '$_nounTitle stopped',
            body: s!.cancelReason == null ? 'Start again when you are both ready.' : '"${s.cancelReason}". Start again when you are both ready.',
          )
        else if (_return)
          VelixBanner(
            tone: _pickup!.canOpen ? BannerTone.success : BannerTone.neutral,
            icon: Icons.assignment_return_outlined,
            title: _pickup!.canOpen ? 'Ready when $who brings the car back' : 'This car isn\'t out on a trip',
            body: _pickup!.canOpen
                ? 'You\'ll photograph the car and note mileage, fuel and condition. $who sees what changed since pickup, confirms, and shows you a code.'
                : 'A return can start once the car has been picked up.',
          )
        else
          VelixBanner(
            tone: _pickup!.canOpen ? BannerTone.success : BannerTone.neutral,
            icon: Icons.handshake_outlined,
            title: _pickup!.canOpen ? 'Ready when you meet $who' : 'Not time yet',
            body: _pickup!.canOpen
                ? 'You\'ll photograph the car, note mileage, fuel and condition, then $who signs and shows you a code.'
                : 'You can start the pickup closer to the pickup time.',
          ),
        gap,
        PickupProgress(session: null, forCustomer: false, isReturn: _return),
      ];
    }

    switch (s!.status) {
      case PickupStatus.open:
        return [
          if (!s.allPhotosTaken)
            VelixBanner(
              tone: BannerTone.warning,
              icon: Icons.photo_camera_outlined,
              title: 'Photograph the car',
              body: 'Tap each box to take that photo with the camera. ${s.photosTaken} of ${s.requiredPhotos.length} done.',
            )
          else
            const VelixBanner(
              tone: BannerTone.success,
              icon: Icons.check_circle_outline,
              title: 'Photos done',
              body: 'Now note the mileage, fuel and condition. Tap a photo to take it again.',
            ),
          gap,
          _padded(PickupPhotoGrid(
            session: s,
            busyAngle: _uploading,
            onTake: _uploading == null && !_busy ? (a) => _takePhoto(s, a) : null,
          )),
          if (s.allPhotosTaken) ...[gap, ..._inspectionForm(s)],
        ];
      case PickupStatus.inspected:
        return [
          VelixBanner(
            tone: BannerTone.warning,
            icon: Icons.hourglass_top_rounded,
            title: _return ? 'Waiting for $who to confirm' : 'Waiting for $who to sign',
            body: _return
                ? 'They are checking what changed since pickup in their app. This page updates by itself.'
                : 'They are checking the photos and your inspection in their app. This page updates by itself.',
          ),
          gap,
          PickupProgress(session: s, forCustomer: false),
          gap,
          if (_return) ...[
            _section('Since pickup'),
            ReturnComparisonCard(session: s),
          ] else ...[
            _section('Your inspection'),
            PickupInspectionSummary(session: s),
          ],
        ];
      case PickupStatus.signed:
        final locked = s.codeLockedUntil != null && s.codeLockedUntil!.isAfter(DateTime.now());
        return [
          if (_return && s.acknowledgement?.agreed == false)
            VelixBanner(
              tone: BannerTone.warning,
              icon: Icons.gavel_outlined,
              title: '${s.signedName ?? 'The customer'} disagreed',
              body: '${s.acknowledgement?.note == null ? '' : 'They said: "${s.acknowledgement!.note}" '}Velix will review it. Ask for their return code to finish the return.',
            )
          else
            VelixBanner(
              tone: BannerTone.success,
              icon: _return ? Icons.check_circle_outline : Icons.draw_outlined,
              title: '${s.signedName ?? 'The customer'} has ${_return ? 'confirmed' : 'signed'}',
              body: 'Ask them to show the $_noun code in their app, and type it in.',
            ),
          gap,
          if (locked)
            Countdown(
              until: s.codeLockedUntil,
              onDone: () => _load(quiet: true),
              builder: (left) => VelixBanner(
                tone: BannerTone.alert,
                icon: Icons.lock_clock_outlined,
                title: 'Too many wrong codes',
                body: 'Try again in ${formatDuration(left ?? Duration.zero)}. Check that the customer is reading their latest code.',
              ),
            )
          else ...[
            _section('$_nounTitle code'),
            _padded(VelixCodeField(controller: _code, onCompleted: (c) => _complete(s, c))),
            const SizedBox(height: 8),
            _padded(Text(
              _busy ? 'Checking…' : 'The code works once and changes every few minutes.',
              style: Theme.of(context).textTheme.bodySmall!.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
            )),
          ],
          gap,
          PickupProgress(session: s, forCustomer: false),
        ];
      case PickupStatus.completed when _return:
        return [
          if (s.cleared)
            const VelixBanner(
              tone: BannerTone.success,
              icon: Icons.verified_outlined,
              title: 'Car cleared',
              body: 'The rental is complete and the car can go out on its next booking.',
            )
          else
            const VelixBanner(
              tone: BannerTone.warning,
              icon: Icons.cleaning_services_outlined,
              title: 'Car returned. Clear it when it\'s ready',
              body: 'The rental is complete. Check the car over, clean and refuel it, then clear it. Its next pickup waits until you do.',
            ),
          gap,
          if (!s.cleared) ...[
            _padded(VelixField(
              label: 'Clearance notes (optional)',
              hint: 'e.g. Washed, refuelled, tyre replaced',
              controller: _clearNotes,
              maxLines: 2,
              maxLength: 1000,
              enabled: !_busy,
            )),
            gap,
          ],
          _section('Since pickup'),
          ReturnComparisonCard(session: s),
          gap,
          PickupProgress(session: s, forCustomer: false),
        ];
      case PickupStatus.completed:
        return [
          VelixBanner(
            tone: BannerTone.success,
            icon: Icons.key_outlined,
            title: 'Car handed over',
            body: 'The trip has started. ${who[0].toUpperCase()}${who.substring(1)} has the car until the return time.',
          ),
          gap,
          PickupProgress(session: s, forCustomer: false),
          gap,
          _section('Inspection at pickup'),
          PickupInspectionSummary(session: s),
        ];
      case PickupStatus.cancelled:
        return const [];
    }
  }

  List<Widget> _inspectionForm(PickupSession s) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return [
      _section('Inspection'),
      _padded(VelixField(
        label: 'Mileage (km)',
        controller: _odometer,
        helper: _return && s.pickupOdometerKm != null ? 'At pickup: ${_thousands(s.pickupOdometerKm!)} km' : null,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(7)],
        enabled: !_busy,
      )),
      const SizedBox(height: 12),
      _padded(Text('Fuel', style: text.titleSmall)),
      const SizedBox(height: 6),
      VelixChoiceChips<int>(
        options: const [0, 1, 2, 3, 4, 5, 6, 7, 8],
        selected: _fuel ?? -1,
        onSelected: (v) => setState(() => _fuel = v),
        labelOf: fuelLabel,
      ),
      const SizedBox(height: 16),
      _padded(Text('Checklist', style: text.titleSmall)),
      const SizedBox(height: 4),
      for (final item in s.checklistItems)
        _padded(Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(item.label, style: text.bodyMedium)),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, label: Text('OK')),
                    ButtonSegment(value: false, label: Text('Problem')),
                  ],
                  selected: {_ok[item.key] ?? true},
                  showSelectedIcon: false,
                  onSelectionChanged: _busy ? null : (v) => setState(() => _ok[item.key] = v.first),
                ),
              ],
            ),
            if (_ok[item.key] == false)
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 4),
                child: VelixField(
                  label: 'What\'s wrong?',
                  controller: _problem.putIfAbsent(item.key, TextEditingController.new),
                  maxLength: 200,
                  enabled: !_busy,
                ),
              ),
            Divider(height: 16, color: scheme.outlineVariant),
          ],
        )),
      const SizedBox(height: 4),
      _padded(VelixField(
        label: 'Other notes (optional)',
        hint: 'Scratches, dents, anything the customer should know',
        controller: _notes,
        maxLines: 3,
        maxLength: 1000,
        enabled: !_busy,
      )),
    ];
  }

  Widget _padded(Widget child) =>
      Padding(padding: const EdgeInsets.symmetric(horizontal: VelixSpacing.gutter), child: child);

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.fromLTRB(VelixSpacing.gutter, 0, VelixSpacing.gutter, 8),
        child: Text(title, style: Theme.of(context).textTheme.titleMedium),
      );
}

String _thousands(int n) => n.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');
