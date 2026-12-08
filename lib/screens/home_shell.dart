import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import '../models.dart';
import '../services/auth_service.dart';
import '../services/product_service.dart';
import '../services/seed_service.dart';
import '../theme.dart';
import '../widgets.dart';
import 'inbox_screen.dart';
import 'listing_form.dart';
import 'my_listings.dart';
import 'product_detail.dart';
import 'profile_screen.dart';

void openProduct(BuildContext c, Product p) =>
    Navigator.push(c, MaterialPageRoute(builder: (_) => ProductDetailScreen(productId: p.id)));

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _i = 0;
  final _profile = AuthService.profile().asBroadcastStream();
  bool _rulesOld = false;

  @override
  void initState() {
    super.initState();
    // First launch: add demo sellers, buyers and products. A permission error here
    // means the new firestore.rules haven't been published yet, so tell the user.
    SeedService.ensureDemoData().catchError((Object e) {
      if (mounted && e is FirebaseException && e.code == 'permission-denied') setState(() => _rulesOld = true);
    });
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<AppUser?>(
        stream: _profile,
        builder: (context, snap) =>
            snap.data?.banned == true ? const _SuspendedScreen() : _shell(context),
      );

  Widget _shell(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Column(children: [
            if (_rulesOld)
              Container(
                width: double.infinity,
                color: const Color(0xFFFFE9B5),
                padding: const EdgeInsets.all(10),
                child: const Text('Setup needed: publish the updated firestore.rules in the Firebase console '
                    '(Firestore Database > Rules > Publish). Chat, reports, admin and demo data need it.',
                    style: TextStyle(fontSize: 12.5)),
              ),
            Expanded(child: IndexedStack(index: _i, children: [
            const HomeScreen(),
            const SavedScreen(),
            ListingForm(onDone: () => setState(() => _i = 3)),
            const MyListingsScreen(),
            const ProfileScreen(),
          ])),
          ]),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _i,
          onDestinationSelected: (v) => setState(() => _i = v),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
            NavigationDestination(icon: Icon(Icons.favorite_border), selectedIcon: Icon(Icons.favorite), label: 'Saved'),
            NavigationDestination(icon: Icon(Icons.add_circle_outline), selectedIcon: Icon(Icons.add_circle), label: 'Sell'),
            NavigationDestination(icon: Icon(Icons.list_alt_outlined), selectedIcon: Icon(Icons.list_alt), label: 'Listings'),
            NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Profile'),
          ],
        ),
      );
}

