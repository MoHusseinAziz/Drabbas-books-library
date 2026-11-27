import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/pricing.dart';
import '../../core/zones.dart';
import '../../data/location.dart';
import '../../data/repo.dart';
import '../common/city_map.dart';
import '../common/theme.dart';
import 'ride_tracking.dart';

class RiderHome extends StatefulWidget {
  final AppUser me;
  const RiderHome({super.key, required this.me});
  @override
  State<RiderHome> createState() => _RiderHomeState();
}

class _RiderHomeState extends State<RiderHome> {
  late final Stream<Ride?> _active = Repo.instance.watchMyActiveRideAsRider();

  /// آخر رحلة كانت شغالة، علشان لما تخلص نعرض شاشة التقييم.
  String? _lastRideId;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Ride?>(
      stream: _active,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const LoadingScreen();
        }
        final ride = snap.data;
        if (ride != null) {
          _lastRideId = ride.id;
          return RideTrackingScreen(rideId: ride.id);
        }
        final last = _lastRideId;
        if (last != null) {
          return StreamBuilder<Ride?>(
            stream: Repo.instance.watchRide(last),
            builder: (context, s) {
              final r = s.data;
              if (r == null) return const LoadingScreen();
              if (r.status == RideStatus.completed && r.riderRating == null) {
                return RideDoneScreen(
                    ride: r, onClose: () => setState(() => _lastRideId = null));
              }
              if (r.status == RideStatus.cancelled) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) showMsg(context, 'الرحلة اتلغت');
                });
              }
              _lastRideId = null;
              return RequestRideScreen(me: widget.me);
            },
          );
        }
        return RequestRideScreen(me: widget.me);
      },
    );
  }
}

class RequestRideScreen extends StatefulWidget {
  final AppUser me;
  const RequestRideScreen({super.key, required this.me});
  @override
  State<RequestRideScreen> createState() => _RequestRideScreenState();
}

class _RequestRideScreenState extends State<RequestRideScreen> {
  Spot _pickup = Spot.fromZone(zones.first);
  Spot? _dropoff;
  Vehicle _vehicle = Vehicle.car;
  bool _busy = false;

  /// كل الأماكن اللي ممكن يختار منها: الأماكن المعروفة + الأحياء.
  List<Spot> get _choices => [
        ...places.map(Spot.fromPlace),
        ...zones.map(Spot.fromZone),
      ];

  @override
  void initState() {
    super.initState();
    _useMyLocation(silent: true);
  }

  Future<void> _useMyLocation({bool silent = false}) async {
    final pos = await LocationService.current();
    if (!mounted) return;
    if (pos == null) {
      if (!silent) showMsg(context, 'مقدرناش نحدد مكانك. اختاره من القايمة.');
      return;
    }
    if (!insideServiceArea(pos.latitude, pos.longitude)) {
      if (!silent) showMsg(context, 'انت بره منطقة الخدمة (15 مايو)');
      return;
    }
    final z = nearestZone(pos.latitude, pos.longitude);
    setState(() => _pickup = Spot('موقعي الحالي', pos.latitude, pos.longitude, z.id));
  }

  void _tapMap(LatLng p) {
    if (!insideServiceArea(p.latitude, p.longitude)) {
      showMsg(context, 'المكان ده بره منطقة الخدمة');
      return;
    }
    final z = nearestZone(p.latitude, p.longitude);
    setState(() => _dropoff = Spot('نقطة على الخريطة (${z.name})', p.latitude, p.longitude, z.id));
  }

