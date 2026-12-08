import 'package:flutter/material.dart';
import '../models.dart';
import '../services/auth_service.dart';
import '../services/chat_service.dart';
import '../theme.dart';
import '../widgets.dart';
import 'chat_screen.dart';

/// All conversations the signed-in user is part of (as buyer or seller).
class InboxScreen extends StatefulWidget {
  const InboxScreen({super.key});
  @override
  State<InboxScreen> createState() => _InboxState();
}

class _InboxState extends State<InboxScreen> {
  final _chats = ChatService.mine().asBroadcastStream();

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Messages')),
        body: StreamBuilder<List<ChatRec>>(
          stream: _chats,
          builder: (context, snap) {
            if (snap.hasError) return const Center(child: Text('Couldn’t load your messages.'));
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final list = snap.data!;
            if (list.isEmpty) {
              return const Center(
                  child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('No conversations yet. Open an item and tap “Contact seller” to start bargaining.',
                    textAlign: TextAlign.center, style: TextStyle(color: kMuted)),
              ));
            }
            final me = AuthService.uid;
            return ListView.separated(
              padding: const EdgeInsets.all(12),
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(height: 6),
              itemBuilder: (_, i) {
                final c = list[i];
                final other = c.otherName(me);
                final role = me == c.sellerId ? 'Buyer' : 'Seller';
                return Card(
                  color: Colors.white, margin: EdgeInsets.zero,
                  child: ListTile(
                    leading: CircleAvatar(
                        backgroundColor: kLime,
                        child: Text(other.isEmpty ? '?' : other[0].toUpperCase(),
                            style: const TextStyle(color: kGreen, fontWeight: FontWeight.w800))),
                    title: Text('$other · $role', maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                        '${c.productTitle}\n${c.lastMessage.isEmpty ? 'No messages yet' : c.lastMessage}',
                        maxLines: 2, overflow: TextOverflow.ellipsis),
                    isThreeLine: true,
                    trailing: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      if (c.lastAt != null) Text(hhmm(c.lastAt!), style: const TextStyle(fontSize: 11, color: kMuted)),
                      const SizedBox(height: 4),
                      if (c.closed)
                        const Icon(Icons.lock_outline, size: 16, color: kMuted)
                      else if (c.orderId != null)
                        const Icon(Icons.handshake_outlined, size: 18, color: kGreen),
                    ]),
                    onTap: () => Navigator.push(
                        context, MaterialPageRoute(builder: (_) => ChatScreen(chatId: c.id))),
                  ),
                );
              },
            );
          },
        ),
      );
}
