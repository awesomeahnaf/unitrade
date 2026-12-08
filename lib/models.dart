import 'package:cloud_firestore/cloud_firestore.dart';

const categories = [
  'Books & Academic Materials', 'Electronics', 'Furniture', 'Clothing',
  'Accessories', 'Sports Equipment', 'Other'
];
/// The one fixed admin account. Register this email once in the app (any password)
/// and that account is the admin. Keep it in sync with isAdmin() in firestore.rules.
const kAdminEmail = 'admin@unitrade.app';

const conditions = ['New', 'Like new', 'Good', 'Fair'];

/// Quick labels offered on the map picker. The real location is whatever pin
/// the user drops on the map; these just save typing.
const pickupSpots = [
  'Central Library entrance', 'Cafeteria front gate', 'Main gate bench', 'Student union lobby'
];

/// A meeting point chosen on the map.
class PickupSpot {
  final String name;
  final double lat, lng;
  const PickupSpot(this.name, this.lat, this.lng);
}

class Product {
  final String id, title, description, category, condition, sellerId, sellerName, sellerEmail;
  final int price;
  final String? imageUrl, buyerId, imageB64;
  final bool sold, isDemo;
  final DateTime? createdAt;
  final String? pickupName;
  final double? pickupLat, pickupLng;

  const Product({
    required this.id, required this.title, required this.description, required this.category,
    required this.condition, required this.sellerId, required this.sellerName,
    required this.sellerEmail, required this.price, this.imageUrl, this.imageB64, this.buyerId,
    this.sold = false, this.isDemo = false, this.createdAt,
    this.pickupName, this.pickupLat, this.pickupLng,
  });

  /// The seller's suggested meeting spot, if they set one.
  PickupSpot? get pickup => (pickupLat == null || pickupLng == null)
      ? null
      : PickupSpot(pickupName ?? 'Pickup spot', pickupLat!, pickupLng!);

  factory Product.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data()!;
    return Product(
      id: d.id,
      title: m['title'] ?? '',
      description: m['description'] ?? '',
      category: m['category'] ?? 'Other',
      condition: m['condition'] ?? 'Good',
      sellerId: m['sellerId'] ?? '',
      sellerName: m['sellerName'] ?? 'Student',
      sellerEmail: m['sellerEmail'] ?? '',
      price: (m['price'] ?? 0).toInt(),
      imageUrl: m['imageUrl'],
      buyerId: m['buyerId'],
      sold: m['sold'] ?? false,
      isDemo: m['isDemo'] ?? false,
      createdAt: (m['createdAt'] as Timestamp?)?.toDate(),
      imageB64: m['imageB64'],
      pickupName: m['pickupName'],
      pickupLat: (m['pickupLat'] as num?)?.toDouble(),
      pickupLng: (m['pickupLng'] as num?)?.toDouble(),
    );
  }
}

class AppUser {
  final String uid, name, email, university;
  final bool banned, isDemo;
  const AppUser(this.uid, this.name, this.email, this.university,
      {this.banned = false, this.isDemo = false});
}

class OrderRec {
  final String id, productId, title, method, pickup, status, buyerId, sellerId;
  final String? reference, buyerName, sellerName;
  final int price;
  final bool buyerReceived, sellerPaid;
  final double? pickupLat, pickupLng;
  final DateTime? createdAt;

  const OrderRec({
    required this.id, required this.productId, required this.title, required this.price,
    required this.method, required this.pickup, required this.status,
    required this.buyerId, required this.sellerId,
    this.reference, this.buyerName, this.sellerName,
    this.buyerReceived = false, this.sellerPaid = false,
    this.pickupLat, this.pickupLng, this.createdAt,
  });

  /// A deal is finished only when the buyer has the item AND the seller has the money.
  bool get completed => status == 'completed';
  String get chatId => '${productId}_$buyerId';
  PickupSpot? get spot =>
      (pickupLat == null || pickupLng == null) ? null : PickupSpot(pickup, pickupLat!, pickupLng!);

  factory OrderRec.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data()!;
    return OrderRec(
      id: d.id,
      productId: m['productId'] ?? '',
      title: m['title'] ?? '',
      price: (m['price'] ?? 0).toInt(),
      method: m['method'] ?? '',
      pickup: m['pickup'] ?? '',
      status: m['status'] ?? '',
      buyerId: m['buyerId'] ?? '',
      sellerId: m['sellerId'] ?? '',
      reference: m['reference'],
      buyerName: m['buyerName'],
      sellerName: m['sellerName'],
      buyerReceived: m['buyerReceived'] ?? false,
      sellerPaid: m['sellerPaid'] ?? false,
      pickupLat: (m['pickupLat'] as num?)?.toDouble(),
      pickupLng: (m['pickupLng'] as num?)?.toDouble(),
      createdAt: (m['createdAt'] as Timestamp?)?.toDate(),
    );
  }
}

