// Add or edit a car: photos, what the car is, the day price, where it's picked up, what's
// included and a description. Only what the vehicle API stores is asked for. A new listing (or a
// refused one, once edited) goes to Velix for review before customers see it.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:velix_core/velix_core.dart';

import '../../core/routing/routes.dart';
import '../../providers/partner_app_providers.dart';

class AddVehicleScreen extends ConsumerStatefulWidget {
  const AddVehicleScreen({super.key, this.initialCar});

  final CarModel? initialCar;

  @override
  ConsumerState<AddVehicleScreen> createState() => _AddVehicleScreenState();
}

class _AddVehicleScreenState extends ConsumerState<AddVehicleScreen> {
  final _formKey = GlobalKey<FormState>();

  // The backend's VehicleCategory values, with the labels the web app uses.
  static const _categories = {
    'SEDAN': 'Sedan',
    'SUV': 'SUV',
    'HATCHBACK': 'Hatchback',
    'LUXURY': 'Luxury',
    'VAN_MINIBUS': 'Van / Minibus',
    'PICKUP_TRUCK': 'Pickup truck',
  };
  static const _transmissions = ['Automatic', 'Manual'];
  static const _fuels = ['Petrol', 'Diesel', 'Hybrid', 'Electric'];
  static const _seatOptions = [2, 4, 5, 7, 8, 12];
  static const _cities = ['Lagos', 'Abuja'];
  static const _featureOptions = ['Air conditioning', 'Bluetooth', 'Apple CarPlay / Android Auto', 'Reverse camera', 'GPS navigation', 'Leather seats', 'Sunroof', 'Keyless entry'];

  late final TextEditingController _name;
  late final TextEditingController _make;
  late final TextEditingController _year;
  late final TextEditingController _plate;
  late final TextEditingController _colour;
  late final TextEditingController _price;
  late final TextEditingController _area;
  late final TextEditingController _description;

  String _category = 'SEDAN';
  String _transmission = 'Automatic';
  String _fuel = 'Petrol';
  int _seats = 5;
  String _city = 'Lagos';
  final Set<String> _features = {};
  bool _live = true;
  bool _saving = false;

  // Photos already on the listing (URLs) plus newly picked ones, uploaded with the save.
  final List<String> _photos = [];
  final List<UploadFile> _newPhotos = [];
  int get _photoCount => _photos.length + _newPhotos.length;
  bool get _editing => widget.initialCar != null;

