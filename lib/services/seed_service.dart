import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'auth_service.dart';

final _db = FirebaseFirestore.instance;

/// Demo sellers, buyers and products so the dashboard looks alive on first launch.
/// Demo accounts are plain Firestore documents (ids start with `demo_`); nobody
/// can log in as them. Admins can reload or remove them from the Admin panel.
class SeedService {
  /// Runs once per database: the first signed-in user to open the app claims
  /// `meta/seed` and the demo data is added next to any existing listings.
  /// Admins can remove it again from the Admin panel > Tools.
  static Future<void> ensureDemoData() async {
    final ref = _db.collection('meta').doc('seed');
    final claimed = await _db.runTransaction<bool>((tx) async {
      if ((await tx.get(ref)).exists) return false;
      tx.set(ref, {'at': FieldValue.serverTimestamp(), 'by': AuthService.uid});
      return true;
    });
    if (claimed) await write();
  }

  static Future<String> _img(String name) async =>
      base64Encode((await rootBundle.load('assets/demo/$name.jpg')).buffer.asUint8List());

  // Approximate campus-area coordinates used only for the demo meeting spots.
  static const _lib = GeoPoint(23.8157, 90.4252);
  static const _caf = GeoPoint(23.8150, 90.4263);
  static const _gate = GeoPoint(23.8146, 90.4255);
  static const _union = GeoPoint(23.8160, 90.4262);

  static Future<void> write() async {
    final now = DateTime.now();
    Timestamp ago(int h) => Timestamp.fromDate(now.subtract(Duration(hours: h)));
    final b = _db.batch();

    const users = {
      'demo_seller_nusrat': ['Nusrat Jahan', 'nusrat.demo@unitrade.app', 'North South University'],
      'demo_seller_tanvir': ['Tanvir Ahmed', 'tanvir.demo@unitrade.app', 'BRAC University'],
      'demo_buyer_samiha': ['Samiha Rahman', 'samiha.demo@unitrade.app', 'Independent University Bangladesh (IUB)'],
      'demo_buyer_arif': ['Arif Hossain', 'arif.demo@unitrade.app', 'AIUB'],
    };
    users.forEach((id, v) => b.set(_db.collection('users').doc(id), {
          'name': v[0], 'email': v[1], 'university': v[2], 'isDemo': true,
          'createdAt': FieldValue.serverTimestamp(),
        }));

    final nusrat = users['demo_seller_nusrat']!, tanvir = users['demo_seller_tanvir']!;
    Future<void> product(
      String id, String sellerId, List<String> seller, String title, int price, String category,
      String condition, String desc, String image, int hoursAgo,
      {GeoPoint? spot, String? spotName, bool sold = false, String? buyerId}) async {
      b.set(_db.collection('products').doc(id), {
        'title': title, 'description': desc, 'price': price, 'category': category,
        'condition': condition, 'imageB64': await _img(image),
        'sellerId': sellerId, 'sellerName': seller[0], 'sellerEmail': seller[1],
        'sold': sold, 'buyerId': buyerId, 'isDemo': true, 'createdAt': ago(hoursAgo),
        'pickupName': spotName, 'pickupLat': spot?.latitude, 'pickupLng': spot?.longitude,
      });
    }

    await product('demo_p1', 'demo_seller_nusrat', nusrat, 'Calculus: Early Transcendentals', 1200,
        'Books & Academic Materials', 'Good',
        'Stewart, 8th edition. Light highlighting in the first three chapters, no torn pages.',
        'calculus_book', 2, spot: _lib, spotName: 'Central Library entrance');
    await product('demo_p2', 'demo_seller_tanvir', tanvir, 'Wireless Over-Ear Headphones', 3800,
        'Electronics', 'Like new',
        'Bluetooth headphones, around 40 hours of battery. Includes the cable and case. Used for one semester.',
        'headphones', 5, spot: _caf, spotName: 'Cafeteria front gate');
    await product('demo_p3', 'demo_seller_nusrat', nusrat, 'Study Desk with Drawer', 4500, 'Furniture', 'Good',
        'Solid wood desk with one drawer. Moving out of the hall, so it must go this week.',
        'study_desk', 9, spot: _gate, spotName: 'Main gate bench');
    await product('demo_p4', 'demo_seller_tanvir', tanvir, 'Scientific Calculator fx-991', 2200, 'Electronics',
        'Like new', 'Allowed in most exams. Fresh batteries and the cover included.',
        'calculator', 30, sold: true, buyerId: 'demo_buyer_samiha');
    await product('demo_p5', 'demo_seller_nusrat', nusrat, 'Green Campus Hoodie (M)', 650, 'Clothing', 'Good',
        'Warm fleece hoodie, size medium. Washed and ready to wear.', 'hoodie', 14);
    await product('demo_p6', 'demo_seller_tanvir', tanvir, 'Laptop Backpack', 1500, 'Accessories', 'Good',
        'Fits a 15-inch laptop. Padded straps, three compartments, zips all work.',
        'backpack', 20, spot: _union, spotName: 'Student union lobby');
    await product('demo_p7', 'demo_seller_nusrat', nusrat, 'Badminton Rackets (Pair)', 900, 'Sports Equipment',
        'Like new', 'Two rackets and a tube of shuttlecocks. Barely used.', 'badminton', 26);
    await product('demo_p8', 'demo_seller_tanvir', tanvir, 'Introduction to Algorithms', 1800,
        'Books & Academic Materials', 'Good', 'The classic CLRS. Spine intact, notes in pencil only.',
        'algorithms_book', 40, sold: true, buyerId: 'demo_buyer_arif');
    await product('demo_p9', 'demo_seller_nusrat', nusrat, 'Adjustable LED Desk Lamp', 750, 'Furniture', 'New',
        'Three brightness levels, flexible arm. Still in the box.', 'desk_lamp', 1);

    void order(String id, String productId, String title, int price, String method, String buyerId,
        String buyerName, String sellerId, String sellerName, String status, bool received, bool paid,
        GeoPoint spot, String spotName, String ref, int hoursAgo) {
      b.set(_db.collection('orders').doc(id), {
        'productId': productId, 'title': title, 'price': price, 'method': method,
        'buyerId': buyerId, 'buyerName': buyerName, 'sellerId': sellerId, 'sellerName': sellerName,
        'status': status, 'reference': ref, 'buyerReceived': received, 'sellerPaid': paid,
        'pickup': spotName, 'pickupLat': spot.latitude, 'pickupLng': spot.longitude,
        'isDemo': true, 'createdAt': ago(hoursAgo),
      });
    }

    order('demo_o1', 'demo_p4', 'Scientific Calculator fx-991', 2200, 'bKash', 'demo_buyer_samiha',
        'Samiha Rahman', 'demo_seller_tanvir', 'Tanvir Ahmed', 'completed', true, true, _lib,
        'Central Library entrance', 'TXN48213907', 28);
    order('demo_o2', 'demo_p8', 'Introduction to Algorithms', 1800, 'Cash at pickup', 'demo_buyer_arif',
        'Arif Hossain', 'demo_seller_tanvir', 'Tanvir Ahmed', 'pay_at_pickup', true, false, _caf,
        'Cafeteria front gate', 'DEMO0002', 38);

    await b.commit();
  }
}
