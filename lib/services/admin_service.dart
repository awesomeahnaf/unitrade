import 'package:cloud_firestore/cloud_firestore.dart';
import '../models.dart';
import 'seed_service.dart';

final _db = FirebaseFirestore.instance;

/// Moderation + database tools. Every call here is also enforced by
/// firestore.rules (only users listed in `admins/{uid}` may do these).
class AdminService {
  static Stream<List<AppUser>> users() => _db.collection('users').snapshots().map((s) => s.docs
      .map((d) {
        final m = d.data();
        return AppUser(d.id, m['name'] ?? '', m['email'] ?? '', m['university'] ?? '',
            banned: m['banned'] ?? false, isDemo: m['isDemo'] ?? false);
      })
      .toList()
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())));

  /// Removes the user from the marketplace: their account is suspended (the app
  /// shows them a suspended screen) and all their listings are deleted.
  /// Note: deleting the Firebase *Auth* login itself needs the Admin SDK or the
  /// Firebase console; a suspended account can no longer post, chat or order.
  static Future<int> removeUser(String uid) async {
    await _db.collection('users').doc(uid).update({'banned': true, 'bannedAt': FieldValue.serverTimestamp()});
    return _deleteWhere(_db.collection('products').where('sellerId', isEqualTo: uid));
  }

  static Future<void> restoreUser(String uid) =>
      _db.collection('users').doc(uid).update({'banned': false});

  static Future<void> removeListing(String id) => _db.collection('products').doc(id).delete();

  /// Clean button (admin): remove every sold listing from the dashboard.
  static Future<int> cleanAllSold() =>
      _deleteWhere(_db.collection('products').where('sold', isEqualTo: true));

  /// Deletes listings, orders, chats (with their messages), reports and demo
  /// accounts. Real user accounts are kept.
  static Future<void> clearMarketplace() async {
    await _deleteAll('products');
    await clearOrdersAndChats();
    await _deleteAll('reports');
    await _deleteWhere(_db.collection('users').where('isDemo', isEqualTo: true));
  }

  static Future<void> clearOrdersAndChats() async {
    final chats = await _db.collection('chats').get();
    for (final c in chats.docs) {
      await _deleteWhere(c.reference.collection('messages'));
      await c.reference.delete();
    }
    await _deleteAll('orders');
  }

  static Future<void> reloadDemoData() async {
    await _deleteWhere(_db.collection('products').where('isDemo', isEqualTo: true));
    await _deleteWhere(_db.collection('orders').where('isDemo', isEqualTo: true));
    await SeedService.write();
  }

  static Future<void> removeDemoData() async {
    await _deleteWhere(_db.collection('products').where('isDemo', isEqualTo: true));
    await _deleteWhere(_db.collection('orders').where('isDemo', isEqualTo: true));
    await _deleteWhere(_db.collection('users').where('isDemo', isEqualTo: true));
  }

  static Future<Map<String, int>> counts() async {
    Future<int> n(String c) async => (await _db.collection(c).count().get()).count ?? 0;
    return {
      'Listings': await n('products'), 'Orders': await n('orders'),
      'Chats': await n('chats'), 'Reports': await n('reports'), 'Users': await n('users'),
    };
  }

  static Future<int> _deleteAll(String col) => _deleteWhere(_db.collection(col));

  static Future<int> _deleteWhere(Query<Map<String, dynamic>> q) async {
    final snap = await q.get();
    var total = 0;
    for (var i = 0; i < snap.docs.length; i += 400) {
      final b = _db.batch();
      for (final d in snap.docs.skip(i).take(400)) {
        b.delete(d.reference);
        total++;
      }
      await b.commit();
    }
    return total;
  }
}
