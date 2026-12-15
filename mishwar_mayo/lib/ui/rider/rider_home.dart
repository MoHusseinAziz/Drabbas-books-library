import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/pricing.dart';
import '../../core/zones.dart';
import '../../data/location.dart';
import '../../data/repo.dart';
import '../../data/routing.dart';
import '../common/city_map.dart';
import '../common/theme.dart';
import 'ride_tracking.dart';
import 'rider_account.dart';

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

/// شاشة الطلب: خريطة بكامل الشاشة، ودرج تحت فيه "رايح فين؟" وبعدين
/// اختيار نوع المشوار بالسعر الحقيقي حسب المسافة على الطريق.
class RequestRideScreen extends StatefulWidget {
  final AppUser me;
  const RequestRideScreen({super.key, required this.me});
  @override
  State<RequestRideScreen> createState() => _RequestRideScreenState();
}

class _RequestRideScreenState extends State<RequestRideScreen> {
  Spot _pickup = Spot.fromPlace(places.first);
  Spot? _dropoff;
  RouteInfo? _route;
  bool _routing = false;
  Vehicle _vehicle = Vehicle.economy;
  bool _busy = false;

  List<Spot> get _choices => places.map(Spot.fromPlace).toList();

  @override
  void initState() {
    super.initState();
    if (!Repo.instance.isDemo) _useMyLocation(silent: true);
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
    _setPickup(Spot('موقعي الحالي', pos.latitude, pos.longitude));
  }

  void _setPickup(Spot s) {
    setState(() => _pickup = s);
    if (_dropoff != null) _computeRoute();
  }

  void _setDropoff(Spot s) {
    setState(() => _dropoff = s);
    _computeRoute();
  }

  Future<void> _computeRoute() async {
    final d = _dropoff;
    if (d == null) return;
    setState(() {
      _routing = true;
      _route = null;
    });
    final r = await Routing.route(LatLng(_pickup.lat, _pickup.lng), LatLng(d.lat, d.lng));
    if (!mounted || _dropoff != d) return;
    setState(() {
      _route = r;
      _routing = false;
    });
  }

  void _tapMap(LatLng p) {
    if (!insideServiceArea(p.latitude, p.longitude)) {
      showMsg(context, 'المكان ده بره منطقة الخدمة');
      return;
    }
    final near = nearestPlace(p.latitude, p.longitude);
    _setDropoff(Spot('نقطة قريبة من ${near.name}', p.latitude, p.longitude));
  }

