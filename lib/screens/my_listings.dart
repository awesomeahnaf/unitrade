import 'package:flutter/material.dart';
import '../models.dart';
import '../services/product_service.dart';
import '../theme.dart';
import '../widgets.dart';
import 'listing_form.dart';

class MyListingsScreen extends StatefulWidget {
  const MyListingsScreen({super.key});
  @override
  State<MyListingsScreen> createState() => _MyListingsState();
}

class _MyListingsState extends State<MyListingsScreen> {
  final _stream = ProductService.mine().asBroadcastStream();

  Future<void> _delete(Product p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete this listing?'),
        content: Text('“${p.title}” will be removed for everyone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true) await ProductService.delete(p.id);
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<Product>>(
        stream: _stream,
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final items = snap.data!;
          return ListView(padding: const EdgeInsets.all(16), children: [
            const Text('My listings', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
            Text('${items.where((p) => !p.sold).length} active · ${items.where((p) => p.sold).length} sold',
                style: const TextStyle(color: kMuted)),
            const SizedBox(height: 8),
            if (items.isEmpty)
              const Padding(padding: EdgeInsets.only(top: 24),
                  child: Text('You haven’t listed anything yet. Use the Sell tab to start.', style: TextStyle(color: kMuted))),
            for (final p in items)
              Card(
                color: Colors.white,
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(children: [
                    Row(children: [
                      ClipRRect(borderRadius: BorderRadius.circular(8),
                          child: SizedBox(width: 56, height: 56, child: ProductImage(p, height: 56, emojiSize: 26))),
                      const SizedBox(width: 12),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(p.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text('${tk(p.price)} · ${p.sold ? 'Sold' : 'Available'}', style: const TextStyle(color: kMuted)),
                      ])),
                    ]),
                    Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                      TextButton(
                          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ListingForm(existing: p))),
                          child: const Text('Edit')),
                      TextButton(onPressed: () => ProductService.setSold(p.id, !p.sold), child: Text(p.sold ? 'Relist' : 'Mark sold')),
                      TextButton(onPressed: () => _delete(p), child: const Text('Delete')),
                    ]),
                  ]),
                ),
              ),
          ]);
        },
      );
}
