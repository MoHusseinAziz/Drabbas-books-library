import 'package:flutter_map/flutter_map.dart';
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

/// بيقرر الراكب يشوف إيه: رحلة شغالة، أو شاشة التقييم، أو التطبيق العادي.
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
        if (snap.connectionState == ConnectionState.waiting) return const LoadingScreen();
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
                return RideDoneScreen(ride: r, onClose: () => setState(() => _lastRideId = null));
              }
              if (r.status == RideStatus.cancelled) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) showMsg(context, 'الرحلة اتلغت');
                });
              }
              _lastRideId = null;
              return RiderShell(me: widget.me);
            },
          );
        }
        return RiderShell(me: widget.me);
      },
    );
  }
}

/// التطبيق بتبويباته: الرئيسية، رحلاتي، حسابي.
class RiderShell extends StatefulWidget {
  final AppUser me;
  const RiderShell({super.key, required this.me});
  @override
  State<RiderShell> createState() => _RiderShellState();
}

class _RiderShellState extends State<RiderShell> {
  int _tab = 0;
  Spot _pickup = Spot.fromPlace(places.first);
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    if (!Repo.instance.isDemo) _locate(silent: true);
  }

  Future<void> _locate({bool silent = false}) async {
    setState(() => _locating = true);
    final pos = await LocationService.current();
    if (!mounted) return;
    setState(() => _locating = false);
    if (pos == null) {
      if (!silent) showMsg(context, 'مقدرناش نحدد مكانك. اتأكد إن الموقع (GPS) شغال.');
      return;
    }
    if (!insideServiceArea(pos.latitude, pos.longitude)) {
      if (!silent) showMsg(context, 'انت بره منطقة الخدمة (15 مايو). اختار نقطة الركوب من القايمة.');
      return;
    }
    setState(() => _pickup = Spot('موقعي الحالي', pos.latitude, pos.longitude));
  }

  /// يفتح "خطة المشوار"، وبعدها شاشة اختيار الفئة والسعر.
  Future<void> _plan({Spot? to, Vehicle vehicle = Vehicle.economy, bool editPickup = false}) async {
    var pickup = _pickup;
    var dropoff = to;
    if (dropoff == null || editPickup) {
      final r = await Navigator.of(context).push<(Spot, Spot)>(MaterialPageRoute(
          builder: (_) => PlanTripScreen(me: widget.me, pickup: pickup, editPickup: editPickup)));
      if (r == null || !mounted) return;
      (pickup, dropoff) = r;
      setState(() => _pickup = pickup);
    }
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => ChooseRideScreen(me: widget.me, pickup: pickup, dropoff: dropoff!, vehicle: vehicle)));
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      _HomeTab(
        me: widget.me,
        pickup: _pickup,
        locating: _locating,
        onLocate: () => _locate(),
        onPlan: _plan,
      ),
      _ActivityTab(me: widget.me),
      RiderAccountScreen(me: widget.me),
    ];
    return Scaffold(
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'الرئيسية'),
          NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'رحلاتي'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'حسابي'),
        ],
      ),
    );
  }
}

