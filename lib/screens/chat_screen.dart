import 'package:flutter/material.dart';
import '../models.dart';
import '../services/auth_service.dart';
import '../services/chat_service.dart';
import '../services/payment_service.dart';
import '../services/product_service.dart';
import '../theme.dart';
import '../widgets.dart';
import 'checkout.dart';
import 'map_screens.dart';
import 'product_detail.dart';
import 'report_sheet.dart';

/// Real-time buyer <-> seller chat for one product. It stays open until the deal
/// is fully done: the buyer has the item AND the seller has the money.
/// [readOnly] is used by admins reviewing a reported conversation.
class ChatScreen extends StatefulWidget {
  final String chatId;
  final bool readOnly;
  const ChatScreen({super.key, required this.chatId, this.readOnly = false});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _text = TextEditingController();
  late final _chat = ChatService.watch(widget.chatId).asBroadcastStream();
  late final _msgs = ChatService.messages(widget.chatId).asBroadcastStream();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final t = _text.text.trim();
    if (t.isEmpty) return;
    _text.clear();
    try {
      await ChatService.sendText(widget.chatId, t);
    } catch (e) {
      if (mounted) {
        _text.text = t;
        snack(context, 'Couldn’t send. ${friendlyError(e)}');
      }
    }
  }

  Future<void> _offer(ChatRec c) async {
    final seller = AuthService.uid == c.sellerId;
    final ctl = TextEditingController();
    final amount = await showDialog<int>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, setS) => AlertDialog(
          title: Text(seller ? 'Counter-offer' : 'Make an offer'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Listed at ${tk(c.productPrice)}', style: const TextStyle(color: kMuted)),
            const SizedBox(height: 10),
            TextField(
              controller: ctl, autofocus: true, keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Your price (৳)'),
            ),
            const SizedBox(height: 10),
            Wrap(spacing: 8, children: [
              for (final pct in seller ? [95, 90, 85] : [90, 80, 70])
                ActionChip(
                  label: Text('$pct%'),
                  onPressed: () => setS(() => ctl.text = (c.productPrice * pct / 100).round().toString()),
                ),
            ]),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
            TextButton(
                onPressed: () {
                  final v = int.tryParse(ctl.text.trim());
                  if (v != null && v > 0) Navigator.pop(d, v);
                },
                child: const Text('Send offer')),
          ],
        ),
      ),
    );
    if (amount == null) return;
    try {
      await ChatService.sendOffer(c, amount);
    } catch (e) {
      if (mounted) snack(context, 'Couldn’t send the offer. ${friendlyError(e)}');
    }
  }

  Future<void> _shareSpot() async {
    final s = await Navigator.push<PickupSpot>(
        context, MaterialPageRoute(builder: (_) => const MapPickerScreen(title: 'Share a meeting spot')));
    if (s == null) return;
    try {
      await ChatService.sendLocation(widget.chatId, s);
    } catch (_) {
      if (mounted) snack(context, 'Couldn’t share the spot. Try again.');
    }
  }

  Future<void> _answer(ChatRec c, ChatMsg m, bool accept) async {
    try {
      await ChatService.answerOffer(c, m, accept);
    } catch (_) {
      if (mounted) snack(context, 'Couldn’t update the offer. Try again.');
    }
  }

  Future<void> _buyAt(ChatMsg m, ChatRec c) async {
    final p = await ProductService.getOnce(c.productId);
    if (!mounted) return;
    if (p == null || p.sold) return snack(context, 'This item is no longer available.');
    Navigator.push(context, MaterialPageRoute(builder: (_) => CheckoutScreen(product: p, agreedPrice: m.amount)));
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<ChatRec?>(
        stream: _chat,
        builder: (context, cs) {
          if (cs.connectionState == ConnectionState.waiting) {
            return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
          }
          final c = cs.data;
          if (c == null) {
            return Scaffold(
                appBar: AppBar(title: const Text('Chat')),
                body: Center(
                    child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                      cs.hasError ? friendlyError(cs.error!) : 'This conversation isn’t available.',
                      textAlign: TextAlign.center),
                )));
          }
          final me = AuthService.uid;
          final participant = me == c.sellerId || me == c.buyerId;
          final readOnly = widget.readOnly || !participant;
          final canWrite = !readOnly && !c.closed;
          final iAmSeller = me == c.sellerId;

          return Scaffold(
            appBar: AppBar(
              title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(readOnly ? '${c.buyerName} ↔ ${c.sellerName}' : c.otherName(me),
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                Text(c.productTitle, style: const TextStyle(fontSize: 12, color: kMuted)),
              ]),
              actions: [
                if (!readOnly)
                  PopupMenuButton<String>(
                    onSelected: (_) => showReportSheet(context,
                        reportedId: c.otherId(me), reportedName: c.otherName(me),
                        reportedRole: iAmSeller ? 'buyer' : 'seller',
                        productId: c.productId, productTitle: c.productTitle, chatId: c.id),
                    itemBuilder: (_) => [
                      PopupMenuItem(
                          value: 'report',
                          child: Row(children: [
                            const Icon(Icons.flag_outlined, size: 20),
                            const SizedBox(width: 8),
                            Text('Report ${iAmSeller ? 'buyer' : 'seller'}'),
                          ])),
                    ],
                  ),
              ],
            ),
            // Capped width so the chat reads well in a wide browser window too.
            body: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760), child: Column(children: [
              _ProductBar(c, tappable: !readOnly),
              if (c.orderId != null) _DealPanel(orderId: c.orderId!, readOnly: readOnly),
              if (c.closed)
                _Banner(Icons.lock_outline, 'Deal complete. This chat is closed; the history stays here.'),
              if (c.sellerIsDemo && !readOnly)
                _Banner(Icons.info_outline, 'Demo seller: messages are saved, but no one will reply.'),
              Expanded(
                child: StreamBuilder<List<ChatMsg>>(
                  stream: _msgs,
                  builder: (context, ms) {
                    if (ms.hasError) return const Center(child: Text('Couldn’t load messages.'));
                    if (!ms.hasData) return const Center(child: CircularProgressIndicator());
                    final list = ms.data!;
                    if (list.isEmpty) {
                      return Center(
                          child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                            iAmSeller
                                ? 'No messages yet.'
                                : 'Say hello, or tap “Make an offer” to bargain on the price.',
                            textAlign: TextAlign.center, style: const TextStyle(color: kMuted)),
                      ));
                    }
                    // Only the newest pending offer can be acted on.
                    final latestOffer = list.firstWhere(
                        (m) => m.type == 'offer' && m.offerStatus == 'pending',
                        orElse: () => ChatMsg(id: '', senderId: '', senderName: '', type: '', text: '', createdAt: DateTime(0)));
                    return ListView.builder(
                      reverse: true,
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                      itemCount: list.length,
                      itemBuilder: (_, i) {
                        final m = list[i];
                        if (m.type == 'system') return _SystemNote(m.text);
                        final mine = m.senderId == me;
                        return switch (m.type) {
                          'offer' => _OfferBubble(
                              m: m, mine: mine, canAct: canWrite && c.orderId == null, iAmSeller: iAmSeller,
                              fromSeller: m.senderId == c.sellerId,
                              isLatest: m.id == latestOffer.id,
                              onAccept: () => _answer(c, m, true), onDecline: () => _answer(c, m, false),
                              onBuy: () => _buyAt(m, c)),
                          'location' => _LocationBubble(m: m, mine: mine),
                          _ => _TextBubble(m: m, mine: mine),
                        };
                      },
                    );
                  },
                ),
              ),
              if (canWrite)
                SafeArea(
                  top: false,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                      child: Row(children: [
                        if (c.orderId == null)
                          ActionChip(
                            avatar: const Icon(Icons.sell_outlined, size: 18, color: kGreen),
                            label: Text(iAmSeller ? 'Counter-offer' : 'Make an offer'),
                            onPressed: () => _offer(c),
                          ),
                        const SizedBox(width: 8),
                        ActionChip(
                          avatar: const Icon(Icons.location_on_outlined, size: 18, color: kGreen),
                          label: const Text('Share meeting spot'),
                          onPressed: _shareSpot,
                        ),
                      ]),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
                      child: Row(children: [
                        Expanded(
                          child: TextField(
                            controller: _text, minLines: 1, maxLines: 4,
                            textCapitalization: TextCapitalization.sentences,
                            decoration: const InputDecoration(hintText: 'Message', isDense: true),
                            onSubmitted: (_) => _send(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filled(
                          style: IconButton.styleFrom(backgroundColor: kGreen),
                          onPressed: _send, icon: const Icon(Icons.send, size: 20), tooltip: 'Send',
                        ),
                      ]),
                    ),
                  ]),
                ),
            ]))),
          );
        },
      );
}

