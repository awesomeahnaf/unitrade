import 'package:cloud_firestore/cloud_firestore.dart';
import '../models.dart';
import 'auth_service.dart';

final _db = FirebaseFirestore.instance;

/// Complaints from buyers about sellers and from sellers about buyers.
class ReportService {
  static CollectionReference<Map<String, dynamic>> get _col => _db.collection('reports');

  static Future<void> submit({
    required String reportedId,
    required String reportedName,
    required String reportedRole, // 'seller' | 'buyer'
    required String reason,
    required String details,
    String? productId,
    String? productTitle,
    String? chatId,
  }) {
    final me = AuthService.user!;
    return _col.add({
      'reporterId': me.uid,
      'reporterName': me.displayName ?? 'Student',
      'reportedId': reportedId,
      'reportedName': reportedName,
      'reportedRole': reportedRole,
      'reason': reason,
      'details': details,
      'productId': productId,
      'productTitle': productTitle,
      'chatId': chatId,
      'status': 'open',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  /// Admin only.
  static Stream<List<ReportRec>> all() => _col.snapshots().map((s) => s.docs.map(ReportRec.fromDoc).toList()
    ..sort((a, b) {
      if ((a.status == 'open') != (b.status == 'open')) return a.status == 'open' ? -1 : 1;
      return (b.createdAt ?? DateTime.now()).compareTo(a.createdAt ?? DateTime.now());
    }));

  static Future<void> resolve(String id, String status, String resolution) =>
      _col.doc(id).update({'status': status, 'resolution': resolution, 'resolvedAt': FieldValue.serverTimestamp()});
}