  Future<void> _request(PriceTable prices) async {
    final drop = _dropoff;
    if (drop == null) return;
    setState(() => _busy = true);
    try {
      await Repo.instance.requestRide(
        me: widget.me,
        vehicle: _vehicle,
        pickup: _pickup,
        dropoff: drop,
        price: prices.price(_vehicle, _pickup.zone, drop.zone),
      );
      // الشاشة هتتغير لوحدها لشاشة متابعة الرحلة.
    } catch (_) {
      if (mounted) showMsg(context, 'الطلب موصلش، اتأكد من النت وجرّب تاني');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('مشوار مايو'),
        actions: [
          IconButton(
            tooltip: 'خروج',
            icon: const Icon(Icons.logout),
            onPressed: () => Repo.instance.auth.signOut(),
          ),
        ],
      ),
      body: StreamBuilder<PriceTable>(
        stream: Repo.instance.watchPrices(),
        builder: (context, snap) {
          final prices = snap.data ?? const PriceTable();
          final drop = _dropoff;
          int priceOf(Vehicle v) =>
              drop == null ? 0 : prices.price(v, _pickup.zone, drop.zone);
          return Column(
            children: [
              Expanded(
                child: CityMap(pickup: _pickup, dropoff: drop, onTap: _tapMap),
              ),
              Material(
                elevation: 8,
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _SpotButton(
                          icon: Icons.my_location,
                          label: 'هتركب منين',
                          value: _pickup.name,
                          onTap: () async {
                            final s = await pickSpot(context, 'هتركب منين؟', _choices);
                            if (s != null) setState(() => _pickup = s);
                          },
                          trailing: IconButton(
                            tooltip: 'استخدم مكاني',
                            icon: const Icon(Icons.gps_fixed),
                            onPressed: _useMyLocation,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _SpotButton(
                          icon: Icons.location_on,
                          label: 'رايح فين (أو دوس على الخريطة)',
                          value: drop?.name ?? 'اختار وجهتك',
                          onTap: () async {
                            final s = await pickSpot(context, 'رايح فين؟',
                                _choices.where((c) => c.name != _pickup.name).toList());
                            if (s != null) setState(() => _dropoff = s);
                          },
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: Vehicle.values
                              .map((v) => Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 4),
                                      child: _VehicleCard(
                                        vehicle: v,
                                        price: drop == null ? null : priceOf(v),
                                        selected: _vehicle == v,
                                        onTap: () => setState(() => _vehicle = v),
                                      ),
                                    ),
                                  ))
                              .toList(),
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: drop == null || _busy ? null : () => _request(prices),
                          child: Text(drop == null
                              ? 'اختار وجهتك الأول'
                              : _busy
                                  ? 'جاري الطلب...'
                                  : 'اطلب ${_vehicle.label} · ${priceOf(_vehicle)} جنيه'),
                        ),
                        const SizedBox(height: 4),
                        Text('السعر ثابت ومعروف قبل ما تركب. الدفع كاش للسواق.',
                            textAlign: TextAlign.center, style: t.bodySmall),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _VehicleCard extends StatelessWidget {
  final Vehicle vehicle;
  final int? price;
  final bool selected;
  final VoidCallback onTap;
  const _VehicleCard(
      {required this.vehicle, this.price, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: selected ? s.primaryContainer : s.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? s.primary : Colors.transparent, width: 2),
        ),
        child: Row(children: [
          Icon(vehicle == Vehicle.car ? Icons.directions_car : Icons.two_wheeler),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(vehicle.label, style: const TextStyle(fontWeight: FontWeight.w600)),
              Text(price == null ? '—' : '$price جنيه'),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _SpotButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;
  final Widget? trailing;
  const _SpotButton(
      {required this.icon,
      required this.label,
      required this.value,
      required this.onTap,
      this.trailing});

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return Material(
      color: s.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(children: [
            Icon(icon, color: s.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: Theme.of(context).textTheme.labelSmall),
                Text(value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
              ]),
            ),
            trailing ?? const Icon(Icons.expand_more),
          ]),
        ),
      ),
    );
  }
}

/// قايمة بحث للأماكن: يكتب "مجاورة 7" أو "مستشفى" ويختار.
Future<Spot?> pickSpot(BuildContext context, String title, List<Spot> choices) {
  return showModalBottomSheet<Spot>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => _SpotPicker(title: title, choices: choices),
  );
}

class _SpotPicker extends StatefulWidget {
  final String title;
  final List<Spot> choices;
  const _SpotPicker({required this.title, required this.choices});
  @override
  State<_SpotPicker> createState() => _SpotPickerState();
}

class _SpotPickerState extends State<_SpotPicker> {
  String _q = '';

  String _norm(String s) {
    const ar = '٠١٢٣٤٥٦٧٨٩';
    for (var i = 0; i < 10; i++) {
      s = s.replaceAll(ar[i], '$i');
    }
    return s.replaceAll('أ', 'ا').replaceAll('إ', 'ا').replaceAll('ة', 'ه').trim();
  }

  @override
  Widget build(BuildContext context) {
    final q = _norm(_q);
    final list = widget.choices.where((c) => _norm(c.name).contains(q)).toList();
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.75,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(
            autofocus: true,
            decoration: InputDecoration(
                hintText: '${widget.title} اكتب مثلاً: مجاورة 7',
                prefixIcon: const Icon(Icons.search)),
            onChanged: (v) => setState(() => _q = v),
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? const Center(child: Text('مفيش مكان بالاسم ده'))
              : ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (c, i) => ListTile(
                    leading: const Icon(Icons.place_outlined),
                    title: Text(list[i].name),
                    subtitle: Text(list[i].zone.name),
                    onTap: () => Navigator.pop(context, list[i]),
                  ),
                ),
        ),
      ]),
    );
  }
}