// ======================= الرئيسية =======================
class _HomeTab extends StatelessWidget {
  final AppUser me;
  final Spot pickup;
  final bool locating;
  final VoidCallback onLocate;
  final Future<void> Function({Spot? to, Vehicle vehicle, bool editPickup}) onPlan;
  const _HomeTab(
      {required this.me, required this.pickup, required this.locating, required this.onLocate, required this.onPlan});

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final first = me.name.split(' ').first;
    return SafeArea(
      child: ListView(padding: const EdgeInsets.fromLTRB(18, 12, 18, 24), children: [
        Row(children: [
          Text('مشوار', style: displayStyle(context, size: 30).copyWith(color: s.primary)),
          const SizedBox(width: 6),
          const CircleAvatar(radius: 5, backgroundColor: qafLime),
          const Spacer(),
          Text('أهلاً $first', style: TextStyle(color: s.onSurfaceVariant, fontWeight: FontWeight.w600)),
        ]),
        const SizedBox(height: 18),
        // "رايح فين؟"
        Material(
          color: s.surface,
          borderRadius: BorderRadius.circular(999),
          elevation: 1,
          shadowColor: Colors.black12,
          child: InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: () => onPlan(),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 10, 10, 10),
              child: Row(children: [
                const Icon(Icons.search, size: 26),
                const SizedBox(width: 12),
                const Expanded(
                    child: Text('رايح فين؟', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700))),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  decoration: BoxDecoration(color: s.surfaceContainerHighest, borderRadius: BorderRadius.circular(999)),
                  child: const Row(children: [
                    Icon(Icons.schedule, size: 16),
                    SizedBox(width: 6),
                    Text('دلوقتي', style: TextStyle(fontWeight: FontWeight.w600)),
                  ]),
                ),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 8),
        // نقطة الركوب
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => onPlan(editPickup: true),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Row(children: [
              Icon(Icons.my_location, size: 18, color: s.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: 'هتركب من: ', style: TextStyle(color: s.onSurfaceVariant)),
                  TextSpan(text: pickup.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                ]), maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              locating
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'حدد مكاني',
                      onPressed: onLocate,
                      icon: const Icon(Icons.gps_fixed, size: 20)),
            ]),
          ),
        ),
        // البيت / الشغل / آخر الأماكن
        _SavedAndRecent(me: me, onPick: (s) => onPlan(to: s)),
        const SizedBox(height: 22),
        Text('اقتراحات', style: displayStyle(context, size: 20)),
        const SizedBox(height: 12),
        Row(children: [
          for (final v in Vehicle.values)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: _CategoryTile(vehicle: v, onTap: () => onPlan(vehicle: v)),
              ),
            ),
        ]),
        const SizedBox(height: 22),
        // إعلان الموتو
        Material(
          color: qafMidnight,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => onPlan(vehicle: Vehicle.moto),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(children: [
                const Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('الموتو أسرع في الزحمة',
                        style: TextStyle(color: qafLime, fontSize: 20, fontWeight: FontWeight.w800)),
                    SizedBox(height: 4),
                    Text('فرد واحد وبأرخص سعر ›', style: TextStyle(color: qafIvory)),
                  ]),
                ),
                vehicleArt('moto', width: 96),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: s.surface, borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            Icon(Icons.verified_user_outlined, color: s.primary),
            const SizedBox(width: 12),
            const Expanded(
              child: Text('كل السواقين متراجعين من الإدارة، ورحلتك تقدر تشاركها مع أهلك بلينك.',
                  style: TextStyle(fontSize: 13.5)),
            ),
          ]),
        ),
      ]),
    );
  }
}

class _SavedAndRecent extends StatelessWidget {
  final AppUser me;
  final void Function(Spot) onPick;
  const _SavedAndRecent({required this.me, required this.onPick});

  Future<void> _save(BuildContext context, String key) async {
    final r = await Navigator.of(context).push<(Spot, Spot)>(MaterialPageRoute(
        builder: (_) => PlanTripScreen(
            me: me, pickup: Spot.fromPlace(places.first), title: key == 'home' ? 'البيت فين؟' : 'الشغل فين؟')));
    if (r == null) return;
    await Repo.instance.savePlace(key, r.$2);
    if (context.mounted) showMsg(context, 'اتحفظ. المرة الجاية دوسة واحدة توصلك.');
  }

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    Widget row(IconData icon, String title, String sub, VoidCallback onTap) => ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          leading: CircleAvatar(
              backgroundColor: s.surfaceContainerHighest, child: Icon(icon, color: s.onSurface, size: 20)),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis),
          onTap: onTap,
        );
    return StreamBuilder<List<Ride>>(
      stream: Repo.instance.watchMyRides(),
      builder: (context, snap) {
        final seen = <String>{};
        final recent = <Spot>[];
        for (final r in snap.data ?? const <Ride>[]) {
          if (r.status == RideStatus.completed && seen.add(r.dropoff.name)) recent.add(r.dropoff);
          if (recent.length == 2) break;
        }
        return Column(children: [
          for (final key in const ['home', 'work'])
            row(
              key == 'home' ? Icons.home : Icons.work,
              key == 'home' ? 'البيت' : 'الشغل',
              me.saved[key]?.name ?? 'دوس علشان تحفظه',
              () => me.saved[key] != null ? onPick(me.saved[key]!) : _save(context, key),
            ),
          for (final p in recent) row(Icons.history, p.name, 'رحت هنا قبل كده', () => onPick(p)),
        ]);
      },
    );
  }
}

