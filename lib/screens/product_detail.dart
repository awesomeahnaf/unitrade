import 'package:flutter/material.dart';
import '../models.dart';
import '../services/auth_service.dart';
import '../services/chat_service.dart';
import '../services/product_service.dart';
import '../theme.dart';
import '../widgets.dart';
import 'chat_screen.dart';
import 'checkout.dart';
import 'map_screens.dart';
import 'report_sheet.dart';

class ProductDetailScreen extends StatelessWidget {
  final String productId;
  const ProductDetailScreen({super.key, required this.productId});

  /// "Contact seller" opens the in-app chat (creating the thread on first use).
  Future<void> _contact(BuildContext c, Product p) async {
    try {
      final id = await ChatService.openFor(p);
      if (c.mounted) Navigator.push(c, MaterialPageRoute(builder: (_) => ChatScreen(chatId: id)));
    } catch (e) {
      if (c.mounted) snack(c, 'Couldn’t open the chat. ${friendlyError(e)}');
    }
  }

  void _openChat(BuildContext c, String chatId) =>
      Navigator.push(c, MaterialPageRoute(builder: (_) => ChatScreen(chatId: chatId)));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Item details')),
        body: StreamBuilder<Product?>(
          stream: ProductService.watch(productId),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
            final p = snap.data;
            if (p == null) return const Center(child: Text('This listing was removed.'));
            final me = AuthService.uid;
            final mine = p.sellerId == me;
            final iBoughtIt = p.sold && p.buyerId == me;
            return ListView(padding: const EdgeInsets.all(16), children: [
              ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: ProductImage(p, height: 260, iconSize: 90, fit: BoxFit.contain)),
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
              if (p.pickup != null)
                Card(
                  color: Colors.white,
                  child: ListTile(
                    leading: const Icon(Icons.location_on_outlined, color: kGreen),
                    title: Text(p.pickup!.name),
                    subtitle: const Text('Seller’s suggested pickup spot'),
                    trailing: const Icon(Icons.map_outlined, color: kGreen),
                    onTap: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => MapViewScreen(spot: p.pickup!, title: 'Suggested pickup'))),
                  ),
                ),
              const SizedBox(height: 12),
              if (mine) ...[
                const Text('This is your listing.', style: TextStyle(color: kMuted)),
                if (p.sold && p.buyerId != null) ...[
                  const SizedBox(height: 10),
                  OutlinedButton(
                      onPressed: () => _openChat(context, ChatService.idFor(p.id, p.buyerId!)),
                      child: const Text('Open chat with buyer')),
                ],
              ] else if (p.sold) ...[
                Text(iBoughtIt ? 'You bought this item.' : 'This item has been sold.',
                    style: const TextStyle(color: kMuted)),
                if (iBoughtIt) ...[
                  const SizedBox(height: 10),
                  OutlinedButton(
                      onPressed: () => _openChat(context, ChatService.idFor(p.id, me)),
                      child: const Text('Open chat with seller')),
                ],
              ] else ...[
                // If the seller accepted/countered a price in chat, buy at that price.
                StreamBuilder<int?>(
                  stream: ChatService.agreedPrice(p.id),
                  builder: (context, as) {
                    final agreed = as.data;
                    final price = (agreed != null && agreed > 0 && agreed < p.price) ? agreed : p.price;
                    return FilledButton(
                      onPressed: () => Navigator.push(context,
                          MaterialPageRoute(builder: (_) => CheckoutScreen(product: p, agreedPrice: price == p.price ? null : price))),
                      child: Text(price == p.price ? 'Buy now · ${tk(price)}' : 'Buy at agreed price · ${tk(price)}'),
                    );
                  },
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                    onPressed: () => _contact(context, p),
                    icon: const Icon(Icons.chat_bubble_outline),
                    label: const Text('Contact seller · bargain')),
              ],
              if (!mine && !p.isDemo)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => showReportSheet(context,
                        reportedId: p.sellerId, reportedName: p.sellerName, reportedRole: 'seller',
                        productId: p.id, productTitle: p.title,
                        chatId: ChatService.idFor(p.id, me)),
                    icon: const Icon(Icons.flag_outlined, size: 18),
                    label: const Text('Report seller'),
                  ),
                ),
            ]);
          },
        ),
      );
}
