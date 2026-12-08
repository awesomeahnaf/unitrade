import 'package:cloud_firestore/cloud_firestore.dart';
import '../models.dart';
import 'auth_service.dart';
import 'chat_service.dart';

final _db = FirebaseFirestore.instance;

enum PayMethod { bkash, nagad, card, cash }

extension PayMethodX on PayMethod {
  String get label => switch (this) {
        PayMethod.bkash => 'bKash',
        PayMethod.nagad => 'Nagad',
        PayMethod.card => 'Card',
        PayMethod.cash => 'Cash at pickup',
      };
}

class PayDetails {
  final String? wallet, pin, card, expiry, cvc;
  const PayDetails({this.wallet, this.pin, this.card, this.expiry, this.cvc});
}

class PayResult {
  final bool ok;
  final String? reference, error;
  const PayResult.success(this.reference) : ok = true, error = null;
  const PayResult.failure(this.error) : ok = false, reference = null;
}

/// Swap this for a real gateway (SSLCommerz, bKash Payment Gateway, Stripe...).
/// Real gateways must be charged from a server (e.g. Cloud Functions), never
/// with secret keys inside the app.
abstract class PaymentGateway {
  Future<PayResult> charge({
    required PayMethod method,
    required int amount,
    required PayDetails details,
  });
}

/// Demo gateway: no money moves. A card number ending in 0000 simulates a decline.
class MockGateway implements PaymentGateway {
  @override
  Future<PayResult> charge({
    required PayMethod method, required int amount, required PayDetails details,
  }) async {
    await Future.delayed(const Duration(milliseconds: 1200));
    if (method == PayMethod.card && (details.card ?? '').endsWith('0000')) {
      return const PayResult.failure('Your card was declined. Try another method.');
    }
    return PayResult.success('TXN${DateTime.now().millisecondsSinceEpoch % 100000000}');
  }
}

class PaymentService {
  static PaymentGateway gateway = MockGateway();

  /// 1) Atomically reserve the item and create a pending order (prevents two
  ///    buyers paying for the same item), 2) charge, 3) mark the order paid,
  ///    4) attach the order to the buyer<->seller chat.
  /// If the charge fails the reservation is rolled back.
  /// [price] is the final price (the listed price, or the seller-agreed price
  /// from bargaining in chat).
  static Future<String> placeOrder({
    required Product product,
    required int price,
    required PayMethod method,
    required PayDetails details,
    required PickupSpot spot,
  }) async {
    final me = AuthService.user!;
    final uid = me.uid;
    final pRef = _db.collection('products').doc(product.id);
    final oRef = _db.collection('orders').doc();
    final short = oRef.id.substring(0, 8).toUpperCase();

    await _db.runTransaction((tx) async {
      final snap = await tx.get(pRef);
      if (snap.data()?['sold'] == true) {
        throw StateError('Sorry, this item was just sold.');
      }
      tx.update(pRef, {'sold': true, 'buyerId': uid});
      tx.set(oRef, {
        'buyerId': uid,
        'buyerName': me.displayName ?? 'Student',
        'sellerId': product.sellerId,
        'sellerName': product.sellerName,
        'productId': product.id,
        'title': product.title,
        'price': price,
        'method': method.label,
        'pickup': spot.name,
        'pickupLat': spot.lat,
        'pickupLng': spot.lng,
        'status': 'pending',
        'reference': null,
        'buyerReceived': false, // buyer confirms "I have the item"
        'sellerPaid': false, // seller confirms "I have the money"
        'createdAt': FieldValue.serverTimestamp(),
      });
    });

    Future<String> finish(String status, String ref) async {
      await oRef.update({'status': status, 'reference': ref});
      try {
        await ChatService.attachOrder(
            product: product, orderId: oRef.id, price: price, method: method.label, spotName: spot.name);
      } catch (_) {
        // The purchase itself succeeded; the chat can still be opened later.
      }
      return ref;
    }

    if (method == PayMethod.cash) return finish('pay_at_pickup', short);

    PayResult res;
    try {
      res = await gateway.charge(method: method, amount: price, details: details);
    } catch (_) {
      res = const PayResult.failure('Payment could not be completed. Try again.');
    }
    if (!res.ok) {
      final b = _db.batch();
      b.update(pRef, {'sold': false, 'buyerId': null});
      b.delete(oRef);
      await b.commit();
      throw StateError(res.error!);
    }
    return finish('paid', res.reference!);
  }

