import 'package:flutter/material.dart';
import '../models.dart';
import '../services/auth_service.dart';
import '../services/chat_service.dart';
import '../services/payment_service.dart';
import '../theme.dart';
import '../widgets.dart';
import 'chat_screen.dart';
import 'map_screens.dart';

class CheckoutScreen extends StatefulWidget {
  final Product product;

  /// Price the seller agreed to in chat (null = the listed price).
  final int? agreedPrice;
  const CheckoutScreen({super.key, required this.product, this.agreedPrice});
  @override
  State<CheckoutScreen> createState() => _CheckoutState();
}

class _CheckoutState extends State<CheckoutScreen> {
  PayMethod _m = PayMethod.bkash;
  // The seller's suggested spot is pre-filled; the buyer can change it on the map.
  late PickupSpot? _spot = widget.product.pickup;
  final _wallet = TextEditingController(), _pin = TextEditingController();
  final _card = TextEditingController(), _exp = TextEditingController(), _cvc = TextEditingController();
  String? _err;

  static const _opts = [
    (PayMethod.bkash, 'bKash', 'Mobile wallet'),
    (PayMethod.nagad, 'Nagad', 'Mobile wallet'),
    (PayMethod.card, 'Debit or credit card', 'Visa, Mastercard'),
    (PayMethod.cash, 'Cash at pickup', 'Pay the seller in person'),
  ];

  int get _price => widget.agreedPrice ?? widget.product.price;

  String? _validate() {
    if (_spot == null) return 'Choose your campus pickup spot on the map.';
    if (_m == PayMethod.card) {
      final n = _card.text.replaceAll(' ', '');
      if (!RegExp(r'^\d{16}$').hasMatch(n)) return 'Enter a 16-digit card number.';
      if (!RegExp(r'^(0[1-9]|1[0-2])/\d\d$').hasMatch(_exp.text)) return 'Enter expiry as MM/YY.';
      if (!RegExp(r'^\d{3,4}$').hasMatch(_cvc.text)) return 'Enter the 3-digit CVC.';
    } else if (_m != PayMethod.cash) {
      if (!RegExp(r'^01\d{9}$').hasMatch(_wallet.text)) return 'Enter an 11-digit wallet number starting with 01.';
      if (!RegExp(r'^\d{5}$').hasMatch(_pin.text)) return 'Enter your 5-digit PIN.';
    }
    return null;
  }

  void _review() {
    final e = _validate();
    if (e != null) return setState(() => _err = e);
    final d = PayDetails(
        wallet: _wallet.text, pin: _pin.text, card: _card.text.replaceAll(' ', ''), expiry: _exp.text, cvc: _cvc.text);
    Navigator.push(context, MaterialPageRoute(
        builder: (_) => ReviewScreen(product: widget.product, price: _price, method: _m, details: d, spot: _spot!)));
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    return Scaffold(
      appBar: AppBar(title: const Text('Checkout')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('A little closer to yours', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        _ItemRow(p, _price),
        const SizedBox(height: 16),
        const Text('Payment method', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        const SizedBox(height: 8),
        for (final o in _opts)
          Card(
            color: _m == o.$1 ? kLime : Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: _m == o.$1 ? kGreen : kLine, width: 1.5)),
            child: ListTile(
              leading: Icon(_m == o.$1 ? Icons.radio_button_checked : Icons.radio_button_off, color: kGreen),
              title: Text(o.$2, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(o.$3),
              onTap: () => setState(() { _m = o.$1; _err = null; }),
            ),
          ),
        const SizedBox(height: 8),
        if (_m == PayMethod.card) ...[
          TextField(controller: _card, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Card number')),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: TextField(controller: _exp, decoration: const InputDecoration(labelText: 'Expiry (MM/YY)'))),
            const SizedBox(width: 10),
            Expanded(child: TextField(controller: _cvc, obscureText: true, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'CVC'))),
          ]),
        ] else if (_m == PayMethod.cash)
          Text('You’ll pay ${tk(_price)} in cash when you meet the seller.', style: const TextStyle(color: kMuted))
        else ...[
          TextField(controller: _wallet, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Wallet number')),
          const SizedBox(height: 10),
          TextField(controller: _pin, obscureText: true, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'PIN')),
        ],
        const SizedBox(height: 16),
        SpotField(
          label: 'Campus pickup spot',
          spot: _spot,
          helper: p.pickup != null ? 'The seller suggested a spot. Tap to change it on the map.' : 'The seller will see this spot too.',
          onChanged: (s) => setState(() { _spot = s; _err = null; }),
        ),
        ErrorText(_err),
        const SizedBox(height: 16),
        FilledButton(onPressed: _review, child: const Text('Review order')),
      ]),
    );
  }
}

