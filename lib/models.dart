import 'package:cloud_firestore/cloud_firestore.dart';

const categories = [
  'Books & Academic Materials', 'Electronics', 'Furniture', 'Clothing',
  'Accessories', 'Sports Equipment', 'Other'
];
const conditions = ['New', 'Like new', 'Good', 'Fair'];
const pickupSpots = [
  'Central Library entrance', 'Cafeteria front gate', 'Main gate bench', 'Student union lobby'
];

class Product {
  final String id, title, description, category, condition, sellerId, sellerName, sellerEmail;
  final int price;
  final String? imageUrl, buyerId, imageB64;
  final bool sold;
  final DateTime? createdAt;

  const Product({
    required this.id, required this.title, required this.description, required this.category,
    required this.condition, required this.sellerId, required this.sellerName,
    required this.sellerEmail, required this.price, this.imageUrl, this.imageB64, this.buyerId,
    this.sold = false, this.createdAt,
  });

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
      createdAt: (m['createdAt'] as Timestamp?)?.toDate(),
      imageB64: m['imageB64'],
    );
  }
}

class AppUser {
  final String uid, name, email, university;
  const AppUser(this.uid, this.name, this.email, this.university);
}

class OrderRec {
  final String id, productId, title, method, pickup, status;
  final String? reference;
  final int price;
  final DateTime? createdAt;
  const OrderRec(this.id, this.productId, this.title, this.price, this.method, this.pickup,
      this.status, this.reference, this.createdAt);

  factory OrderRec.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data()!;
    return OrderRec(d.id, m['productId'] ?? '', m['title'] ?? '', (m['price'] ?? 0).toInt(),
        m['method'] ?? '', m['pickup'] ?? '', m['status'] ?? '', m['reference'],
        (m['createdAt'] as Timestamp?)?.toDate());
  }
}
