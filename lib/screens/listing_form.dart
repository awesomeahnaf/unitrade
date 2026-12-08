import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../models.dart';
import '../services/image_service.dart';
import '../services/product_service.dart';
import '../theme.dart';
import '../widgets.dart';
import 'map_screens.dart';

/// Used as the "Sell" tab (existing == null) and as the edit screen.
class ListingForm extends StatefulWidget {
  final Product? existing;
  final VoidCallback? onDone;
  const ListingForm({super.key, this.existing, this.onDone});
  @override
  State<ListingForm> createState() => _ListingFormState();
}

class _ListingFormState extends State<ListingForm> {
  final _key = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.existing?.title);
  late final _price = TextEditingController(text: widget.existing?.price.toString());
  late final _desc = TextEditingController(text: widget.existing?.description);
  late String _cat = widget.existing?.category ?? categories.first;
  late String _cond = widget.existing?.condition ?? 'Good';
  late PickupSpot? _spot = widget.existing?.pickup;
  Uint8List? _img;
  bool _busy = false, _photoBusy = false;
  String? _err;

  bool get _hasPhoto => _img != null || (widget.existing?.imageB64 ?? '').isNotEmpty;

  Future<void> _pick() async {
    try {
      final x = await ImagePicker().pickImage(
          source: ImageSource.gallery, maxWidth: 1400, maxHeight: 1400, imageQuality: 90);
      if (x == null) return;
      setState(() => _photoBusy = true);
      final raw = await x.readAsBytes();
      // Validate, rotate upright, resize and compress so it always fits in the
      // listing document and displays correctly everywhere.
      final ready = await compute(prepareListingPhoto, raw);
      if (mounted) setState(() { _img = ready; _err = null; });
    } on FormatException {
      if (mounted) snack(context, 'That file isn’t a supported image. Try a JPG or PNG photo.');
    } catch (_) {
      if (mounted) snack(context, 'Couldn’t load that photo. Try another one.');
    } finally {
      if (mounted) setState(() => _photoBusy = false);
    }
  }

  /// Warn before publishing without a picture. Returns true to continue.
  Future<bool> _confirmNoPhoto() async {
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        icon: const Icon(Icons.warning_amber_rounded, color: Color(0xFFD08A00), size: 36),
        title: const Text('No picture added'),
        content: const Text('Are you sure you don’t want to add a picture? Listings with photos get far more interest. '
            'If you continue, a blank picture will be shown.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Add a picture')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Yes, continue without')),
        ],
      ),
    );
    return go == true;
  }

  Future<void> _save() async {
    if (!_key.currentState!.validate()) return;
    if (!_hasPhoto && !await _confirmNoPhoto()) return;
    setState(() { _busy = true; _err = null; });
    try {
      await ProductService.save(
          existing: widget.existing, title: _title.text.trim(), price: int.parse(_price.text),
          category: _cat, condition: _cond, description: _desc.text.trim(), image: _img, pickup: _spot);
      if (!mounted) return;
      snack(context, 'Listing saved');
      if (widget.existing == null) {
        _title.clear(); _price.clear(); _desc.clear();
        setState(() { _img = null; _spot = null; _busy = false; });
        widget.onDone?.call();
      } else {
        Navigator.pop(context);
      }
    } catch (_) {
      if (mounted) setState(() { _err = 'Couldn’t save your listing. Check your connection and try again.'; _busy = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.existing != null;
    final body = Form(
      key: _key,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Text(editing ? 'Edit listing' : 'Give it a second life',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        const Text('A great listing has a clear title and an honest condition.', style: TextStyle(color: kMuted)),
        const SizedBox(height: 14),
        InkWell(
          onTap: _photoBusy ? null : _pick,
          child: Container(
            height: 190,
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: kLine)),
            clipBehavior: Clip.antiAlias,
            child: _photoBusy
                ? const Center(child: CircularProgressIndicator())
                : _img != null
                    ? Image.memory(_img!, fit: BoxFit.contain, width: double.infinity)
                    : ((widget.existing?.imageB64 ?? '').isNotEmpty
                        ? Image.memory(base64Decode(widget.existing!.imageB64!), fit: BoxFit.contain, width: double.infinity,
                            errorBuilder: (_, __, ___) => const _AddPhotoHint())
                        : const _AddPhotoHint()),
          ),
        ),
        if (_hasPhoto)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
                onPressed: _photoBusy ? null : _pick, icon: const Icon(Icons.swap_horiz, size: 18), label: const Text('Change photo')),
          ),
        const SizedBox(height: 12),
        TextFormField(controller: _title, decoration: const InputDecoration(labelText: 'Title'),
            validator: (v) => (v ?? '').trim().isEmpty ? 'Add a title.' : null),
        const SizedBox(height: 12),
        TextFormField(controller: _price, keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Price (৳)'),
            validator: (v) => (int.tryParse(v ?? '') ?? 0) > 0 ? null : 'Enter a price above ৳0.'),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          value: _cat, isExpanded: true, decoration: const InputDecoration(labelText: 'Category'),
          items: categories.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
          onChanged: (v) => setState(() => _cat = v!),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          value: _cond, decoration: const InputDecoration(labelText: 'Condition'),
          items: conditions.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
          onChanged: (v) => setState(() => _cond = v!),
        ),
        const SizedBox(height: 12),
        TextFormField(controller: _desc, maxLines: 4, decoration: const InputDecoration(labelText: 'Description'),
            validator: (v) => (v ?? '').trim().isEmpty ? 'Add a short description.' : null),
        const SizedBox(height: 12),
        SpotField(
          label: 'Suggested pickup spot (optional)',
          spot: _spot,
          hint: 'Tap to pick a spot on the map',
          helper: 'Buyers see this spot and can change it at checkout.',
          onChanged: (s) => setState(() => _spot = s),
          onClear: () => setState(() => _spot = null),
        ),
        ErrorText(_err),
        const SizedBox(height: 16),
        FilledButton(onPressed: _busy ? null : _save, child: Text(editing ? 'Save changes' : 'Publish listing')),
      ]),
    );
    return editing ? Scaffold(appBar: AppBar(title: const Text('Edit listing')), body: body) : body;
  }
}

class _AddPhotoHint extends StatelessWidget {
  const _AddPhotoHint();
  @override
  Widget build(BuildContext context) => const Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.add_a_photo_outlined, color: kGreen, size: 30),
        SizedBox(height: 6),
        Text('Add a photo'),
      ]));
}
