import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../models.dart';
import '../services/product_service.dart';
import '../theme.dart';
import '../widgets.dart';
import 'dart:convert';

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
  Uint8List? _img;
  bool _busy = false;
  String? _err;

  Future<void> _pick() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 60, maxWidth: 500);
    if (x != null) {
      final b = await x.readAsBytes();
      setState(() => _img = b);
    }
  }

  Future<void> _save() async {
    if (!_key.currentState!.validate()) return;
    setState(() { _busy = true; _err = null; });
    try {
      await ProductService.save(
          existing: widget.existing, title: _title.text.trim(), price: int.parse(_price.text),
          category: _cat, condition: _cond, description: _desc.text.trim(), image: _img);
      if (!mounted) return;
      snack(context, 'Listing saved');
      if (widget.existing == null) {
        _title.clear(); _price.clear(); _desc.clear();
        setState(() { _img = null; _busy = false; });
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
          onTap: _pick,
          child: Container(
            height: 150,
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: kLine)),
            clipBehavior: Clip.antiAlias,
            child: _img != null
                ? Image.memory(_img!, fit: BoxFit.cover, width: double.infinity)
                : (widget.existing?.imageB64 != null
                    ?Image.memory(base64Decode(widget.existing!.imageB64!), fit: BoxFit.cover, width: double.infinity)
                    : const Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.add_a_photo_outlined, color: kGreen), SizedBox(height: 6), Text('Add a photo')]))),
          ),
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
        ErrorText(_err),
        const SizedBox(height: 16),
        FilledButton(onPressed: _busy ? null : _save, child: Text(editing ? 'Save changes' : 'Publish listing')),
      ]),
    );
    return editing ? Scaffold(appBar: AppBar(title: const Text('Edit listing')), body: body) : body;
  }
}
