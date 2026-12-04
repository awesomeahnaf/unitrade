import 'package:cloud_firestore/cloud_firestore.dart';
import '../models.dart';
import 'auth_service.dart';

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
  ///    buyers paying for the same item), 2) charge, 3) mark the order paid.
  /// If the charge fails the reservation is rolled back.
  static Future<String> placeOrder({
    required Product product,
    required PayMethod method,
    required PayDetails details,
    required String pickup,
  }) async {
    final uid = AuthService.uid;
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
        'sellerId': product.sellerId,
        'productId': product.id,
        'title': product.title,
        'price': product.price,
        'method': method.label,
        'pickup': pickup,
        'status': 'pending',
        'reference': null,
        'createdAt': FieldValue.serverTimestamp(),
      });
    });

    if (method == PayMethod.cash) {
      await oRef.update({'status': 'pay_at_pickup', 'reference': short});
      return short;
    }

    PayResult res;
    try {
      res = await gateway.charge(method: method, amount: product.price, details: details);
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
    await oRef.update({'status': 'paid', 'reference': res.reference});
    return res.reference!;
  }

  static Stream<List<OrderRec>> myOrders() => _db
      .collection('orders')
      .where('buyerId', isEqualTo: AuthService.uid)
      .snapshots()
      .map((s) => s.docs.map(OrderRec.fromDoc).toList()
        ..sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0))));
}
