import 'package:flutter/material.dart';
import '../models.dart';
import '../services/chat_service.dart';
import '../services/payment_service.dart';
import '../services/product_service.dart';
import '../theme.dart';
import '../widgets.dart';
import 'chat_screen.dart';
import 'listing_form.dart';

class MyListingsScreen extends StatefulWidget {
  const MyListingsScreen({super.key});
  @override
  State<MyListingsScreen> createState() => _MyListingsState();
}

class _MyListingsState extends State<MyListingsScreen> {
  final _stream = ProductService.mine().asBroadcastStream();
  final _sales = PaymentService.mySales().asBroadcastStream();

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

  static String _dealLine(OrderRec o) {
    if (o.completed) return 'Deal complete ✓';
    return [
      if (!o.sellerPaid) 'Confirm in chat once you have the payment',
      if (!o.buyerReceived) 'Waiting for the buyer to confirm the item',
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<Product>>(
        stream: _stream,
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final items = snap.data!;
          return StreamBuilder<List<OrderRec>>(
            stream: _sales,
            builder: (context, os) {
              final orders = {for (final o in os.data ?? <OrderRec>[]) o.productId: o};
              final soldCount = items.where((p) => p.sold).length;
              return ListView(padding: const EdgeInsets.all(16), children: [
                Row(children: [
                  const Expanded(child: Text('My listings', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800))),
                ]),
                Text('${items.where((p) => !p.sold).length} active · $soldCount sold',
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
                              child: SizedBox(width: 56, height: 56, child: ProductImage(p, height: 56, iconSize: 26))),
                          const SizedBox(width: 12),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(p.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                            Text('${tk(p.price)} · ${p.sold ? 'Sold' : 'Available'}', style: const TextStyle(color: kMuted)),
                            if (p.sold && orders[p.id] != null)
                              Text(_dealLine(orders[p.id]!), style: const TextStyle(color: kGreen, fontSize: 12.5)),
                          ])),
                        ]),
                        Wrap(alignment: WrapAlignment.end, children: [
                          TextButton(
                              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ListingForm(existing: p))),
                              child: const Text('Edit')),
                          // A sale with a real buyer can't be relisted; finish the deal in chat instead.
                          if (p.sold && p.buyerId != null)
                            TextButton(
                                onPressed: () => Navigator.push(context, MaterialPageRoute(
                                    builder: (_) => ChatScreen(chatId: ChatService.idFor(p.id, p.buyerId!)))),
                                child: const Text('Chat with buyer'))
                          else
                            TextButton(onPressed: () => ProductService.setSold(p.id, !p.sold), child: Text(p.sold ? 'Relist' : 'Mark sold')),
                          TextButton(onPressed: () => _delete(p), child: const Text('Delete')),
                        ]),
                      ]),
                    ),
                  ),
              ]);
            },
          );
        },
      );
}