class _Banner extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Banner(this.icon, this.text);
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        color: kLime.withAlpha(150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(children: [
          Icon(icon, size: 18, color: kGreen),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 12.5))),
        ]),
      );
}

/// Small header: the item being discussed and the price currently on the table.
class _ProductBar extends StatelessWidget {
  final ChatRec c;
  final bool tappable;
  const _ProductBar(this.c, {required this.tappable});

  @override
  Widget build(BuildContext context) => StreamBuilder<Product?>(
        stream: ProductService.watch(c.productId),
        builder: (context, snap) {
          final p = snap.data;
          final agreed = c.agreedPrice;
          return InkWell(
            onTap: (p == null || !tappable)
                ? null
                : () => Navigator.push(
                    context, MaterialPageRoute(builder: (_) => ProductDetailScreen(productId: p.id))),
            child: Container(
              color: Colors.white,
              padding: const EdgeInsets.all(10),
              child: Row(children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                      width: 44, height: 44,
                      child: p == null
                          ? Container(color: kLine, child: const Icon(Icons.inventory_2_outlined, color: kMuted))
                          : ProductImage(p, height: 44, iconSize: 20)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(c.productTitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    if (agreed != null && agreed != c.productPrice)
                      Text.rich(TextSpan(children: [
                        TextSpan(text: tk(agreed), style: const TextStyle(color: kGreen, fontWeight: FontWeight.w800)),
                        TextSpan(
                            text: '  ${tk(c.productPrice)}',
                            style: const TextStyle(color: kMuted, decoration: TextDecoration.lineThrough)),
                        const TextSpan(text: '  agreed', style: TextStyle(color: kMuted, fontSize: 12)),
                      ]))
                    else
                      Text(tk(c.productPrice), style: const TextStyle(color: kGreen, fontWeight: FontWeight.w800)),
                  ]),
                ),
                if (p != null && tappable) const Icon(Icons.chevron_right, color: kMuted),
              ]),
            ),
          );
        },
      );
}