  @override
  void initState() {
    super.initState();
    final c = widget.initialCar;
    final location = (c?.location ?? '').split(',').map((p) => p.trim()).where((p) => p.isNotEmpty).toList();
    _name = TextEditingController(text: c?.name ?? '');
    _make = TextEditingController(text: c?.brand ?? '');
    _year = TextEditingController(text: c?.year?.toString() ?? '');
    _plate = TextEditingController(text: c?.licensePlate ?? '');
    _colour = TextEditingController();
    _price = TextEditingController(text: c == null ? '' : c.pricePerDay.toStringAsFixed(0));
    _area = TextEditingController(text: location.isEmpty ? '' : location.first);
    _description = TextEditingController(text: c?.description ?? '');
    if (c != null) {
      final cat = c.category.toUpperCase().replaceAll(' / ', '_').replaceAll(' ', '_');
      _category = _categories.containsKey(cat) ? cat : _categories.entries.firstWhere((e) => e.value == c.category, orElse: () => const MapEntry('SEDAN', 'Sedan')).key;
      if (_transmissions.contains(c.transmission)) _transmission = c.transmission;
      if (_fuels.contains(c.fuelType)) _fuel = c.fuelType;
      if (_seatOptions.contains(c.seats)) _seats = c.seats;
      if (location.length > 1 && _cities.contains(location.last)) _city = location.last;
      _features.addAll(c.features);
      _live = c.status == 'AVAILABLE';
      // Only the listing's own photos -- never the placeholder shown when it has none.
      _photos.addAll(c.galleryImages.where((img) => img.startsWith('http') && !img.contains('images.unsplash.com')).toSet());
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _make, _year, _plate, _colour, _price, _area, _description]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _addPhoto() async {
    if (_photoCount >= 10) {
      VelixToast.showInfo(context, 'A listing can have up to 10 photos.');
      return;
    }
    final photo = await ImagePickerModal.show(context: context, title: 'Add a photo of the car', isVehicle: true, category: 'vehicle');
    if (photo != null && mounted) setState(() => _newPhotos.add(photo));
  }

  ImageProvider _photoAt(int i) {
    if (i < _photos.length) return NetworkImage(_photos[i]);
    final f = _newPhotos[i - _photos.length];
    if (f.bytes != null) return MemoryImage(f.bytes!);
    return FileImage(File(f.path!));
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_photoCount == 0) {
      VelixToast.showInfo(context, 'Add at least one photo of the car.');
      return;
    }
    final make = _make.text.trim();
    final title = _name.text.trim();
    // "Toyota Land Cruiser Prado" with make "Toyota" -> model "Land Cruiser Prado".
    final model = title.toLowerCase().startsWith(make.toLowerCase()) && title.length > make.length ? title.substring(make.length).trim() : title;
    final draft = VehicleDraft(
      id: widget.initialCar?.id,
      title: title,
      make: make,
      model: model,
      year: int.parse(_year.text.trim()),
      dailyRate: double.parse(_price.text.trim()),
      category: _category,
      seats: _seats,
      transmission: _transmission,
      fuelType: _fuel.toLowerCase(),
      plateNumber: _plate.text.trim().toUpperCase(),
      color: _colour.text.trim().isEmpty ? null : _colour.text.trim(),
      description: _description.text.trim(),
      address: _area.text.trim(),
      city: _city,
      features: _features.toList(),
    );

    setState(() => _saving = true);
    try {
      final fleet = ref.read(fleetRepoProvider);
      await fleet.addVehicle(draft, photos: _newPhotos);
      final car = widget.initialCar;
      if (car != null && car.status != 'BOOKED') {
        final wanted = _live ? 'AVAILABLE' : 'UNAVAILABLE';
        if ((car.status == 'AVAILABLE') != _live) await fleet.setVehicleStatus(car.id, wanted);
      }
      ref.invalidate(partnerFleetProvider);
      if (!mounted) return;
      VelixToast.showSuccess(
        context,
        _editing
            ? (widget.initialCar!.refused ? 'Saved and sent back to Velix for review.' : 'Changes saved.')
            : 'Sent to Velix for review. It goes live once approved.',
      );
      context.canPop() ? context.pop() : context.go(AppRoutes.myVehicles);
    } catch (e) {
      if (mounted) VelixToast.showError(context, ApiClient.parseErrorMessage(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _chips<T>(List<T> options, T selected, ValueChanged<T> onSelected, {String Function(T)? label}) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final o in options)
            ChoiceChip(label: Text(label?.call(o) ?? '$o'), selected: o == selected, onSelected: (_) => setState(() => onSelected(o))),
        ],
      );

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Text(text, style: Theme.of(context).textTheme.labelMedium!.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final verification = ref.watch(partnerVerificationProvider).valueOrNull;
    final car = widget.initialCar;

    return Scaffold(
      appBar: VelixTopBar(title: _editing ? 'Edit car' : 'Add a car'),
      bottomNavigationBar: VelixDock(
        child: VelixButton(_editing ? 'Save changes' : 'Send for review', busy: _saving, onPressed: _save),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            if (verification != null && !verification.isApproved) ...[
              VelixBanner(
                tone: BannerTone.warning,
                icon: Icons.business_outlined,
                title: verification.isPending ? 'Your business is in review' : 'Verify your business',
                body: verification.isPending
                    ? 'You can add cars now; they go live once your business is verified.'
                    : 'Cars go live only for verified partners.',
                trailing: verification.isPending ? null : VelixButton.quiet('Verify', onPressed: () => context.push(AppRoutes.partnerSetUp)),
              ),
              const SizedBox(height: 8),
            ],
            if (car != null && car.refused)
              VelixBanner(
                tone: BannerTone.alert,
                icon: Icons.error_outline_rounded,
                title: 'Velix didn\'t approve this listing',
                body: (car.moderationReason ?? '').isEmpty ? 'Fix it and save: it goes back for review.' : '${car.moderationReason}. Fix it and save: it goes back for review.',
              ),

            VelixSection(
              title: 'Photos',
              padChild: false,
              child: SizedBox(
                height: 104,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    for (var i = 0; i < _photoCount; i++)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Stack(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(VelixRadius.strip),
                              child: Image(image: _photoAt(i), width: 132, height: 104, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(width: 132, height: 104, color: scheme.surfaceContainer)),
                            ),
                            if (i == 0)
                              const Positioned(left: 6, bottom: 6, child: VelixTag('Cover', tone: VelixTagTone.neutral)),
                            Positioned(
                              right: 2,
                              top: 2,
                              child: VelixIconButton(Icons.close_rounded, tooltip: 'Remove photo', onPhoto: true, onPressed: () => setState(() {
                                if (i < _photos.length) {
                                  _photos.removeAt(i);
                                } else {
                                  _newPhotos.removeAt(i - _photos.length);
                                }
                              })),
                            ),
                          ],
                        ),
                      ),
                    if (_photoCount < 10)
                      InkWell(
                        onTap: _addPhoto,
                        borderRadius: BorderRadius.circular(VelixRadius.strip),
                        child: Container(
                          width: 132,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(VelixRadius.strip),
                            border: Border.all(color: scheme.outline),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.add_a_photo_outlined, color: scheme.onSurfaceVariant),
                              const SizedBox(height: 6),
                              Text('Add photo', style: text.labelLarge),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
              child: Text('Up to 10 clear photos of this exact car: front, back, sides and inside. The first is the cover.',
                  style: text.bodySmall!.copyWith(color: scheme.onSurfaceVariant)),
            ),

            VelixSection(
              title: 'The car',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  VelixField(
                    label: 'Make',
                    controller: _make,
                    hint: 'e.g. Toyota',
                    textCapitalization: TextCapitalization.words,
                    validator: (v) => (v ?? '').trim().isEmpty ? 'Enter the make' : null,
                  ),
                  const SizedBox(height: 12),
                  VelixField(
                    label: 'Model, as customers will see it',
                    controller: _name,
                    hint: 'e.g. Toyota Camry',
                    textCapitalization: TextCapitalization.words,
                    validator: (v) => (v ?? '').trim().length < 2 ? 'Enter the model' : null,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: VelixField(
                          label: 'Year',
                          controller: _year,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
                          validator: (v) {
                            final y = int.tryParse((v ?? '').trim());
                            return y == null || y < 1990 || y > DateTime.now().year + 1 ? 'Enter the year' : null;
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: VelixField(
                          label: 'Plate number',
                          controller: _plate,
                          textCapitalization: TextCapitalization.characters,
                          validator: (v) => (v ?? '').trim().length < 4 ? 'Enter the plate' : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  VelixField(label: 'Colour (optional)', controller: _colour, textCapitalization: TextCapitalization.words),
                  _label('Type'),
                  _chips(_categories.keys.toList(), _category, (v) => _category = v, label: (k) => _categories[k]!),
                  _label('Transmission'),
                  _chips(_transmissions, _transmission, (v) => _transmission = v),
                  _label('Fuel'),
                  _chips(_fuels, _fuel, (v) => _fuel = v),
                  _label('Seats'),
                  _chips(_seatOptions, _seats, (v) => _seats = v),
                ],
              ),
            ),

            VelixSection(
              title: 'Price',
              child: VelixField(
                label: 'Price per day (₦)',
                controller: _price,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                helper: "Customers pay this per day, plus Velix's service fee and VAT.",
                validator: (v) => (int.tryParse((v ?? '').trim()) ?? 0) <= 0 ? 'Enter the price per day' : null,
              ),
            ),

            VelixSection(
              title: 'Pickup',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  VelixField(
                    label: 'Area or address',
                    controller: _area,
                    hint: 'e.g. Lekki Phase 1',
                    textCapitalization: TextCapitalization.words,
                    validator: (v) => (v ?? '').trim().length < 3 ? 'Enter where the car is picked up' : null,
                  ),
                  _label('City'),
                  _chips(_cities, _city, (v) => _city = v),
                ],
              ),
            ),

            VelixSection(
              title: "What's included",
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final f in {..._featureOptions, ..._features})
                    FilterChip(
                      label: Text(f),
                      selected: _features.contains(f),
                      onSelected: (on) => setState(() => on ? _features.add(f) : _features.remove(f)),
                    ),
                ],
              ),
            ),

            VelixSection(
              title: 'Description',
              child: VelixField(
                label: 'Anything customers should know (optional)',
                controller: _description,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                hint: 'Condition, rules (no smoking, fuel policy), what makes it a good rental',
              ),
            ),

            if (car != null && car.status != 'BOOKED')
              VelixSection(
                title: 'Availability',
                padChild: false,
                child: VelixGroup(
                  children: [
                    VelixRow(
                      icon: Icons.toggle_on_outlined,
                      title: _live ? 'Customers can request it' : 'Switched off',
                      subtitle: 'Switch it off while the car is away or not ready',
                      trailing: Switch(value: _live, onChanged: (v) => setState(() => _live = v)),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
