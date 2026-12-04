import 'package:flutter/material.dart';
import '../models.dart';
import '../services/product_service.dart';
import '../theme.dart';
import '../widgets.dart';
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

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: IndexedStack(index: _i, children: [
            const HomeScreen(),
            const SavedScreen(),
            ListingForm(onDone: () => setState(() => _i = 3)),
            const MyListingsScreen(),
            const ProfileScreen(),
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
            const Text('UniTrade', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: kGreen)),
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
                stream: _wish,
                builder: (context, ws) => ProductGrid(
                  items: _filter(ps.data!),
                  saved: ws.data ?? {},
                  onOpen: (p) => openProduct(context, p),
                  onHeart: (p, s) => ProductService.toggleWish(p.id, s),
                  empty: 'No items match. Try clearing a filter.',
                ),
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