class _CategoryTile extends StatelessWidget {
  final Vehicle vehicle;
  final VoidCallback onTap;
  const _CategoryTile({required this.vehicle, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return Material(
      color: s.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
          child: Column(children: [
            SizedBox(height: 36, child: vehicleArt(vehicle.key, width: 64)),
            const SizedBox(height: 6),
            Text(vehicle.label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          ]),
        ),
      ),
    );
  }
}

// ======================= رحلاتي =======================
class _ActivityTab extends StatelessWidget {
  final AppUser me;
  const _ActivityTab({required this.me});
  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('رحلاتي')),
      body: StreamBuilder<List<Ride>>(
        stream: Repo.instance.watchMyRides(),
        builder: (context, snap) {
          final rides = snap.data ?? const <Ride>[];
          if (rides.isEmpty) {
            return Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                vehicleArt('economy', width: 140),
                const SizedBox(height: 12),
                const Text('لسه مفيش رحلات', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                Text('أول مشوار هيظهر هنا بإيصاله.', style: TextStyle(color: s.onSurfaceVariant)),
              ]),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: rides.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final r = rides[i];
              final done = r.status == RideStatus.completed;
              final d = r.createdAt;
              return Material(
                color: s.surface,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => showReceipt(context, r, me),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(children: [
                      Container(
                        width: 72,
                        height: 56,
                        decoration:
                            BoxDecoration(color: s.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)),
                        child: Center(child: vehicleArt(r.vehicle.key, width: 58)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(r.dropoff.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                          Text(d == null ? '' : '${d.day}/${d.month} · ${TimeOfDay.fromDateTime(d).format(context)}',
                              style: TextStyle(color: s.onSurfaceVariant, fontSize: 13)),
                          Text(done ? '${r.vehicle.label} · مع ${(r.driverName ?? '').split(' ').first}' : 'اتلغت',
                              style: TextStyle(color: done ? s.onSurfaceVariant : s.error, fontSize: 13)),
                        ]),
                      ),
                      Text(done ? '${r.price} ج' : '—', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    ]),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

// ======================= خطة المشوار (البحث) =======================
/// بيرجع (نقطة الركوب، الوجهة).
class PlanTripScreen extends StatefulWidget {
  final AppUser me;
  final Spot pickup;
  final bool editPickup;
  final String title;
  const PlanTripScreen(
      {super.key, required this.me, required this.pickup, this.editPickup = false, this.title = 'خطة مشوارك'});
  @override
  State<PlanTripScreen> createState() => _PlanTripScreenState();
}

class _PlanTripScreenState extends State<PlanTripScreen> {
  late Spot _pickup = widget.pickup;
  late bool _editingFrom = widget.editPickup;
  final _from = TextEditingController();
  final _to = TextEditingController();
  final _fromFocus = FocusNode();
  final _toFocus = FocusNode();
  String _q = '';

  @override
  void initState() {
    super.initState();
    _from.text = widget.editPickup ? '' : _pickup.name;
    WidgetsBinding.instance.addPostFrameCallback((_) => (_editingFrom ? _fromFocus : _toFocus).requestFocus());
    _fromFocus.addListener(() {
      if (_fromFocus.hasFocus) {
        setState(() {
        _editingFrom = true;
        _from.clear();
        _q = '';
      });
      }
    });
    _toFocus.addListener(() {
      if (_toFocus.hasFocus) {
        setState(() {
        _editingFrom = false;
        if (_from.text.isEmpty) _from.text = _pickup.name;
        _q = _to.text;
      });
      }
    });
  }

  String _norm(String s) {
    const ar = '٠١٢٣٤٥٦٧٨٩';
    for (var i = 0; i < 10; i++) {
      s = s.replaceAll(ar[i], '$i');
    }
    return s.replaceAll('أ', 'ا').replaceAll('إ', 'ا').replaceAll('ة', 'ه').replaceAll('ـ', '').trim();
  }

  void _choose(Spot s) {
    if (_editingFrom) {
      setState(() {
        _pickup = s;
        _from.text = s.name;
        _q = '';
      });
      _toFocus.requestFocus();
      return;
    }
    Navigator.of(context).pop((_pickup, s));
  }

  Future<void> _useGps() async {
    final pos = await LocationService.current();
    if (!mounted) return;
    if (pos == null || !insideServiceArea(pos.latitude, pos.longitude)) {
      showMsg(context, pos == null ? 'مقدرناش نحدد مكانك' : 'انت بره منطقة الخدمة (15 مايو)');
      return;
    }
    _choose(Spot('موقعي الحالي', pos.latitude, pos.longitude));
  }

  Future<void> _pickOnMap() async {
    final s = await Navigator.of(context).push<Spot>(MaterialPageRoute(
        builder: (_) => MapPickScreen(title: _editingFrom ? 'حدد مكان الركوب' : 'حدد وجهتك')));
    if (s != null) _choose(s);
  }

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final q = _norm(_q);
    bool match(Place p) => q.isEmpty || _norm(p.name).contains(q) || _norm(p.kind).contains(q);
    final groups = <(String, List<Place>)>[
      ('ميادين', places.where((p) => p.kind == 'ميدان' && match(p)).toList()),
      ('أحياء ومجاورات', places.where((p) => p.kind.startsWith('حي') && match(p)).toList()),
      ('خدمات', places.where((p) => const ['مستشفى', 'مصالح حكومية', 'سوق', 'سوبر ماركت'].contains(p.kind) && match(p)).toList()),
    ].where((g) => g.$2.isNotEmpty).toList();
    final saved = widget.me.saved.entries.where((e) => q.isEmpty || _norm(e.value.name).contains(q)).toList();

    IconData iconFor(String kind) => switch (kind) {
          'ميدان' => Icons.trip_origin,
          'مستشفى' => Icons.local_hospital,
          'سوق' || 'سوبر ماركت' => Icons.shopping_bag,
          'مصالح حكومية' => Icons.account_balance,
          _ => Icons.place,
        };
    Widget tile(IconData icon, String title, String sub, VoidCallback onTap, {Color? iconBg, Color? iconFg}) =>
        ListTile(
          leading: CircleAvatar(
              backgroundColor: iconBg ?? s.surfaceContainerHighest, child: Icon(icon, color: iconFg ?? s.onSurface, size: 20)),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(sub),
          onTap: onTap,
        );

    return Scaffold(
      backgroundColor: s.surface,
      appBar: AppBar(backgroundColor: s.surface, title: Text(widget.title)),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            decoration: BoxDecoration(
                border: Border.all(color: s.primary, width: 2), borderRadius: BorderRadius.circular(16)),
            child: Row(children: [
              Column(children: [
                Container(width: 9, height: 9, decoration: BoxDecoration(color: s.onSurface, shape: BoxShape.circle)),
                Container(width: 2, height: 34, color: s.onSurface),
                Container(width: 9, height: 9, color: s.onSurface),
              ]),
              const SizedBox(width: 12),
              Expanded(
                child: Column(children: [
                  TextField(
                    controller: _from,
                    focusNode: _fromFocus,
                    decoration: const InputDecoration(hintText: 'هتركب منين؟', isDense: true),
                    onChanged: (v) => setState(() => _q = v),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _to,
                    focusNode: _toFocus,
                    decoration: const InputDecoration(hintText: 'رايح فين؟', isDense: true),
                    onChanged: (v) => setState(() => _q = v),
                  ),
                ]),
              ),
            ]),
          ),
        ),
        Container(height: 6, color: s.surfaceContainerHighest),
        Expanded(
          child: ListView(children: [
            if (_editingFrom)
              tile(Icons.gps_fixed, 'موقعي الحالي', 'حدد مكاني بالـ GPS', _useGps, iconBg: qafLime, iconFg: qafMidnight),
            tile(Icons.pin_drop, 'اختار على الخريطة', 'حرّك الخريطة وحط الدبوس', _pickOnMap,
                iconBg: qafLime, iconFg: qafMidnight),
            for (final e in saved)
              tile(e.key == 'home' ? Icons.home : Icons.work, e.key == 'home' ? 'البيت' : 'الشغل', e.value.name,
                  () => _choose(e.value)),
            for (final g in groups) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
                child: Text(g.$1, style: TextStyle(color: s.onSurfaceVariant, fontWeight: FontWeight.w700, fontSize: 13)),
              ),
              for (final p in g.$2) tile(iconFor(p.kind), p.name, '${p.kind} · 15 مايو', () => _choose(Spot.fromPlace(p))),
            ],
            if (groups.isEmpty && saved.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text('مفيش مكان بالاسم ده. جرّب "اختار على الخريطة".',
                    textAlign: TextAlign.center, style: TextStyle(color: s.onSurfaceVariant)),
              ),
          ]),
        ),
      ]),
    );
  }
}