  static List<OrderRec> _sorted(QuerySnapshot<Map<String, dynamic>> s) => s.docs.map(OrderRec.fromDoc).toList()
    ..sort((a, b) => (b.createdAt ?? DateTime.now()).compareTo(a.createdAt ?? DateTime.now()));

  static Stream<List<OrderRec>> myOrders() =>
      _db.collection('orders').where('buyerId', isEqualTo: AuthService.uid).snapshots().map(_sorted);

  /// Orders for items this user is selling.
  static Stream<List<OrderRec>> mySales() =>
      _db.collection('orders').where('sellerId', isEqualTo: AuthService.uid).snapshots().map(_sorted);

  static Stream<OrderRec?> watchOrder(String id) =>
      _db.collection('orders').doc(id).snapshots().map((d) => d.exists ? OrderRec.fromDoc(d) : null);

  /// Buyer or seller moves the meeting spot (pickup is negotiable). The other
  /// person is told in the chat.
  static Future<void> changePickup(OrderRec o, PickupSpot s) async {
    final me = AuthService.user!;
    final oRef = _db.collection('orders').doc(o.id);
    final cRef = _db.collection('chats').doc(o.chatId);
    final text = '${me.displayName ?? 'Someone'} changed the pickup spot to “${s.name}”.';
    final b = _db.batch();
    b.update(oRef, {'pickup': s.name, 'pickupLat': s.lat, 'pickupLng': s.lng});
    if ((await cRef.get()).exists) {
      b.set(cRef.collection('messages').doc(), {
        'type': 'system', 'text': text, 'senderId': me.uid, 'senderName': me.displayName ?? 'Student',
        'createdAt': FieldValue.serverTimestamp(),
      });
      b.update(cRef, {'lastMessage': '📍 ${s.name}', 'lastSenderId': me.uid, 'lastAt': FieldValue.serverTimestamp()});
    }
    await b.commit();
  }

  /// Hand-over confirmation. The buyer confirms "I received the item", the seller
  /// confirms "I received the payment". When BOTH are in, the order becomes
  /// `completed` and the chat is closed. Runs in a transaction so two people
  /// confirming at the same moment can't leave the deal stuck half-done.
  static Future<void> confirm(OrderRec o, {required bool asBuyer}) async {
    final me = AuthService.user!;
    final oRef = _db.collection('orders').doc(o.id);
    final cRef = _db.collection('chats').doc(o.chatId);
    await _db.runTransaction((tx) async {
      final cur = (await tx.get(oRef)).data() ?? {};
      final chatExists = (await tx.get(cRef)).exists;
      final buyerOk = asBuyer ? true : (cur['buyerReceived'] ?? false) == true;
      final sellerOk = asBuyer ? (cur['sellerPaid'] ?? false) == true : true;
      final done = buyerOk && sellerOk;
      tx.update(oRef, {
        (asBuyer ? 'buyerReceived' : 'sellerPaid'): true,
        if (done) 'status': 'completed',
        if (done) 'completedAt': FieldValue.serverTimestamp(),
      });
      if (!chatExists) return; // older orders made before chat existed
      final text = asBuyer ? 'Buyer confirmed: item received ✅' : 'Seller confirmed: payment received ✅';
      tx.set(cRef.collection('messages').doc(), {
        'type': 'system', 'text': text, 'senderId': me.uid, 'senderName': me.displayName ?? 'Student',
        'createdAt': FieldValue.serverTimestamp(),
      });
      if (done) {
        tx.set(cRef.collection('messages').doc(), {
          'type': 'system', 'text': 'Deal complete 🎉 This chat is now closed.',
          'senderId': me.uid, 'senderName': me.displayName ?? 'Student',
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
      tx.update(cRef, {
        'lastMessage': done ? 'Deal complete 🎉' : text,
        'lastSenderId': me.uid,
        'lastAt': FieldValue.serverTimestamp(),
        if (done) 'closed': true,
      });
    });
  }
}
