import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models.dart';
import '../services/auth_service.dart';
import '../services/product_service.dart';
import '../theme.dart';
import '../widgets.dart';
import 'checkout.dart';

class ProductDetailScreen extends StatelessWidget {
  final String productId;
  const ProductDetailScreen({super.key, required this.productId});

  Future<void> _contact(BuildContext c, Product p) async {
    final uri = Uri(scheme: 'mailto', path: p.sellerEmail, queryParameters: {'subject': 'UniTrade: ${p.title}'});
    if (!await launchUrl(uri) && c.mounted) snack(c, 'No email app found. Seller: ${p.sellerEmail}');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Item details')),
        body: StreamBuilder<Product?>(
          stream: ProductService.watch(productId),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
            final p = snap.data;
            if (p == null) return const Center(child: Text('This listing was removed.'));
            final mine = p.sellerId == AuthService.uid;
            return ListView(padding: const EdgeInsets.all(16), children: [
              ClipRRect(borderRadius: BorderRadius.circular(16), child: ProductImage(p, height: 230, emojiSize: 90)),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(child: Text(p.title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800))),
                StreamBuilder<Set<String>>(
                  stream: ProductService.wishlist(),
                  builder: (context, ws) {
                    final s = ws.data?.contains(p.id) ?? false;
                    return IconButton(
                        tooltip: s ? 'Remove from saved' : 'Save',
                        icon: Icon(s ? Icons.favorite : Icons.favorite_border, color: kGreen),
                        onPressed: () => ProductService.toggleWish(p.id, s));
                  },
                ),
              ]),
              Text(tk(p.price), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: kGreen)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                Chip(label: Text(p.condition)),
                Chip(label: Text(p.category)),
                Chip(label: Text(p.sold ? 'Sold' : 'Available')),
              ]),
              const SizedBox(height: 8),
              Text(p.description),
              const SizedBox(height: 14),
              Card(
                color: Colors.white,
                child: ListTile(
                    leading: const CircleAvatar(backgroundColor: kLime, child: Icon(Icons.person, color: kGreen)),
                    title: Text(p.sellerName), subtitle: Text(p.sellerEmail)),
              ),
              const SizedBox(height: 12),
              if (p.sold)
                const Text('This item has been sold.', style: TextStyle(color: kMuted))
              else if (mine)
                const Text('This is your listing.', style: TextStyle(color: kMuted))
              else
                FilledButton(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CheckoutScreen(product: p))),
                  child: Text('Buy now · ${tk(p.price)}'),
                ),
              const SizedBox(height: 10),
              OutlinedButton(onPressed: () => _contact(context, p), child: const Text('Contact seller')),
            ]);
          },
        ),
      );
}