  Future<void> _request(PriceTable prices) async {
    final drop = _dropoff, r = _route;
    if (drop == null || r == null) return;
    setState(() => _busy = true);
    try {
      await Repo.instance.requestRide(
        me: widget.me,
        vehicle: _vehicle,
        pickup: _pickup,
        dropoff: drop,
        price: prices.price(_vehicle, r.meters, r.seconds),
        distanceM: r.meters,
        durationS: r.seconds,
        commission: prices.commission(prices.price(_vehicle, r.meters, r.seconds)),
      );
    } catch (_) {
      if (mounted) showMsg(context, 'الطلب موصلش، اتأكد من النت وجرّب تاني');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(children: [
        Positioned.fill(
          child: CityMap(
            pickup: _pickup,
            dropoff: _dropoff,
            route: _route?.points,
            onTap: _tapMap,
          ),
        ),
        PositionedDirectional(
          top: MediaQuery.of(context).padding.top + 12,
          start: 12,
          child: _RoundButton(
            icon: _dropoff == null ? Icons.menu : Icons.arrow_forward,
            tooltip: _dropoff == null ? 'حسابي' : 'رجوع',
            onTap: () {
              if (_dropoff == null) {
                Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => RiderAccountScreen(me: widget.me)));
              } else {
                setState(() {
                  _dropoff = null;
                  _route = null;
                });
              }
            },
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: StreamBuilder<PriceTable>(
            stream: Repo.instance.watchPrices(),
            builder: (context, snap) => _sheet(snap.data ?? const PriceTable()),
          ),
        ),
      ]),
    );
  }

  Widget _sheet(PriceTable prices) {
    final t = Theme.of(context).textTheme;
    final drop = _dropoff;
    final r = _route;
    return Material(
      color: Theme.of(context).colorScheme.surface,
      elevation: 12,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _Handle(),
              if (drop == null) ...[
                _WhereToBar(
                  onTap: () async {
                    final s = await pickSpot(context, 'رايح فين؟', _choices);
                    if (s != null) _setDropoff(s);
                  },
                ),
                const SizedBox(height: 4),
                _PlaceRow(
                  icon: Icons.my_location,
                  title: _pickup.name,
                  subtitle: 'هتركب من هنا · دوس للتغيير',
                  trailing: IconButton(
                    tooltip: 'استخدم مكاني',
                    icon: const Icon(Icons.gps_fixed),
                    onPressed: _useMyLocation,
                  ),
                  onTap: () async {
                    final s = await pickSpot(context, 'هتركب منين؟', _choices);
                    if (s != null) _setPickup(s);
                  },
                ),
                for (final key in const ['home', 'work'])
                  _PlaceRow(
                    icon: key == 'home' ? Icons.home : Icons.work,
                    title: key == 'home' ? 'البيت' : 'الشغل',
                    subtitle: widget.me.saved[key]?.name ?? 'دوس علشان تحفظه',
                    onTap: () async {
                      final saved = widget.me.saved[key];
                      if (saved != null) {
                        _setDropoff(saved);
                        return;
                      }
                      final s = await pickSpot(
                          context, key == 'home' ? 'البيت فين؟' : 'الشغل فين؟', _choices);
                      if (s == null) return;
                      await Repo.instance.savePlace(key, s);
                      if (mounted) showMsg(context, 'اتحفظ. المرة الجاية دوسة واحدة توصلك.');
                    },
                  ),
              ] else if (r == null || _routing) ...[
                const SizedBox(height: 16),
                const LinearProgressIndicator(),
                const SizedBox(height: 12),
                Text('بنحسب أقصر طريق...', textAlign: TextAlign.center, style: t.bodyMedium),
                const SizedBox(height: 16),
              ] else ...[
                Text('اختار مشوار', textAlign: TextAlign.center, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                Text(
                  '${r.km} كم · حوالي ${r.minutes} دقيقة${r.estimated ? ' (تقديري)' : ''}',
                  textAlign: TextAlign.center,
                  style: t.bodySmall,
                ),
                const SizedBox(height: 8),
                for (final v in Vehicle.values)
                  _VehicleOption(
                    vehicle: v,
                    price: prices.price(v, r.meters, r.seconds),
                    eta: r.minutes,
                    selected: _vehicle == v,
                    onTap: () => setState(() => _vehicle = v),
                  ),
                const SizedBox(height: 4),
                Row(children: [
                  Container(
                    width: 30,
                    height: 20,
                    decoration: BoxDecoration(color: qafGreen, borderRadius: BorderRadius.circular(4)),
                    child: const Icon(Icons.payments, size: 14, color: Colors.white),
                  ),
                  const SizedBox(width: 10),
                  const Text('كاش', style: TextStyle(fontWeight: FontWeight.w600)),
                  const Spacer(),
                  Text('سعر تقديري حسب المسافة والوقت', style: t.bodySmall),
                ]),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _busy ? null : () => _request(prices),
                  child: Text(_busy ? 'جاري الطلب...' : 'اطلب مشوار ${_vehicle.label}'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Handle extends StatelessWidget {
  const _Handle();
  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          width: 36,
          height: 4,
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      );
}

class _RoundButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  const _RoundButton({required this.icon, required this.tooltip, required this.onTap});
  @override
  Widget build(BuildContext context) => Material(
        color: Theme.of(context).colorScheme.surface,
        shape: const CircleBorder(),
        elevation: 4,
        child: IconButton(tooltip: tooltip, icon: Icon(icon), onPressed: onTap),
      );
}

class _WhereToBar extends StatelessWidget {
  final VoidCallback onTap;
  const _WhereToBar({required this.onTap});
  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return Material(
      color: s.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(18, 8, 8, 8),
          child: Row(children: [
            const Icon(Icons.search, size: 24),
            const SizedBox(width: 12),
            const Expanded(
              child: Text('رايح فين؟', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w600)),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(color: s.surface, borderRadius: BorderRadius.circular(999)),
              child: const Row(children: [
                Icon(Icons.schedule, size: 16),
                SizedBox(width: 6),
                Text('دلوقتي', style: TextStyle(fontWeight: FontWeight.w600)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _PlaceRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Widget? trailing;
  const _PlaceRow(
      {required this.icon, required this.title, required this.subtitle, required this.onTap, this.trailing});
  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: CircleAvatar(
          backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
          child: Icon(icon, color: Theme.of(context).colorScheme.primary, size: 20),
        ),
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(subtitle),
        trailing: trailing,
        onTap: onTap,
      );
}

class _VehicleOption extends StatelessWidget {
  final Vehicle vehicle;
  final int price;
  final int eta;
  final bool selected;
  final VoidCallback onTap;
  const _VehicleOption(
      {required this.vehicle, required this.price, required this.eta, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final car = vehicle.isCar;
    final arrive = TimeOfDay.fromDateTime(DateTime.now().add(Duration(minutes: eta + (car ? 4 : 2))));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: selected ? qafLime.withValues(alpha: .16) : null,
            border: Border.all(color: selected ? s.primary : Colors.transparent, width: 2),
          ),
          child: Row(children: [
            Container(
              width: 64,
              height: 44,
              decoration: BoxDecoration(color: s.surfaceContainerHighest, borderRadius: BorderRadius.circular(10)),
              child: Icon(switch (vehicle) {
                Vehicle.economy => Icons.directions_car_filled,
                Vehicle.comfort => Icons.local_taxi,
                Vehicle.family => Icons.airport_shuttle,
                Vehicle.moto => Icons.two_wheeler,
              }, size: 30, color: qafMidnight),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Text('مشوار ${vehicle.label}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                  const SizedBox(width: 6),
                  const Icon(Icons.person, size: 14),
                  Text('${vehicle.seats}', style: const TextStyle(fontSize: 13)),
                ]),
                Text('${vehicle.hint} · توصل ${arrive.format(context)}',
                    style: Theme.of(context).textTheme.bodySmall),
                if (!car)
                  Container(
                    margin: const EdgeInsets.only(top: 2),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: BoxDecoration(color: qafLime, borderRadius: BorderRadius.circular(4)),
                    child: const Text('أسرع وأرخص',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: qafMidnight)),
                  ),
              ]),
            ),
            Text('$price ج.م', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          ]),
        ),
      ),
    );
  }
}

/// قايمة بحث للأماكن: يكتب اسم المكان أو "ميدان" أو "مجاورة" ويختار.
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
            decoration: InputDecoration(hintText: widget.title, prefixIcon: const Icon(Icons.search)),
            onChanged: (v) => setState(() => _q = v),
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? const Center(child: Text('مفيش مكان بالاسم ده. جرّب تدوس على الخريطة.'))
              : ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (c, i) {
                    final place = places.firstWhere((p) => p.name == list[i].name);
                    return ListTile(
                      leading: Icon(switch (place.kind) {
                        'ميدان' => Icons.trip_origin,
                        'مستشفى' => Icons.local_hospital,
                        'سوق' || 'سوبر ماركت' => Icons.shopping_bag,
                        'مصالح حكومية' => Icons.account_balance,
                        _ => Icons.place,
                      }),
                      title: Text(list[i].name),
                      subtitle: Text('${place.kind} · 15 مايو'),
                      onTap: () => Navigator.pop(context, list[i]),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}
