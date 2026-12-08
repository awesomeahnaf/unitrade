import 'package:cloud_firestore/cloud_firestore.dart';
import '../models.dart';
import 'auth_service.dart';

final _db = FirebaseFirestore.instance;

/// Real-time buyer <-> seller chat, built on Firestore snapshot listeners.
///
///   chats/{productId}_{buyerId}            one thread per buyer per product
///   chats/{id}/messages/{messageId}        text | offer | location | system
class ChatService {
  static String idFor(String productId, String buyerId) => '${productId}_$buyerId';

  static DocumentReference<Map<String, dynamic>> _ref(String id) => _db.collection('chats').doc(id);
  static CollectionReference<Map<String, dynamic>> _msgs(String id) => _ref(id).collection('messages');

  /// Buyer opens (creating it on first use) the thread for [p]. Returns the chat id.
  static Future<String> openFor(Product p) async {
    final me = AuthService.user!;
    final id = idFor(p.id, me.uid);
    final ref = _ref(id);
    if (!(await ref.get()).exists) {
      await ref.set({
        'productId': p.id, 'productTitle': p.title, 'productPrice': p.price,
        'sellerId': p.sellerId, 'sellerName': p.sellerName,
        'buyerId': me.uid, 'buyerName': me.displayName ?? 'Student',
        'participants': [p.sellerId, me.uid],
        'lastMessage': '', 'lastSenderId': '',
        'lastAt': FieldValue.serverTimestamp(),
        'createdAt': FieldValue.serverTimestamp(),
        'agreedPrice': null, 'orderId': null, 'closed': false,
      });
    }
    return id;
  }

  static Stream<ChatRec?> watch(String id) =>
      _ref(id).snapshots().map((d) => d.exists ? ChatRec.fromDoc(d) : null);

  /// The price the seller has committed to for the current buyer (after bargaining).
  static Stream<int?> agreedPrice(String productId) =>
      watch(idFor(productId, AuthService.uid)).map((c) => c?.agreedPrice);

  static Stream<List<ChatRec>> mine() => _db
      .collection('chats')
      .where('participants', arrayContains: AuthService.uid)
      .snapshots()
      .map((s) => s.docs.map(ChatRec.fromDoc).toList()
        ..sort((a, b) => (b.lastAt ?? DateTime.now()).compareTo(a.lastAt ?? DateTime.now())));

  /// Newest first (the chat list is displayed reversed).
  static Stream<List<ChatMsg>> messages(String chatId) => _msgs(chatId)
      .orderBy('createdAt', descending: true)
      .limit(150)
      .snapshots()
      .map((s) => s.docs.map(ChatMsg.fromDoc).toList());

  static Future<void> _post(String chatId, Map<String, dynamic> msg, String preview,
      {Map<String, dynamic> chatUpdate = const {}}) {
    final me = AuthService.user!;
    final b = _db.batch();
    b.set(_msgs(chatId).doc(), {
      ...msg,
      'senderId': me.uid,
      'senderName': me.displayName ?? 'Student',
      'createdAt': FieldValue.serverTimestamp(),
    });
    b.update(_ref(chatId), {
      'lastMessage': preview,
      'lastSenderId': me.uid,
      'lastAt': FieldValue.serverTimestamp(),
      ...chatUpdate,
    });
    return b.commit();
  }

  static Future<void> sendText(String chatId, String text) =>
      _post(chatId, {'type': 'text', 'text': text}, text);

  /// Buyer offers a price, or the seller counters. A seller's offer is a
  /// commitment: it becomes the price the buyer can check out at.
  static Future<void> sendOffer(ChatRec c, int amount) {
    final seller = AuthService.uid == c.sellerId;
    return _post(c.id, {'type': 'offer', 'amount': amount, 'offerStatus': 'pending', 'text': ''},
        '💰 Offer ৳$amount',
        chatUpdate: seller ? {'agreedPrice': amount} : const {});
  }

  /// Seller answers a buyer's offer. Accepting locks that price in for checkout.
  static Future<void> answerOffer(ChatRec c, ChatMsg offer, bool accept) {
    final me = AuthService.user!;
    final b = _db.batch();
    b.update(_msgs(c.id).doc(offer.id), {'offerStatus': accept ? 'accepted' : 'declined'});
    final text = accept
        ? 'Seller accepted ৳${offer.amount}. The buyer can now buy at this price.'
        : 'Seller declined the offer of ৳${offer.amount}.';
    b.set(_msgs(c.id).doc(), {
      'type': 'system', 'text': text, 'senderId': me.uid, 'senderName': me.displayName ?? 'Student',
      'createdAt': FieldValue.serverTimestamp(),
    });
    b.update(_ref(c.id), {
      'lastMessage': text, 'lastSenderId': me.uid, 'lastAt': FieldValue.serverTimestamp(),
      if (accept) 'agreedPrice': offer.amount,
    });
    return b.commit();
  }

  static Future<void> sendLocation(String chatId, PickupSpot s) => _post(
      chatId,
      {'type': 'location', 'text': '', 'placeName': s.name, 'lat': s.lat, 'lng': s.lng},
      '📍 ${s.name}');

  /// Called after a successful purchase: links the order to the thread (creating
  /// the thread if the buyer never chatted) and posts a summary.
  static Future<void> attachOrder({
    required Product product, required String orderId, required int price,
    required String method, required String spotName,
  }) async {
    final me = AuthService.user!;
    final id = await openFor(product);
    final text = 'Order placed: ৳$price via $method. Pickup: $spotName. '
        'Chat stays open until the buyer has the item and the seller has the money.';
    final b = _db.batch();
    b.set(_msgs(id).doc(), {
      'type': 'system', 'text': text, 'senderId': me.uid, 'senderName': me.displayName ?? 'Student',
      'createdAt': FieldValue.serverTimestamp(),
    });
    b.update(_ref(id), {
      'orderId': orderId, 'lastMessage': 'Order placed', 'lastSenderId': me.uid,
      'lastAt': FieldValue.serverTimestamp(),
    });
    await b.commit();
  }
}