class _ItemRow extends StatelessWidget {
  final Product p;
  final int price;
  const _ItemRow(this.p, this.price);
  @override
  Widget build(BuildContext context) => Card(
        color: Colors.white,
        child: ListTile(
          leading: ClipRRect(borderRadius: BorderRadius.circular(8),
              child: SizedBox(width: 52, height: 52, child: ProductImage(p, height: 52, iconSize: 24))),
          title: Text(p.title, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text('Sold by ${p.sellerName}'),
          trailing: Text(tk(price), style: const TextStyle(fontWeight: FontWeight.w800, color: kGreen)),
        ),
      );
}

class ReviewScreen extends StatefulWidget {
  final Product product;
  final int price;
  final PayMethod method;
  final PayDetails details;
  final PickupSpot spot;
  const ReviewScreen({super.key, required this.product, required this.price, required this.method, required this.details, required this.spot});
  @override
  State<ReviewScreen> createState() => _ReviewState();
}

class _ReviewState extends State<ReviewScreen> {
  bool _busy = false;
  String? _err;

  Future<void> _pay() async {
    setState(() { _busy = true; _err = null; });
    try {
      final ref = await PaymentService.placeOrder(
          product: widget.product, price: widget.price, method: widget.method, details: widget.details, spot: widget.spot);
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => ConfirmationScreen(
              product: widget.product, price: widget.price, method: widget.method, pickup: widget.spot.name, reference: ref)),
          (r) => r.isFirst);
    } on StateError catch (e) {
      setState(() { _err = e.message; _busy = false; });
    } catch (_) {
      setState(() { _err = 'Something went wrong. You haven’t been charged. Try again.'; _busy = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    Widget row(String a, String b, {bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(a, style: TextStyle(fontWeight: bold ? FontWeight.w800 : null)),
            Flexible(child: Text(b, textAlign: TextAlign.right, style: TextStyle(fontWeight: bold ? FontWeight.w800 : null, color: bold ? kGreen : null))),
          ]),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('Review order')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('One last look', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        _ItemRow(p, widget.price),
        Card(
          color: Colors.white,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(children: [
              row('Item', tk(widget.price)),
              if (widget.price != p.price) row('Listed price', tk(p.price)),
              row('Campus pickup', 'Free'),
              row('Payment', widget.method.label),
              row('Pickup at', widget.spot.name),
              const Divider(),
              row('Total', tk(widget.price), bold: true),
            ]),
          ),
        ),
        ErrorText(_err),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _busy ? null : _pay,
          child: _busy
              ? const Row(mainAxisSize: MainAxisSize.min, children: [
                  SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                  SizedBox(width: 10), Text('Processing payment…')])
              : Text(widget.method == PayMethod.cash ? 'Confirm order' : 'Pay ${tk(widget.price)}'),
        ),
      ]),
    );
  }
}

class ConfirmationScreen extends StatelessWidget {
  final Product product;
  final int price;
  final PayMethod method;
  final String pickup, reference;
  const ConfirmationScreen({super.key, required this.product, required this.price, required this.method, required this.pickup, required this.reference});

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(children: [
              const Spacer(),
              const CircleAvatar(radius: 36, backgroundColor: kGreen, child: Icon(Icons.check, color: Colors.white, size: 40)),
              const SizedBox(height: 16),
              const Text('It’s yours!', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text(method == PayMethod.cash
                  ? 'Your order is confirmed. Pay the seller at pickup.'
                  : 'Payment received. The seller can now see your order.',
                  textAlign: TextAlign.center, style: const TextStyle(color: kMuted)),
              const SizedBox(height: 16),
              Card(
                color: Colors.white,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(children: [
                    _r('Reference', reference), _r('Item', product.title),
                    _r('Amount', '${tk(price)} · ${method.label}'), _r('Pickup', pickup),
                  ]),
                ),
              ),
              const SizedBox(height: 12),
              const Text('Chat with the seller to arrange the hand-over. The chat stays open until you have the item and the seller has the money.',
                  textAlign: TextAlign.center, style: TextStyle(color: kMuted, fontSize: 12.5)),
              const Spacer(),
              FilledButton(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(
                      builder: (_) => ChatScreen(chatId: ChatService.idFor(product.id, AuthService.uid)))),
                  child: const Text('Chat with seller')),
              const SizedBox(height: 8),
              OutlinedButton(onPressed: () => Navigator.popUntil(context, (r) => r.isFirst), child: const Text('Continue browsing')),
            ]),
          ),
        ),
      );

  Widget _r(String a, String b) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(a, style: const TextStyle(color: kMuted)),
          Flexible(child: Text(b, textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w600))),
        ]),
      );
}
