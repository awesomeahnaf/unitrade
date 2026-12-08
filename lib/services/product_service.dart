import 'dart:convert';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models.dart';
import 'auth_service.dart';


final _db = FirebaseFirestore.instance;

class ProductService {
  static CollectionReference<Map<String, dynamic>> get _col => _db.collection('products');

  static Stream<List<Product>> all() => _col
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((s) => s.docs.map(Product.fromDoc).toList());

  static Stream<List<Product>> mine() => _col
      .where('sellerId', isEqualTo: AuthService.uid)
      .snapshots()
      .map((s) => (s.docs.map(Product.fromDoc).toList()
        ..sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)))));

  static Stream<Product?> watch(String id) =>
      _col.doc(id).snapshots().map((d) => d.exists ? Product.fromDoc(d) : null);

  static Future<Product?> getOnce(String id) async {
    final d = await _col.doc(id).get();
    return d.exists ? Product.fromDoc(d) : null;
  }

  static Future<void> save({
    Product? existing,
    required String title,
    required int price,
    required String category,
    required String condition,
    required String description,
    Uint8List? image,
    PickupSpot? pickup,
  }) async {
    final u = AuthService.user!;
    // No photo is allowed: imageB64 stays null and the UI shows a blank placeholder.
    String? b64 = existing?.imageB64;
    if (image != null) b64 = base64Encode(image);
    final data = {
      'title': title, 'description': description, 'price': price,
      'category': category, 'condition': condition, 'imageB64': b64,
      'pickupName': pickup?.name, 'pickupLat': pickup?.lat, 'pickupLng': pickup?.lng,
    };
    if (existing == null) {
      await _col.add({
        ...data,
        'sellerId': u.uid,
        'sellerName': u.displayName ?? 'Student',
        'sellerEmail': u.email,
        'sold': false,
        'buyerId': null,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } else {
      await _col.doc(existing.id).update(data);
    }
  }

  static Future<void> setSold(String id, bool sold) =>
      _col.doc(id).update({'sold': sold, 'buyerId': null});

  static Future<void> delete(String id) => _col.doc(id).delete();

  // ---- "Remove sold products": hides sold items from THIS user's dashboard only.
  // Nothing is deleted, so deals in progress, chats and orders are untouched.
  // hidden/{uid}/items/{productId}
  static CollectionReference<Map<String, dynamic>> get _hidden =>
      _db.collection('hidden').doc(AuthService.uid).collection('items');

  static Stream<Set<String>> hiddenSold() =>
      _hidden.snapshots().map((s) => s.docs.map((d) => d.id).toSet());

  static Future<void> hideSold(Iterable<String> ids) {
    final b = _db.batch();
    for (final id in ids) {
      b.set(_hidden.doc(id), {'at': FieldValue.serverTimestamp()});
    }
    return b.commit();
  }

  // ---- Wishlist: wishlists/{uid}/items/{productId} ----
  static CollectionReference<Map<String, dynamic>> get _wish =>
      _db.collection('wishlists').doc(AuthService.uid).collection('items');

  static Stream<Set<String>> wishlist() =>
      _wish.snapshots().map((s) => s.docs.map((d) => d.id).toSet());

  static Future<void> toggleWish(String productId, bool currentlySaved) => currentlySaved
      ? _wish.doc(productId).delete()
      : _wish.doc(productId).set({'addedAt': FieldValue.serverTimestamp()});
}
