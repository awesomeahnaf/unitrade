import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'models.dart';
import 'theme.dart';
import 'dart:convert';

String tk(int n) => '৳${NumberFormat('#,###').format(n)}';

void snack(BuildContext c, String m) =>
    ScaffoldMessenger.of(c)..hideCurrentSnackBar()..showSnackBar(SnackBar(content: Text(m)));

const _emoji = {
  'Books & Academic Materials': '📚', 'Electronics': '🎧', 'Furniture': '🪑',
  'Clothing': '👕', 'Accessories': '👜', 'Sports Equipment': '⚽', 'Other': '📦',
};
const _tints = [Color(0xFFCFE3B4), Color(0xFFE6D9B8), Color(0xFFC9DCD3), Color(0xFFE8CFC4), Color(0xFFD5D3EA)];

class ProductImage extends StatelessWidget {
  final Product p;
  final double? height;
  final double emojiSize;
  const ProductImage(this.p, {super.key, this.height, this.emojiSize = 44});

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      height: height,
      width: double.infinity,
      color: _tints[p.category.hashCode.abs() % _tints.length],
      alignment: Alignment.center,
      child: Text(_emoji[p.category] ?? '📦', style: TextStyle(fontSize: emojiSize)),
    );
      if (p.imageB64 != null) {
        return Image.memory(base64Decode(p.imageB64!),
            height: height, width: double.infinity, fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => fallback);
      }
    return Image.network(p.imageUrl!,
        height: height, width: double.infinity, fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => fallback);
  }
}

class ProductCard extends StatelessWidget {
  final Product p;
  final bool saved;
  final VoidCallback onTap, onHeart;
  const ProductCard({super.key, required this.p, required this.saved, required this.onTap, required this.onHeart});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          decoration: BoxDecoration(
              color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: kLine)),
          clipBehavior: Clip.antiAlias,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Stack(children: [
              ProductImage(p, height: 110),
              if (p.sold)
                Positioned(
                    left: 8, top: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(99)),
                      child: const Text('Sold', style: TextStyle(color: Colors.white, fontSize: 11)),
                    )),
              Positioned(
                  right: 4, top: 4,
                  child: IconButton.filled(
                    style: IconButton.styleFrom(backgroundColor: Colors.white, foregroundColor: kGreen,
                        minimumSize: const Size(34, 34), padding: EdgeInsets.zero),
                    tooltip: saved ? 'Remove from saved' : 'Save',
                    icon: Icon(saved ? Icons.favorite : Icons.favorite_border, size: 18),
                    onPressed: onHeart,
                  )),
            ]),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                const SizedBox(height: 2),
                Text('${tk(p.price)}  ·  ${p.condition}',
                    style: const TextStyle(color: kGreen, fontWeight: FontWeight.w700, fontSize: 13)),
              ]),
            ),
          ]),
        ),
      );
}

class ProductGrid extends StatelessWidget {
  final List<Product> items;
  final Set<String> saved;
  final void Function(Product) onOpen;
  final void Function(Product, bool) onHeart;
  final String empty;
  const ProductGrid({super.key, required this.items, required this.saved, required this.onOpen,
      required this.onHeart, required this.empty});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return Center(child: Padding(padding: const EdgeInsets.all(24),
          child: Text(empty, textAlign: TextAlign.center, style: const TextStyle(color: kMuted))));
    }
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 0.82),
      itemCount: items.length,
      itemBuilder: (_, i) {
        final p = items[i];
        final s = saved.contains(p.id);
        return ProductCard(p: p, saved: s, onTap: () => onOpen(p), onHeart: () => onHeart(p, s));
      },
    );
  }
}

class ErrorText extends StatelessWidget {
  final String? text;
  const ErrorText(this.text, {super.key});
  @override
  Widget build(BuildContext context) => text == null
      ? const SizedBox.shrink()
      : Padding(padding: const EdgeInsets.only(top: 10),
          child: Text(text!, style: TextStyle(color: Theme.of(context).colorScheme.error)));
}