/// The two-sided hand-over tracker: item received by buyer, money received by seller.
class _DealPanel extends StatelessWidget {
  final String orderId;
  final bool readOnly;
  const _DealPanel({required this.orderId, required this.readOnly});

  Future<void> _confirm(BuildContext context, OrderRec o, bool asBuyer) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(asBuyer ? 'Did you receive the item?' : 'Did you receive the payment?'),
        content: Text(asBuyer
            ? 'Only confirm once “${o.title}” is in your hands and as described.'
            : 'Only confirm once you really have ${tk(o.price)} (${o.method}).'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Not yet')),
          TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Yes, confirm')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await PaymentService.confirm(o, asBuyer: asBuyer);
    } catch (_) {
      if (context.mounted) snack(context, 'Couldn’t confirm right now. Try again.');
    }
  }

  Future<void> _changeSpot(BuildContext context, OrderRec o) async {
    final s = await Navigator.push<PickupSpot>(
        context, MaterialPageRoute(builder: (_) => MapPickerScreen(initial: o.spot, title: 'Change pickup spot')));
    if (s == null) return;
    try {
      await PaymentService.changePickup(o, s);
    } catch (e) {
      if (context.mounted) snack(context, 'Couldn’t change the spot. ${friendlyError(e)}');
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<OrderRec?>(
        stream: PaymentService.watchOrder(orderId),
        builder: (context, snap) {
          final o = snap.data;
          if (o == null) return const SizedBox.shrink();
          final me = AuthService.uid;
          final isBuyer = me == o.buyerId, isSeller = me == o.sellerId;
          Widget step(bool done, String label) => Expanded(
                child: Row(children: [
                  Icon(done ? Icons.check_circle : Icons.radio_button_unchecked,
                      size: 20, color: done ? kGreen : kMuted),
                  const SizedBox(width: 6),
                  Expanded(child: Text(label, style: const TextStyle(fontSize: 12.5))),
                ]),
              );
          final canBuyerConfirm = !readOnly && isBuyer && !o.buyerReceived && o.status != 'pending';
          final canSellerConfirm = !readOnly && isSeller && !o.sellerPaid && o.status != 'pending';
          return Container(
            width: double.infinity,
            decoration: const BoxDecoration(color: kBg, border: Border(bottom: BorderSide(color: kLine))),
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text(o.completed ? 'Deal complete' : 'Deal in progress',
                    style: const TextStyle(fontWeight: FontWeight.w800)),
                const Spacer(),
                Text('${tk(o.price)} · ${o.method}', style: const TextStyle(color: kMuted, fontSize: 12.5)),
              ]),
              const SizedBox(height: 6),
              Row(children: [
                step(o.buyerReceived, 'Buyer has the item'),
                step(o.sellerPaid, 'Seller has the money'),
              ]),
              const SizedBox(height: 6),
              Row(children: [
                const Icon(Icons.location_on_outlined, size: 18, color: kGreen),
                const SizedBox(width: 4),
                Expanded(child: Text('Pickup: ${o.pickup}', maxLines: 1, overflow: TextOverflow.ellipsis)),
                if (o.spot != null)
                  TextButton(
                    style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                    onPressed: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => MapViewScreen(spot: o.spot!, title: 'Pickup spot'))),
                    child: const Text('View map'),
                  ),
                // Pickup is negotiable: either person can move the spot until the deal is done.
                if (!readOnly && !o.completed && (isBuyer || isSeller))
                  TextButton(
                    style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                    onPressed: () => _changeSpot(context, o),
                    child: const Text('Change'),
                  ),
              ]),
              if (canBuyerConfirm)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: FilledButton.tonal(
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(40)),
                      onPressed: () => _confirm(context, o, true),
                      child: const Text('I received the item')),
                ),
              if (canSellerConfirm)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: FilledButton.tonal(
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(40)),
                      onPressed: () => _confirm(context, o, false),
                      child: const Text('I received the payment')),
                ),
            ]),
          );
        },
      );
}