/// Shown to accounts an admin has removed from the marketplace.
class _SuspendedScreen extends StatelessWidget {
  const _SuspendedScreen();
  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Icon(Icons.block, size: 56, color: kGreen),
              const SizedBox(height: 16),
              const Text('Account suspended', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              const Text('An admin removed this account from UniTrade after a report. '
                  'If you think this is a mistake, contact your campus UniTrade admin.',
                  textAlign: TextAlign.center, style: TextStyle(color: kMuted)),
              const SizedBox(height: 20),
              OutlinedButton(onPressed: AuthService.logout, child: const Text('Sign out')),
            ]),
          ),
        ),
      );
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _products = ProductService.all().asBroadcastStream();
  final _wish = ProductService.wishlist().asBroadcastStream();
  String _q = '', _cat = 'All', _cond = 'Any';
  final _min = TextEditingController(), _max = TextEditingController();
  final _hidden = ProductService.hiddenSold().asBroadcastStream();

  Future<void> _removeSold(List<Product> sold) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Remove sold products?'),
        content: Text('${sold.length} sold product${sold.length == 1 ? '' : 's'} will disappear from your dashboard. '
            'Nothing is deleted: ongoing deals, chats and orders are not affected, and you can still find them in Messages, Listings and Profile.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ProductService.hideSold(sold.map((p) => p.id));
    } catch (e) {
      if (mounted) snack(context, friendlyError(e));
    }
  }

  List<Product> _filter(List<Product> all) {
    final lo = int.tryParse(_min.text), hi = int.tryParse(_max.text);
    return all.where((p) =>
        p.title.toLowerCase().contains(_q.toLowerCase()) &&
        (_cat == 'All' || p.category == _cat) &&
        (_cond == 'Any' || p.condition == _cond) &&
        (lo == null || p.price >= lo) &&
        (hi == null || p.price <= hi)).toList();
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Expanded(child: Text('UniTrade', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: kGreen))),
              IconButton(
                tooltip: 'Messages',
                icon: const Icon(Icons.chat_bubble_outline, color: kGreen),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const InboxScreen())),
              ),
            ]),
            const SizedBox(height: 10),
            TextField(
              onChanged: (v) => setState(() => _q = v),
              decoration: const InputDecoration(hintText: 'Search items', prefixIcon: Icon(Icons.search), isDense: true),
            ),
            SizedBox(
              height: 48,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final c in ['All', ...categories])
                  Padding(
                    padding: const EdgeInsets.only(right: 8, top: 8, bottom: 6),
                    child: ChoiceChip(label: Text(c), selected: _cat == c, onSelected: (_) => setState(() => _cat = c)),
                  ),
              ]),
            ),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Refine your finds', style: TextStyle(fontSize: 13, color: kMuted)),
              children: [
                Row(children: [
                  Expanded(child: TextField(controller: _min, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(labelText: 'Min ৳', isDense: true))),
                  const SizedBox(width: 10),
                  Expanded(child: TextField(controller: _max, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(labelText: 'Max ৳', isDense: true))),
                ]),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: _cond,
                  decoration: const InputDecoration(labelText: 'Condition', isDense: true),
                  items: ['Any', ...conditions].map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                  onChanged: (v) => setState(() => _cond = v!),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ]),
        ),
        Expanded(
          child: StreamBuilder<List<Product>>(
            stream: _products,
            builder: (context, ps) {
              if (ps.hasError) return const Center(child: Text('Couldn’t load items. Check your connection.'));
              if (!ps.hasData) return const Center(child: CircularProgressIndicator());
              return StreamBuilder<Set<String>>(
                stream: _hidden,
                builder: (context, hs) {
                  final hidden = hs.data ?? <String>{};
                  // Sold products stay hidden only while they are sold (a relist shows up again).
                  final visible = ps.data!.where((p) => !(p.sold && hidden.contains(p.id))).toList();
                  final sold = visible.where((p) => p.sold).toList();
                  return Column(children: [
                    if (sold.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                        child: Row(children: [
                          Expanded(
                            child: Text('${sold.length} sold product${sold.length == 1 ? '' : 's'} on the dashboard',
                                style: const TextStyle(color: kMuted, fontSize: 13)),
                          ),
                          TextButton.icon(
                            onPressed: () => _removeSold(sold),
                            icon: const Icon(Icons.visibility_off_outlined, size: 18),
                            label: const Text('Remove sold products'),
                          ),
                        ]),
                      ),
                    Expanded(
                      child: StreamBuilder<Set<String>>(
                        stream: _wish,
                        builder: (context, ws) => ProductGrid(
                          items: _filter(visible),
                          saved: ws.data ?? {},
                          onOpen: (p) => openProduct(context, p),
                          onHeart: (p, s) => ProductService.toggleWish(p.id, s),
                          empty: 'No items match. Try clearing a filter.',
                        ),
                      ),
                    ),
                  ]);
                },
              );
            },
          ),
        ),
      ]);
}

class SavedScreen extends StatefulWidget {
  const SavedScreen({super.key});
  @override
  State<SavedScreen> createState() => _SavedScreenState();
}

class _SavedScreenState extends State<SavedScreen> {
  final _products = ProductService.all().asBroadcastStream();
  final _wish = ProductService.wishlist().asBroadcastStream();

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text('Saved items', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
        ),
        Expanded(
          child: StreamBuilder<Set<String>>(
            stream: _wish,
            builder: (context, ws) => StreamBuilder<List<Product>>(
              stream: _products,
              builder: (context, ps) {
                if (!ps.hasData || !ws.hasData) return const Center(child: CircularProgressIndicator());
                final saved = ws.data!;
                return ProductGrid(
                  items: ps.data!.where((p) => saved.contains(p.id)).toList(),
                  saved: saved,
                  onOpen: (p) => openProduct(context, p),
                  onHeart: (p, s) => ProductService.toggleWish(p.id, s),
                  empty: 'Nothing saved yet. Tap the heart on an item to keep it here.',
                );
              },
            ),
          ),
        ),
      ]);
}
