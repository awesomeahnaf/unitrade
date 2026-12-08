import 'dart:convert';
import 'dart:typed_data';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'models.dart';
import 'theme.dart';

String hhmm(DateTime t) => DateFormat('h:mm a').format(t);

/// Readable text for a failed Firebase call, so problems aren't silent.
String friendlyError(Object e) {
  if (e is FirebaseException && e.code == 'permission-denied') {
    return 'Permission denied. Publish the latest firestore.rules in the Firebase console (Firestore > Rules).';
  }
  if (e is FirebaseException) return '${e.code}: ${e.message ?? ''}';
  return e.toString();
}

String tk(int n) => '৳${NumberFormat('#,###').format(n)}';

void snack(BuildContext c, String m) =>
    ScaffoldMessenger.of(c)..hideCurrentSnackBar()..showSnackBar(SnackBar(content: Text(m)));

const _blankTint = Color(0xFFE9E8DC);

// Decoding base64 on every rebuild makes grids flicker and janky, so decoded
// photos are kept in memory (small cap so it can't grow without bound).
final _photoCache = <String, Uint8List>{};
Uint8List? _decodePhoto(Product p) {
  final raw = p.imageB64;
  if (raw == null || raw.isEmpty) return null;
  final key = '${p.id}:${raw.length}';
  final hit = _photoCache[key];
  if (hit != null) return hit;
  try {
    final bytes = base64Decode(raw);
    if (_photoCache.length > 80) _photoCache.clear();
    return _photoCache[key] = bytes;
  } catch (_) {
    return null; // corrupt data: fall back to the blank picture
  }
}

/// Shows a listing photo. A listing without a photo (or with unreadable data)
/// gets a blank placeholder instead of an error, so nothing downstream breaks.
class ProductImage extends StatelessWidget {
  final Product p;
  final double? height;
  final double iconSize;
  final BoxFit fit;
  const ProductImage(this.p, {super.key, this.height, this.iconSize = 44, this.fit = BoxFit.cover});

  @override
  Widget build(BuildContext context) {
    final blank = Container(
      height: height,
      width: double.infinity,
      color: _blankTint,
      alignment: Alignment.center,
      child: Icon(Icons.image_outlined, size: iconSize, color: kMuted.withAlpha(110)),
    );
    // With BoxFit.contain, the tinted background shows around the picture.
    Widget framed(Widget child) =>
        fit == BoxFit.contain ? Container(height: height, width: double.infinity, color: _blankTint, child: child) : child;

    final bytes = _decodePhoto(p);
    if (bytes != null) {
      return framed(Image.memory(bytes,
          height: height, width: double.infinity, fit: fit, gaplessPlayback: true,
          filterQuality: FilterQuality.medium, errorBuilder: (_, __, ___) => blank));
    }
    final url = p.imageUrl;
    if (url != null && url.isNotEmpty) {
      return framed(Image.network(url,
          height: height, width: double.infinity, fit: fit, errorBuilder: (_, __, ___) => blank));
    }
    return blank;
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
            // The photo fills whatever height the card has, so it looks right at any screen width.
            Expanded(child: Stack(fit: StackFit.expand, children: [
              ProductImage(p, height: double.infinity),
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
            ])),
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
      // Card width is capped, so wide browser windows get more columns, not giant cards.
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 230, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 0.78),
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