class _SystemNote extends StatelessWidget {
  final String text;
  const _SystemNote(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Center(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 320),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(color: kLine, borderRadius: BorderRadius.circular(99)),
            child: Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: kMuted)),
          ),
        ),
      );
}

Widget _bubble(BuildContext context, bool mine, Widget child, {Color? color}) => Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 3),
        constraints: BoxConstraints(maxWidth: (MediaQuery.of(context).size.width * 0.78).clamp(0, 460).toDouble()),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: color ?? (mine ? kGreen : Colors.white),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(14), topRight: const Radius.circular(14),
            bottomLeft: Radius.circular(mine ? 14 : 3), bottomRight: Radius.circular(mine ? 3 : 14),
          ),
          border: mine ? null : Border.all(color: kLine),
        ),
        child: child,
      ),
    );

class _TextBubble extends StatelessWidget {
  final ChatMsg m;
  final bool mine;
  const _TextBubble({required this.m, required this.mine});
  @override
  Widget build(BuildContext context) => _bubble(
        context, mine,
        Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
          Align(alignment: Alignment.centerLeft,
              child: Text(m.text, style: TextStyle(color: mine ? Colors.white : Colors.black87))),
          const SizedBox(height: 2),
          Text(hhmm(m.createdAt), style: TextStyle(fontSize: 10, color: mine ? Colors.white70 : kMuted)),
        ]),
      );
}