/// تحديد مكان بدبوس ثابت في نص الخريطة.
class MapPickScreen extends StatefulWidget {
  final String title;
  const MapPickScreen({super.key, required this.title});
  @override
  State<MapPickScreen> createState() => _MapPickScreenState();
}

class _MapPickScreenState extends State<MapPickScreen> {
  final _map = MapController();
  LatLng _center = const LatLng(cityLat, cityLng);

  @override
  Widget build(BuildContext context) {
    final inside = insideServiceArea(_center.latitude, _center.longitude);
    final near = nearestPlace(_center.latitude, _center.longitude);
    return Scaffold(
      body: Stack(children: [
        FlutterMap(
          mapController: _map,
          options: MapOptions(
            initialCenter: const LatLng(29.8319, 31.3650),
            initialZoom: 15,
            minZoom: 12,
            maxZoom: 18,
            onPositionChanged: (cam, _) => setState(() => _center = cam.center),
          ),
          children: [
            TileLayer(urlTemplate: MapTiles.url, userAgentPackageName: 'com.mishwarmayo.mishwar_mayo'),
            const RichAttributionWidget(attributions: [TextSourceAttribution('© OpenStreetMap contributors')]),
          ],
        ),
        // الدبوس في النص
        const IgnorePointer(
          child: Center(
            child: Padding(
              padding: EdgeInsets.only(bottom: 44),
              child: Icon(Icons.location_on, size: 52, color: qafMidnight),
            ),
          ),
        ),
        PositionedDirectional(
          top: MediaQuery.of(context).padding.top + 12,
          start: 12,
          child: MapButton(icon: Icons.arrow_forward, tooltip: 'رجوع', onTap: () => Navigator.pop(context)),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Material(
            elevation: 16,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(widget.title, style: displayStyle(context, size: 20)),
                  const SizedBox(height: 4),
                  Text(inside ? 'قريب من ${near.name}' : 'المكان ده بره منطقة الخدمة (15 مايو)',
                      style: TextStyle(color: inside ? null : Theme.of(context).colorScheme.error)),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: inside
                        ? () => Navigator.pop(
                            context, Spot('نقطة قريبة من ${near.name}', _center.latitude, _center.longitude))
                        : null,
                    child: const Text('تأكيد المكان'),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

// ======================= اختيار المشوار =======================
class ChooseRideScreen extends StatefulWidget {
  final AppUser me;
  final Spot pickup;
  final Spot dropoff;
  final Vehicle vehicle;
  const ChooseRideScreen(
      {super.key, required this.me, required this.pickup, required this.dropoff, this.vehicle = Vehicle.economy});
  @override
  State<ChooseRideScreen> createState() => _ChooseRideScreenState();
}

class _ChooseRideScreenState extends State<ChooseRideScreen> {
  RouteInfo? _route;
  late Vehicle _vehicle = widget.vehicle;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    Routing.route(LatLng(widget.pickup.lat, widget.pickup.lng), LatLng(widget.dropoff.lat, widget.dropoff.lng))
        .then((r) {
      if (mounted) setState(() => _route = r);
    });
  }

  Future<void> _request(PriceTable prices) async {
    final r = _route;
    if (r == null) return;
    setState(() => _busy = true);
    try {
      final price = prices.price(_vehicle, r.meters, r.seconds);
      await Repo.instance.requestRide(
        me: widget.me,
        vehicle: _vehicle,
        pickup: widget.pickup,
        dropoff: widget.dropoff,
        price: price,
        distanceM: r.meters,
        durationS: r.seconds,
        commission: prices.commission(price),
      );
      // الشاشة الرئيسية هتتحول لوحدها لمتابعة الرحلة.
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        showMsg(context, 'الطلب موصلش، اتأكد من النت وجرّب تاني');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final r = _route;
    return Scaffold(
      body: Stack(children: [
        Positioned.fill(
          child: CityMap(
            pickup: widget.pickup,
            dropoff: widget.dropoff,
            route: r?.points,
            padding: const EdgeInsets.fromLTRB(40, 90, 40, 460),
          ),
        ),
        PositionedDirectional(
          top: MediaQuery.of(context).padding.top + 12,
          start: 12,
          child: MapButton(icon: Icons.arrow_forward, tooltip: 'رجوع', onTap: () => Navigator.pop(context)),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: StreamBuilder<PriceTable>(
            stream: Repo.instance.watchPrices(),
            builder: (context, snap) {
              final prices = snap.data ?? const PriceTable();
              return Material(
                elevation: 16,
                shadowColor: Colors.black45,
                color: s.surface,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      const SheetHandle(),
                      Text('اختار مشوار', textAlign: TextAlign.center, style: displayStyle(context, size: 20)),
                      Text(
                        r == null
                            ? 'بنحسب أقصر طريق...'
                            : '${widget.pickup.name} ← ${widget.dropoff.name} · ${r.km} كم · ${r.minutes} دقيقة',
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: s.onSurfaceVariant, fontSize: 13),
                      ),
                      const SizedBox(height: 8),
                      if (r == null)
                        const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
                      else
                        for (final v in Vehicle.values)
                          _RideOption(
                            vehicle: v,
                            price: prices.price(v, r.meters, r.seconds),
                            minutes: r.minutes,
                            selected: _vehicle == v,
                            onTap: () => setState(() => _vehicle = v),
                          ),
                      const SizedBox(height: 6),
                      Row(children: [
                        Container(
                          width: 30,
                          height: 20,
                          decoration: BoxDecoration(color: qafGreen, borderRadius: BorderRadius.circular(4)),
                          child: const Icon(Icons.payments, size: 14, color: Colors.white),
                        ),
                        const SizedBox(width: 10),
                        const Text('كاش', style: TextStyle(fontWeight: FontWeight.w700)),
                        const Spacer(),
                        Text('سعر تقديري حسب المسافة والوقت', style: TextStyle(color: s.onSurfaceVariant, fontSize: 12)),
                      ]),
                      const SizedBox(height: 10),
                      FilledButton(
                        onPressed: r == null || _busy ? null : () => _request(prices),
                        child: Text(_busy ? 'جاري الطلب...' : 'اطلب مشوار ${_vehicle.label}'),
                      ),
                    ]),
                  ),
                ),
              );
            },
          ),
        ),
      ]),
    );
  }
}

class _RideOption extends StatelessWidget {
  final Vehicle vehicle;
  final int price;
  final int minutes;
  final bool selected;
  final VoidCallback onTap;
  const _RideOption(
      {required this.vehicle, required this.price, required this.minutes, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final pickupIn = vehicle == Vehicle.moto ? 2 : 4;
    final arrive = TimeOfDay.fromDateTime(DateTime.now().add(Duration(minutes: minutes + pickupIn)));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: selected ? qafLime.withValues(alpha: .18) : null,
            border: Border.all(color: selected ? s.primary : Colors.transparent, width: 2),
          ),
          child: Row(children: [
            SizedBox(width: 84, height: 46, child: vehicleArt(vehicle.key, width: 84)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Text(vehicle.label, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  const SizedBox(width: 6),
                  Icon(Icons.person, size: 14, color: s.onSurfaceVariant),
                  Text('${vehicle.seats}', style: TextStyle(fontSize: 13, color: s.onSurfaceVariant)),
                  if (vehicle == Vehicle.moto) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(color: qafLime, borderRadius: BorderRadius.circular(4)),
                      child: const Text('الأسرع',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: qafMidnight)),
                    ),
                  ],
                ]),
                Text('توصل ${arrive.format(context)} · ${vehicle.hint}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: s.onSurfaceVariant)),
              ]),
            ),
            Text('$price ج.م', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          ]),
        ),
      ),
    );
  }
}
