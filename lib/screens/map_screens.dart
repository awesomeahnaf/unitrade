import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models.dart';
import '../services/auth_service.dart';
import '../theme.dart';

// OpenStreetMap tiles: free and no API key. For heavy production traffic, switch
// to a hosted tile provider (see OSM's tile usage policy).
const _tiles = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
const _userAgent = 'com.unitrade.app';
const _dhaka = LatLng(23.8103, 90.4125);
const _pinColor = Color(0xFFD64535);

/// Approximate starting view for each campus in the sign-up list. It only
/// decides where the map opens; users can pan/zoom and drop the pin anywhere.
LatLng? _campusCenter(String uni) {
  final u = uni.toLowerCase();
  if (u.contains('aiub')) return const LatLng(23.7946, 90.4043);
  if (u.contains('brac')) return const LatLng(23.7808, 90.4072);
  if (u.contains('north south') || u.contains('iub') || u.contains('independent')) {
    return const LatLng(23.8155, 90.4258);
  }
  return null;
}

Widget _tileLayers() => TileLayer(urlTemplate: _tiles, userAgentPackageName: _userAgent);
Widget _attribution() => RichAttributionWidget(attributions: [TextSourceAttribution('OpenStreetMap contributors')]);

Marker _marker(LatLng p) => Marker(
      point: p, width: 48, height: 48, alignment: Alignment.topCenter,
      child: const Icon(Icons.location_on, size: 48, color: _pinColor),
    );

/// Full-screen map. Tap to drop the pin, name the spot, confirm. Pops a [PickupSpot].
class MapPickerScreen extends StatefulWidget {
  final PickupSpot? initial;
  final String title;
  const MapPickerScreen({super.key, this.initial, this.title = 'Choose pickup spot'});
  @override
  State<MapPickerScreen> createState() => _MapPickerState();
}

class _MapPickerState extends State<MapPickerScreen> {
  final _map = MapController();
  final _label = TextEditingController();
  LatLng? _pin;
  LatLng _center = _dhaka;
  double _zoom = 13;
  late bool _loading = widget.initial == null;

  @override
  void initState() {
    super.initState();
    final i = widget.initial;
    if (i != null) {
      _pin = LatLng(i.lat, i.lng);
      _center = _pin!;
      _zoom = 17;
      _label.text = i.name;
    } else {
      // Open on the user's own campus when we know it.
      AuthService.profile().first.timeout(const Duration(seconds: 3)).then((u) {
        final c = u == null ? null : _campusCenter(u.university);
        if (c != null) {
          _center = c;
          _zoom = 16;
        }
      }).catchError((_) {}).whenComplete(() {
        if (mounted) setState(() => _loading = false);
      });
    }
  }

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  void _zoomBy(double d) => _map.move(_map.camera.center, (_map.camera.zoom + d).clamp(3, 19).toDouble());

  void _confirm() {
    final p = _pin!;
    final name = _label.text.trim().isEmpty ? 'Pinned spot' : _label.text.trim();
    Navigator.pop(context, PickupSpot(name, p.latitude, p.longitude));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : Column(children: [
                Expanded(
                  child: Stack(children: [
                    FlutterMap(
                      mapController: _map,
                      options: MapOptions(
                        initialCenter: _center, initialZoom: _zoom, minZoom: 3, maxZoom: 19,
                        onTap: (_, p) => setState(() => _pin = p),
                      ),
                      children: [
                        _tileLayers(),
                        if (_pin != null) MarkerLayer(markers: [_marker(_pin!)]),
                        _attribution(),
                      ],
                    ),
                    Positioned(
                      right: 12, top: 12,
                      child: Column(children: [
                        FloatingActionButton.small(
                            heroTag: 'zin', backgroundColor: Colors.white, foregroundColor: kGreen,
                            onPressed: () => _zoomBy(1), child: const Icon(Icons.add)),
                        const SizedBox(height: 8),
                        FloatingActionButton.small(
                            heroTag: 'zout', backgroundColor: Colors.white, foregroundColor: kGreen,
                            onPressed: () => _zoomBy(-1), child: const Icon(Icons.remove)),
                      ]),
                    ),
                    if (_pin == null)
                      Positioned(
                        left: 12, right: 64, top: 12,
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(color: kLime, borderRadius: BorderRadius.circular(10)),
                          child: const Text('Tap the map to drop a pin on the exact meeting spot.',
                              style: TextStyle(fontWeight: FontWeight.w600)),
                        ),
                      ),
                  ]),
                ),
                Container(
                  color: kBg,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: SafeArea(
                    top: false,
                    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SizedBox(
                        height: 40,
                        child: ListView(scrollDirection: Axis.horizontal, children: [
                          for (final s in pickupSpots)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ActionChip(label: Text(s), onPressed: () => setState(() => _label.text = s)),
                            ),
                        ]),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _label,
                        decoration: const InputDecoration(
                            labelText: 'Spot name', hintText: 'e.g. Library entrance', isDense: true),
                      ),
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        onPressed: _pin == null ? null : _confirm,
                        icon: const Icon(Icons.check),
                        label: Text(_pin == null ? 'Drop a pin to continue' : 'Confirm this spot'),
                      ),
                    ]),
                  ),
                ),
              ]),
      );
}

/// Read-only map for a chosen spot (what the other person sees).
class MapViewScreen extends StatelessWidget {
  final PickupSpot spot;
  final String title;
  const MapViewScreen({super.key, required this.spot, this.title = 'Pickup spot'});

  Future<void> _openExternal(BuildContext c) async {
    final uri = Uri.parse(
        'https://www.openstreetmap.org/?mlat=${spot.lat}&mlon=${spot.lng}#map=18/${spot.lat}/${spot.lng}');
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && c.mounted) {
      ScaffoldMessenger.of(c).showSnackBar(const SnackBar(content: Text('Couldn’t open the map app.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = LatLng(spot.lat, spot.lng);
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Column(children: [
        Expanded(
          child: FlutterMap(
            options: MapOptions(initialCenter: p, initialZoom: 17, minZoom: 3, maxZoom: 19),
            children: [_tileLayers(), MarkerLayer(markers: [_marker(p)]), _attribution()],
          ),
        ),
        Container(
          color: kBg,
          padding: const EdgeInsets.all(16),
          child: SafeArea(
            top: false,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.location_on, color: _pinColor),
                const SizedBox(width: 6),
                Expanded(child: Text(spot.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
              ]),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => _openExternal(context),
                icon: const Icon(Icons.open_in_new),
                label: const Text('Open in maps'),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Form field that looks like the old pickup dropdown but opens the map picker.
class SpotField extends StatelessWidget {
  final String label, hint;
  final String? helper;
  final PickupSpot? spot;
  final ValueChanged<PickupSpot> onChanged;
  final VoidCallback? onClear;
  const SpotField({
    super.key, required this.label, required this.spot, required this.onChanged,
    this.hint = 'Tap to choose on the map', this.helper, this.onClear,
  });

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () async {
          final r = await Navigator.push<PickupSpot>(
              context, MaterialPageRoute(builder: (_) => MapPickerScreen(initial: spot, title: label)));
          if (r != null) onChanged(r);
        },
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            helperText: helper,
            prefixIcon: const Icon(Icons.location_on_outlined, color: kGreen),
            suffixIcon: (spot != null && onClear != null)
                ? IconButton(icon: const Icon(Icons.close), tooltip: 'Remove', onPressed: onClear)
                : const Icon(Icons.map_outlined, color: kGreen),
          ),
          child: Text(spot?.name ?? hint,
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: spot == null ? kMuted : null)),
        ),
      );
}