/// One buyer <-> seller conversation about one product.
class ChatRec {
  final String id, productId, productTitle, sellerId, sellerName, buyerId, buyerName;
  final String lastMessage, lastSenderId;
  final int productPrice;
  final int? agreedPrice;
  final String? orderId;
  final bool closed;
  final DateTime? lastAt;

  const ChatRec({
    required this.id, required this.productId, required this.productTitle,
    required this.sellerId, required this.sellerName, required this.buyerId,
    required this.buyerName, required this.lastMessage, required this.lastSenderId,
    required this.productPrice, this.agreedPrice, this.orderId, this.closed = false, this.lastAt,
  });

  String otherName(String me) => me == sellerId ? buyerName : sellerName;
  String otherId(String me) => me == sellerId ? buyerId : sellerId;
  bool get sellerIsDemo => sellerId.startsWith('demo_');

  factory ChatRec.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data()!;
    return ChatRec(
      id: d.id,
      productId: m['productId'] ?? '',
      productTitle: m['productTitle'] ?? '',
      sellerId: m['sellerId'] ?? '',
      sellerName: m['sellerName'] ?? 'Seller',
      buyerId: m['buyerId'] ?? '',
      buyerName: m['buyerName'] ?? 'Buyer',
      lastMessage: m['lastMessage'] ?? '',
      lastSenderId: m['lastSenderId'] ?? '',
      productPrice: (m['productPrice'] ?? 0).toInt(),
      agreedPrice: (m['agreedPrice'] as num?)?.toInt(),
      orderId: m['orderId'],
      closed: m['closed'] ?? false,
      lastAt: (m['lastAt'] as Timestamp?)?.toDate(),
    );
  }
}

/// type: text | offer | location | system
class ChatMsg {
  final String id, senderId, senderName, type, text;
  final int? amount;
  final String? offerStatus, placeName; // offerStatus: pending | accepted | declined
  final double? lat, lng;
  final DateTime createdAt;

  const ChatMsg({
    required this.id, required this.senderId, required this.senderName, required this.type,
    required this.text, required this.createdAt,
    this.amount, this.offerStatus, this.placeName, this.lat, this.lng,
  });

  PickupSpot? get spot =>
      (lat == null || lng == null) ? null : PickupSpot(placeName ?? 'Shared spot', lat!, lng!);

  factory ChatMsg.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data()!;
    return ChatMsg(
      id: d.id,
      senderId: m['senderId'] ?? '',
      senderName: m['senderName'] ?? '',
      type: m['type'] ?? 'text',
      text: m['text'] ?? '',
      amount: (m['amount'] as num?)?.toInt(),
      offerStatus: m['offerStatus'],
      placeName: m['placeName'],
      lat: (m['lat'] as num?)?.toDouble(),
      lng: (m['lng'] as num?)?.toDouble(),
      // A just-sent message has no server timestamp yet; treat it as "now".
      createdAt: (m['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }
}

const reportReasons = [
  'Scam or fake listing', 'No-show at pickup', 'Rude or abusive messages',
  'Item not as described', 'Payment problem', 'Other',
];

class ReportRec {
  final String id, reporterId, reporterName, reportedId, reportedName, reportedRole;
  final String reason, details, status;
  final String? productId, productTitle, chatId, resolution;
  final DateTime? createdAt;

  const ReportRec({
    required this.id, required this.reporterId, required this.reporterName,
    required this.reportedId, required this.reportedName, required this.reportedRole,
    required this.reason, required this.details, required this.status,
    this.productId, this.productTitle, this.chatId, this.resolution, this.createdAt,
  });

  factory ReportRec.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data()!;
    return ReportRec(
      id: d.id,
      reporterId: m['reporterId'] ?? '',
      reporterName: m['reporterName'] ?? '',
      reportedId: m['reportedId'] ?? '',
      reportedName: m['reportedName'] ?? '',
      reportedRole: m['reportedRole'] ?? 'seller',
      reason: m['reason'] ?? '',
      details: m['details'] ?? '',
      status: m['status'] ?? 'open',
      productId: m['productId'],
      productTitle: m['productTitle'],
      chatId: m['chatId'],
      resolution: m['resolution'],
      createdAt: (m['createdAt'] as Timestamp?)?.toDate(),
    );
  }
}
