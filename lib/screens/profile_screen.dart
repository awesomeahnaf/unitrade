import 'package:flutter/material.dart';
import '../models.dart';
import '../services/auth_service.dart';
import '../services/payment_service.dart';
import '../theme.dart';
import '../widgets.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileState();
}

class _ProfileState extends State<ProfileScreen> {
  final _name = TextEditingController(), _uni = TextEditingController();
  final _orders = PaymentService.myOrders().asBroadcastStream();
  bool _loaded = false;

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) return snack(context, 'Enter your name.');
    try {
      await AuthService.updateProfile(_name.text.trim(), _uni.text.trim());
      if (mounted) snack(context, 'Profile updated');
    } catch (_) {
      if (mounted) snack(context, 'Couldn’t update your profile. Try again.');
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<AppUser?>(
        stream: AuthService.profile(),
        builder: (context, snap) {
          final u = snap.data;
          if (u != null && !_loaded) {
            _name.text = u.name;
            _uni.text = u.university;
            _loaded = true;
          }
          return ListView(padding: const EdgeInsets.all(16), children: [
            Text('Hello, ${(u?.name ?? '').split(' ').first}',
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
            Text(u?.university ?? '', style: const TextStyle(color: kMuted)),
            const SizedBox(height: 14),
            TextField(controller: _name, decoration: const InputDecoration(labelText: 'Full name')),
            const SizedBox(height: 12),
            TextField(controller: TextEditingController(text: u?.email), enabled: false,
                decoration: const InputDecoration(labelText: 'Email')),
            const SizedBox(height: 12),
            TextField(controller: _uni, decoration: const InputDecoration(labelText: 'University')),
            const SizedBox(height: 14),
            FilledButton(onPressed: _save, child: const Text('Save changes')),
            const SizedBox(height: 20),
            const Text('Purchases', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            StreamBuilder<List<OrderRec>>(
              stream: _orders,
              builder: (context, os) {
                final list = os.data ?? [];
                if (list.isEmpty) return const Padding(padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text('No purchases yet.', style: TextStyle(color: kMuted)));
                return Column(children: [
                  for (final o in list)
                    Card(
                      color: Colors.white,
                      child: ListTile(
                        title: Text(o.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text('${o.reference ?? ''} · ${o.method}\nPickup: ${o.pickup}'),
                        isThreeLine: true,
                        trailing: Text(tk(o.price), style: const TextStyle(fontWeight: FontWeight.w800, color: kGreen)),
                      ),
                    ),
                ]);
              },
            ),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: AuthService.logout, child: const Text('Sign out')),
          ]);
        },
      );
}
