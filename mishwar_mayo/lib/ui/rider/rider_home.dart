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
                        Row(children: [
                          const Icon(Icons.my_location, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: DropdownButton<String>(
                              isExpanded: true,
                              value: _pickup.name,
                              items: {
                                _pickup.name,
                                ..._choices.map((s) => s.name),
                              }.map((n) => DropdownMenuItem(value: n, child: Text(n))).toList(),
                              onChanged: (n) {
                                final s = _choices.where((c) => c.name == n);
                                if (s.isNotEmpty) setState(() => _pickup = s.first);
                              },
                            ),
                          ),
                          IconButton(
                            tooltip: 'استخدم مكاني',
                            icon: const Icon(Icons.gps_fixed),
                            onPressed: _useMyLocation,
                          ),
                        ]),
                        Text('رايح فين؟ اختار، أو دوس على الخريطة', style: t.labelLarge),
                        const SizedBox(height: 6),
                        SizedBox(
                          height: 40,
                          child: ListView(
                            scrollDirection: Axis.horizontal,
                            children: _choices
                                .where((s) => s.name != _pickup.name)
                                .map((s) => Padding(
                                      padding: const EdgeInsetsDirectional.only(end: 6),
                                      child: ChoiceChip(
                                        label: Text(s.name),
                                        selected: drop?.name == s.name,
                                        onSelected: (_) => setState(() => _dropoff = s),
                                      ),
                                    ))
                                .toList(),
                          ),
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