class _LocationBubble extends StatelessWidget {
  final ChatMsg m;
  final bool mine;
  const _LocationBubble({required this.m, required this.mine});
  @override
  Widget build(BuildContext context) {
    final fg = mine ? Colors.white : Colors.black87;
    return _bubble(
      context, mine,
      InkWell(
        onTap: m.spot == null
            ? null
            : () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => MapViewScreen(spot: m.spot!, title: 'Meeting spot'))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.location_on, color: mine ? kLime : const Color(0xFFD64535)),
            const SizedBox(width: 6),
            Flexible(child: Text(m.placeName ?? 'Shared spot', style: TextStyle(fontWeight: FontWeight.w700, color: fg))),
          ]),
          const SizedBox(height: 4),
          Text('Tap to view on map', style: TextStyle(fontSize: 12, color: mine ? Colors.white70 : kGreen)),
          const SizedBox(height: 2),
          Text(hhmm(m.createdAt), style: TextStyle(fontSize: 10, color: mine ? Colors.white70 : kMuted)),
        ]),
      ),
    );
  }
}

class _OfferBubble extends StatelessWidget {
  final ChatMsg m;
  final bool mine, canAct, iAmSeller, isLatest, fromSeller;
  final VoidCallback onAccept, onDecline, onBuy;
  const _OfferBubble({
    required this.m, required this.mine, required this.canAct, required this.iAmSeller,
    required this.fromSeller, required this.isLatest, required this.onAccept, required this.onDecline, required this.onBuy,
  });

  @override
  Widget build(BuildContext context) {
    final status = m.offerStatus ?? 'pending';
    String note;
    if (status == 'accepted') {
      note = 'Accepted ✓';
    } else if (status == 'declined') {
      note = 'Declined';
    } else if (!isLatest) {
      note = 'Replaced by a newer offer';
    } else if (mine) {
      note = fromSeller ? 'Waiting for the buyer' : 'Waiting for the seller';
    } else {
      note = '';
    }

    // Seller answers a buyer's offer; the buyer buys at a seller's counter-offer.
    final sellerCanAnswer = canAct && isLatest && status == 'pending' && iAmSeller && !mine;
    final buyerCanBuy = canAct && isLatest && status == 'pending' && !iAmSeller && !mine && fromSeller;
    final fg = mine ? Colors.white : Colors.black87;

    return _bubble(
      context, mine,
      Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(fromSeller ? 'Seller’s offer' : 'Buyer’s offer',
            style: TextStyle(fontSize: 12, color: mine ? Colors.white70 : kMuted)),
        Text(tk(m.amount ?? 0), style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: fg)),
        if (note.isNotEmpty) Text(note, style: TextStyle(fontSize: 12, color: mine ? Colors.white70 : kMuted)),
        if (sellerCanAnswer) ...[
          const SizedBox(height: 8),
          Row(mainAxisSize: MainAxisSize.min, children: [
            OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(80, 38), padding: const EdgeInsets.symmetric(horizontal: 14)),
                onPressed: onDecline, child: const Text('Decline')),
            const SizedBox(width: 8),
            FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(80, 38), padding: const EdgeInsets.symmetric(horizontal: 14)),
                onPressed: onAccept, child: const Text('Accept')),
          ]),
        ],
        if (buyerCanBuy) ...[
          const SizedBox(height: 8),
          FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(120, 38), padding: const EdgeInsets.symmetric(horizontal: 14)),
              onPressed: onBuy, child: Text('Buy at ${tk(m.amount ?? 0)}')),
        ],
        const SizedBox(height: 2),
        Text(hhmm(m.createdAt), style: TextStyle(fontSize: 10, color: mine ? Colors.white70 : kMuted)),
      ]),
    );
  }
}
