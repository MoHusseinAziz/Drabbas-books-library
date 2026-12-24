import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../core/models.dart';
import '../../core/pricing.dart';
import '../../core/zones.dart';
import '../../data/location.dart';
import '../../data/reminders.dart';
import '../../data/repo.dart';
import '../../data/routing.dart';
import '../common/brand.dart';
import '../common/city_map.dart';
import '../common/theme.dart';
import '../track/track_screen.dart' show kWebAppUrl, shareText;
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
                  if (mounted) showMsg(context, t('الرحلة اتلغت', 'The trip was cancelled'));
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
  StreamSubscription<PriceTable>? _pricesSub;
  StreamSubscription<List<Ride>>? _upcomingSub;
  Timer? _tick;
  List<Ride> _upcoming = const [];

  @override
  void initState() {
    super.initState();
    if (!Repo.instance.isDemo) _locate(silent: true);
    // نطاق الخدمة من إعدادات الإدارة
    _pricesSub = Repo.instance.watchPrices().listen((p) => serviceArea = p.area);
    _upcomingSub = Repo.instance.watchMyUpcoming().listen((l) {
      _upcoming = l;
      Reminders.sync(l, asDriver: false);
      _activateDue();
    });
    // كل دقيقة: الحجز اللي ميعاده قرّب ومحدش أكّده يتحول لطلب عادي
    _tick = Timer.periodic(const Duration(minutes: 1), (_) => _activateDue());
  }

  void _activateDue() {
    final now = DateTime.now();
    for (final r in _upcoming) {
      if (scheduledDue(r, now)) Repo.instance.activateScheduled(r).catchError((_) {});
    }
  }

  @override
  void dispose() {
    _pricesSub?.cancel();
    _upcomingSub?.cancel();
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _locate({bool silent = false}) async {
    setState(() => _locating = true);
    final pos = await LocationService.current();
    if (!mounted) return;
    setState(() => _locating = false);
    if (pos == null) {
      if (!silent) showMsg(context, t('مقدرناش نحدد مكانك. اتأكد إن الموقع (GPS) شغال.', "We couldn't find your location. Make sure GPS is on."));
      return;
    }
    if (!insideServiceArea(pos.latitude, pos.longitude)) {
      if (!silent) showMsg(context, t('انت بره منطقة الخدمة (15 مايو). اختار نقطة الركوب من القايمة.', 'You are outside the service area (15th of May). Pick your pickup from the list.'));
      return;
    }
    setState(() => _pickup = Spot(t('موقعي الحالي', 'My location'), pos.latitude, pos.longitude));
  }

  /// يفتح "خطة المشوار"، وبعدها شاشة اختيار الفئة والسعر.
  Future<void> _plan({Spot? to, Vehicle vehicle = Vehicle.economy, bool editPickup = false, DateTime? at}) async {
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
        builder: (_) =>
            ChooseRideScreen(me: widget.me, pickup: pickup, dropoff: dropoff!, vehicle: vehicle, scheduledAt: at)));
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
        destinations: [
          NavigationDestination(
              icon: const Icon(Icons.home_outlined), selectedIcon: const Icon(Icons.home), label: t('الرئيسية', 'Home')),
          NavigationDestination(
              icon: const Icon(Icons.receipt_long_outlined),
              selectedIcon: const Icon(Icons.receipt_long),
              label: t('رحلاتي', 'Trips')),
          NavigationDestination(
              icon: const Icon(Icons.person_outline), selectedIcon: const Icon(Icons.person), label: t('حسابي', 'Account')),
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
  final Future<void> Function({Spot? to, Vehicle vehicle, bool editPickup, DateTime? at}) onPlan;
  const _HomeTab(
      {required this.me, required this.pickup, required this.locating, required this.onLocate, required this.onPlan});

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return t('صباح الخير', 'Good morning');
    if (h < 18) return t('نهارك سعيد', 'Good afternoon');
    return t('مساء الخير', 'Good evening');
  }

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final first = me.name.split(' ').first;
    return ListView(padding: EdgeInsets.zero, children: [
      BrandHeader(
        overlap: 58,
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const BrandMark(size: 26),
            const Spacer(),
            InitialAvatar(me.name, radius: 19, onDark: true),
          ]),
          const SizedBox(height: 22),
          Text('${_greeting()}، $first'.replaceAll('،', isEnglish ? ',' : '،'),
              style: TextStyle(color: Colors.white.withValues(alpha: .72), fontSize: 15, fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          Text(t('رايح فين النهارده؟', 'Where are you heading?'),
              style: const TextStyle(color: Colors.white, fontSize: 27, fontWeight: FontWeight.w700, height: 1.25)),
          const SizedBox(height: 18),
          // كارت البحث راكب على حرف الهيدر
          _SearchCard(
            pickup: pickup,
            locating: locating,
            onLocate: onLocate,
            onSearch: () => onPlan(),
            onPickup: () => onPlan(editPickup: true),
            onLater: () async {
              final at = await pickScheduleTime(context);
              if (at != null) await onPlan(at: at);
            },
          ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 28),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (me.owedFee > 0) ...[
            _Banner(
              icon: Icons.info_outline,
              text: t('عليك ${me.owedFee} ج رسوم إلغاء، هتتضاف على مشوارك الجاي.',
                  'You owe EGP ${me.owedFee} in cancellation fees, added to your next trip.'),
            ),
            const SizedBox(height: 12),
          ],
          // الرحلات المحجوزة لمواعيد جاية
          _UpcomingList(),
          // البيت / الشغل / آخر الأماكن
          _SavedAndRecent(me: me, onPick: (s) => onPlan(to: s)),
          const SizedBox(height: 24),
          SectionTitle(t('اختار عربيتك', 'Choose your ride')),
          Row(children: [
            for (final v in Vehicle.values)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: _CategoryTile(vehicle: v, onTap: () => onPlan(vehicle: v)),
                ),
              ),
          ]),
          const SizedBox(height: 24),
          // إعلان الموتو
          ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: Material(
              color: qafMidnight,
              child: InkWell(
                onTap: () => onPlan(vehicle: Vehicle.moto),
                child: Stack(children: [
                  Positioned.fill(child: CustomPaint(painter: CityPatternPainter(rtl: !isEnglish))),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                            decoration:
                                BoxDecoration(color: qafLime, borderRadius: BorderRadius.circular(99)),
                            child: Text(t('الأرخص', 'Cheapest'),
                                style: const TextStyle(
                                    color: qafMidnight, fontSize: 12, fontWeight: FontWeight.w700)),
                          ),
                          const SizedBox(height: 8),
                          Text(t('الموتو أسرع في الزحمة', 'Moto is faster in traffic'),
                              style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text(t('فرد واحد، وبأقل سعر ›', 'One rider, lowest price ›'),
                              style: TextStyle(color: Colors.white.withValues(alpha: .75))),
                        ]),
                      ),
                      Container(
                        width: 104,
                        height: 104,
                        decoration: const BoxDecoration(color: qafIvory, shape: BoxShape.circle),
                        alignment: Alignment.center,
                        child: vehicleArt('moto', width: 84),
                      ),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 14),
          _InviteCard(me: me),
          const SizedBox(height: 14),
          SurfaceCard(
            child: Row(children: [
              const IconBadge(Icons.verified_user_outlined, color: qafGreen),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t('رحلة آمنة', 'Ride with peace of mind'),
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  Text(
                      t('كل السواقين متراجعين من الإدارة، وتقدر تشارك رحلتك مع أهلك بلينك.',
                          'Every driver is reviewed by our team, and you can share your trip with family by link.'),
                      style: TextStyle(fontSize: 13, color: s.onSurfaceVariant)),
                ]),
              ),
            ]),
          ),
        ]),
      ),
    ]);
  }
}

/// كارت "رايح فين؟" ومعاه نقطة الركوب والحجز لميعاد.
class _SearchCard extends StatelessWidget {
  final Spot pickup;
  final bool locating;
  final VoidCallback onLocate, onSearch, onPickup, onLater;
  const _SearchCard(
      {required this.pickup,
      required this.locating,
      required this.onLocate,
      required this.onSearch,
      required this.onPickup,
      required this.onLater});

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        boxShadow: [BoxShadow(color: qafMidnight.withValues(alpha: .18), blurRadius: 24, offset: const Offset(0, 10))],
      ),
      child: Material(
        color: s.surface,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          // نقطة الركوب
          InkWell(
            onTap: onPickup,
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 6, 6, 6),
              child: Row(children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                      shape: BoxShape.circle, border: Border.all(color: s.primary, width: 3.5)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t('هتركب من', 'Pickup'), style: TextStyle(color: s.onSurfaceVariant, fontSize: 12)),
                    Text(pickup.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                  ]),
                ),
                locating
                    ? const Padding(
                        padding: EdgeInsets.all(14),
                        child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)))
                    : IconButton(
                        tooltip: t('حدد مكاني', 'Locate me'),
                        onPressed: onLocate,
                        icon: Icon(Icons.gps_fixed, size: 20, color: s.primary)),
              ]),
            ),
          ),
          Divider(height: 1, indent: 16, endIndent: 16, color: s.surfaceContainerHighest),
          // رايح فين؟
          InkWell(
            onTap: onSearch,
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 10, 12),
              child: Row(children: [
                Container(width: 12, height: 12, color: s.primary),
                const SizedBox(width: 14),
                Expanded(
                    child: Text(t('رايح فين؟', 'Where to?'),
                        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700))),
                // حجز لميعاد بعدين
                Material(
                  color: s.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(999),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: onLater,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      child: Row(children: [
                        const Icon(Icons.schedule, size: 16),
                        const SizedBox(width: 6),
                        Text(t('احجز', 'Later'), style: const TextStyle(fontWeight: FontWeight.w600)),
                      ]),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ]),
      ),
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
            me: me,
            pickup: Spot.fromPlace(places.first),
            title: key == 'home' ? t('البيت فين؟', 'Where is home?') : t('الشغل فين؟', 'Where is work?'))));
    if (r == null) return;
    await Repo.instance.savePlace(key, r.$2);
    if (context.mounted) showMsg(context, t('اتحفظ. المرة الجاية دوسة واحدة توصلك.', 'Saved. Next time it is one tap away.'));
  }

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    Widget row(IconData icon, String title, String sub, VoidCallback onTap, {bool empty = false}) => MenuRow(
          icon: icon,
          title: title,
          subtitle: sub,
          color: empty ? s.onSurfaceVariant : null,
          trailing: empty ? Icon(Icons.add_circle_outline, color: s.tertiary) : null,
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
        return MenuGroup(children: [
          for (final key in const ['home', 'work'])
            row(
              key == 'home' ? Icons.home_rounded : Icons.work_rounded,
              key == 'home' ? t('البيت', 'Home') : t('الشغل', 'Work'),
              me.saved[key]?.name ?? t('دوس علشان تحفظه', 'Tap to save it'),
              () => me.saved[key] != null ? onPick(me.saved[key]!) : _save(context, key),
              empty: me.saved[key] == null,
            ),
          for (final p in recent) row(Icons.history_rounded, p.name, t('رحت هنا قبل كده', 'You went here before'), () => onPick(p)),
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
    return SurfaceCard(
      radius: 18,
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 10),
      child: Column(children: [
        SizedBox(height: 38, child: vehicleArt(vehicle.key, width: 66)),
        const SizedBox(height: 8),
        Text(vehicle.label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
      ]),
    );
  }
}

// ======================= رحلاتي =======================
class _ActivityTab extends StatelessWidget {
  final AppUser me;
  const _ActivityTab({required this.me});
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Ride>>(
      stream: Repo.instance.watchMyRides(),
      builder: (context, snap) {
        final rides = snap.data ?? const <Ride>[];
        final done = rides.where((r) => r.status == RideStatus.completed).toList();
        final spent = done.fold<int>(0, (a, r) => a + r.toPay);
        return Scaffold(
          body: CustomScrollView(slivers: [
            SliverToBoxAdapter(
              child: BrandHeader(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t('رحلاتي', 'Your trips'),
                      style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 14),
                  Row(children: [
                    Expanded(
                        child: StatTile(
                            dark: true,
                            icon: Icons.route_rounded,
                            value: '${done.length}',
                            label: t('رحلة خلصت', 'completed trips'))),
                    const SizedBox(width: 10),
                    Expanded(
                        child: StatTile(
                            dark: true,
                            icon: Icons.payments_outlined,
                            value: egp(spent),
                            label: t('دفعتهم كاش', 'paid in cash'))),
                  ]),
                ]),
              ),
            ),
            if (rides.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyState(
                  title: t('لسه مفيش رحلات', 'No trips yet'),
                  body: t('أول مشوار هيظهر هنا بإيصاله.', 'Your first trip will show here with its receipt.'),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                sliver: SliverList.separated(
                  itemCount: rides.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, i) => _TripCard(ride: rides[i], me: me),
                ),
              ),
          ]),
        );
      },
    );
  }
}

class _TripCard extends StatelessWidget {
  final Ride ride;
  final AppUser me;
  const _TripCard({required this.ride, required this.me});
  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final r = ride;
    final done = r.status == RideStatus.completed;
    final d = r.createdAt;
    return SurfaceCard(
      padding: const EdgeInsets.all(12),
      onTap: () => showReceipt(context, r, me),
      child: Row(children: [
        Container(
          width: 72,
          height: 60,
          decoration: BoxDecoration(color: s.surfaceContainerHighest, borderRadius: BorderRadius.circular(14)),
          child: Center(child: vehicleArt(r.vehicle.key, width: 58)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(r.dropoff.name,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5)),
            const SizedBox(height: 1),
            Text(d == null ? '' : '${fmtDay(d)} · ${fmtTime(d)}',
                style: TextStyle(color: s.onSurfaceVariant, fontSize: 12.5)),
            const SizedBox(height: 5),
            done
                ? Text('${r.vehicle.label} · ${t('مع', 'with')} ${(r.driverName ?? '').split(' ').first}',
                    style: TextStyle(color: s.onSurfaceVariant, fontSize: 12.5))
                : StatusPill(
                    r.cancelFee > 0
                        ? t('اتلغت · رسوم ${r.cancelFee} ج', 'Cancelled · EGP ${r.cancelFee} fee')
                        : t('اتلغت', 'Cancelled'),
                    color: s.error),
          ]),
        ),
        const SizedBox(width: 8),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(done ? egp(r.toPay) : '—', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 2),
          Icon(isEnglish ? Icons.chevron_right : Icons.chevron_left, size: 18, color: s.onSurfaceVariant),
        ]),
      ]),
    );
  }
}

// ======================= خطة المشوار (البحث) =======================
/// بيرجع (نقطة الركوب، الوجهة).
class PlanTripScreen extends StatefulWidget {
  final AppUser me;
  final Spot pickup;
  final bool editPickup;
  final String? title;
  const PlanTripScreen(
      {super.key, required this.me, required this.pickup, this.editPickup = false, this.title});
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
      showMsg(context,
          pos == null ? t('مقدرناش نحدد مكانك', "We couldn't find your location") : t('انت بره منطقة الخدمة (15 مايو)', 'You are outside the service area'));
      return;
    }
    _choose(Spot(t('موقعي الحالي', 'My location'), pos.latitude, pos.longitude));
  }

  Future<void> _pickOnMap() async {
    final s = await Navigator.of(context).push<Spot>(MaterialPageRoute(
        builder: (_) => MapPickScreen(title: _editingFrom ? t('حدد مكان الركوب', 'Set pickup point') : t('حدد وجهتك', 'Set destination'))));
    if (s != null) _choose(s);
  }

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final q = _norm(_q);
    bool match(Place p) => q.isEmpty || _norm(p.name).contains(q) || _norm(p.kind).contains(q);
    bool match2(Place p) => match(p) || _norm(p.nameAr).contains(q) || p.nameEn.toLowerCase().contains(q.toLowerCase());
    final groups = <(String, List<Place>)>[
      (t('ميادين', 'Squares'), places.where((p) => p.kindAr == 'ميدان' && match2(p)).toList()),
      (t('أحياء ومجاورات', 'Districts'), places.where((p) => p.kindAr.startsWith('حي') && match2(p)).toList()),
      (
        t('خدمات', 'Services'),
        places
            .where((p) => const ['مستشفى', 'مصالح حكومية', 'سوق', 'سوبر ماركت'].contains(p.kindAr) && match2(p))
            .toList()
      ),
    ].where((g) => g.$2.isNotEmpty).toList();
    final saved = widget.me.saved.entries.where((e) => q.isEmpty || _norm(e.value.name).contains(q)).toList();

    IconData iconFor(Place p) => switch (p.kindAr) {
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
      appBar: AppBar(backgroundColor: s.surface, title: Text(widget.title ?? t('خطة مشوارك', 'Plan your trip'))),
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
                    decoration: InputDecoration(hintText: t('هتركب منين؟', 'Pickup location'), isDense: true),
                    onChanged: (v) => setState(() => _q = v),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _to,
                    focusNode: _toFocus,
                    decoration: InputDecoration(hintText: t('رايح فين؟', 'Where to?'), isDense: true),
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
              tile(Icons.gps_fixed, t('موقعي الحالي', 'My location'), t('حدد مكاني بالـ GPS', 'Use GPS'), _useGps,
                  iconBg: qafLime, iconFg: qafMidnight),
            tile(Icons.pin_drop, t('اختار على الخريطة', 'Choose on map'), t('حرّك الخريطة وحط الدبوس', 'Move the map under the pin'), _pickOnMap,
                iconBg: qafLime, iconFg: qafMidnight),
            for (final e in saved)
              tile(e.key == 'home' ? Icons.home : Icons.work, e.key == 'home' ? t('البيت', 'Home') : t('الشغل', 'Work'), e.value.name,
                  () => _choose(e.value)),
            for (final g in groups) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
                child: Text(g.$1, style: TextStyle(color: s.onSurfaceVariant, fontWeight: FontWeight.w700, fontSize: 13)),
              ),
              for (final p in g.$2)
                tile(iconFor(p), p.name, '${p.kind} · ${t('15 مايو', '15th of May')}', () => _choose(Spot.fromPlace(p))),
            ],
            if (groups.isEmpty && saved.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(t('مفيش مكان بالاسم ده. جرّب "اختار على الخريطة".', 'No place with that name. Try "Choose on map".'),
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
          child: MapButton(icon: isEnglish ? Icons.arrow_back : Icons.arrow_forward, tooltip: t('رجوع', 'Back'), onTap: () => Navigator.pop(context)),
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
                  Text(inside ? t('قريب من ${near.name}', 'Near ${near.name}') : t('المكان ده بره منطقة الخدمة (15 مايو)', 'This spot is outside the service area'),
                      style: TextStyle(color: inside ? null : Theme.of(context).colorScheme.error)),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: inside
                        ? () => Navigator.pop(
                            context, Spot(t('نقطة قريبة من ${near.name}', 'Point near ${near.name}'), _center.latitude, _center.longitude))
                        : null,
                    child: Text(t('تأكيد المكان', 'Confirm location')),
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
  final DateTime? scheduledAt;
  const ChooseRideScreen(
      {super.key,
      required this.me,
      required this.pickup,
      required this.dropoff,
      this.vehicle = Vehicle.economy,
      this.scheduledAt});
  @override
  State<ChooseRideScreen> createState() => _ChooseRideScreenState();
}

class _ChooseRideScreenState extends State<ChooseRideScreen> {
  RouteInfo? _route;
  late Vehicle _vehicle = widget.vehicle;
  late DateTime? _at = widget.scheduledAt;
  bool _busy = false;

  /// الخصم المختار: كوبون كتبه الراكب، أو مكافأة دعوة.
  Coupon? _coupon;
  Promo? _referral;
  bool _useReferral = true;
  late final Stream<List<Referral>> _refs = Repo.instance.watchMyReferrals();

  @override
  void initState() {
    super.initState();
    Routing.route(LatLng(widget.pickup.lat, widget.pickup.lng), LatLng(widget.dropoff.lat, widget.dropoff.lng))
        .then((r) {
      if (mounted) setState(() => _route = r);
    });
  }

  int _discountFor(int price, PriceTable prices) {
    if (_coupon != null) return _coupon!.discountFor(price);
    if (_referral != null && _useReferral) return prices.referralDiscount > price ? price : prices.referralDiscount;
    return 0;
  }

  Promo? get _promo => _coupon != null
      ? Promo.coupon(_coupon!.code)
      : (_referral != null && _useReferral ? _referral : null);

  Future<void> _enterCoupon() async {
    final ctrl = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(t('كود خصم', 'Promo code')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(hintText: 'MAYO10'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(t('إلغاء', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: Text(t('تطبيق', 'Apply'))),
        ],
      ),
    );
    if (code == null || code.trim().isEmpty || !mounted) return;
    try {
      final res = await Repo.instance.checkCoupon(code);
      if (!mounted) return;
      final c = res.coupon;
      if (c == null) {
        showMsg(context, t('الكود ده مش موجود', 'That code does not exist'));
      } else if (res.usedByMe) {
        showMsg(context, t('استخدمت الكود ده قبل كده', 'You already used this code'));
      } else if (!c.usable) {
        showMsg(context, t('الكود ده خلص أو اتوقف', 'This code has expired or is no longer active'));
      } else {
        setState(() => _coupon = c);
        showMsg(context, t('تم تطبيق خصم ${c.label}', '${c.label} discount applied'));
      }
    } catch (_) {
      if (mounted) showMsg(context, t('مقدرناش نتأكد من الكود، جرّب تاني', 'Could not check the code, try again'));
    }
  }

  Future<void> _request(PriceTable prices) async {
    final r = _route;
    if (r == null) return;
    if (_at != null && _at!.isBefore(DateTime.now().add(const Duration(minutes: 20)))) {
      showMsg(context, t('ميعاد الحجز لازم يكون بعد 20 دقيقة على الأقل', 'Bookings must be at least 20 minutes ahead'));
      return;
    }
    setState(() => _busy = true);
    try {
      final price = prices.price(_vehicle, r.meters, r.seconds);
      await Repo.instance.requestRide(
        widget.me,
        RideRequest(
          vehicle: _vehicle,
          pickup: widget.pickup,
          dropoff: widget.dropoff,
          distanceM: r.meters,
          durationS: r.seconds,
          scheduledAt: _at,
          promo: _promo,
          discount: _discountFor(price, prices),
        ),
        prices,
      );
      if (!mounted) return;
      // الشاشة الرئيسية هتتحول لوحدها لمتابعة الرحلة.
      Navigator.of(context).popUntil((route) => route.isFirst);
      if (_at != null) {
        showMsg(context, t('اتحجز مشوارك ${fmtDayTime(_at!)}. هنبعتلك تذكير قبلها بنص ساعة.',
            'Trip booked for ${fmtDayTime(_at!)}. We will remind you 30 minutes before.'));
      }
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        showMsg(context, t('الطلب موصلش، اتأكد من النت وجرّب تاني', 'Request failed. Check your connection and try again'));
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
            padding: const EdgeInsets.fromLTRB(40, 90, 40, 520),
          ),
        ),
        PositionedDirectional(
          top: MediaQuery.of(context).padding.top + 12,
          start: 12,
          child: MapButton(
              icon: isEnglish ? Icons.arrow_back : Icons.arrow_forward,
              tooltip: t('رجوع', 'Back'),
              onTap: () => Navigator.pop(context)),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: StreamBuilder<List<Referral>>(
            stream: _refs,
            builder: (context, refSnap) {
              _referral = referralRewardFor(widget.me.uid, refSnap.data ?? const []);
              return StreamBuilder<PriceTable>(
                stream: Repo.instance.watchPrices(),
                builder: (context, snap) {
                  final prices = snap.data ?? const PriceTable();
                  final price = r == null ? 0 : prices.price(_vehicle, r.meters, r.seconds);
                  final discount = _discountFor(price, prices);
                  final total = price - discount + widget.me.owedFee;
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
                          Text(_at == null ? t('اختار مشوار', 'Choose a ride') : t('احجز مشوار', 'Book a ride'),
                              textAlign: TextAlign.center, style: displayStyle(context, size: 20)),
                          Text(
                            r == null
                                ? t('بنحسب أقصر طريق...', 'Finding the shortest route...')
                                : '${widget.pickup.name} ← ${widget.dropoff.name} · ${r.km} ${t('كم', 'km')} · ${r.minutes} ${t('دقيقة', 'min')}',
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: s.onSurfaceVariant, fontSize: 13),
                          ),
                          const SizedBox(height: 6),
                          // دلوقتي ولا بعدين
                          Center(
                            child: ActionChip(
                              avatar: Icon(_at == null ? Icons.flash_on : Icons.event, size: 18),
                              label: Text(_at == null
                                  ? t('دلوقتي · دوس علشان تحجز لميعاد', 'Now · tap to book for later')
                                  : t('ميعاد: ${fmtDayTime(_at!)} · تغيير', 'At ${fmtDayTime(_at!)} · change')),
                              onPressed: () async {
                                final at = await pickScheduleTime(context, initial: _at);
                                if (mounted) setState(() => _at = at);
                              },
                            ),
                          ),
                          const SizedBox(height: 4),
                          if (r == null)
                            const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
                          else
                            for (final v in Vehicle.values)
                              Builder(builder: (context) {
                                final p = prices.price(v, r.meters, r.seconds);
                                return _RideOption(
                                  vehicle: v,
                                  price: p - _discountFor(p, prices),
                                  oldPrice: p,
                                  at: _at,
                                  minutes: r.minutes,
                                  selected: _vehicle == v,
                                  onTap: () => setState(() => _vehicle = v),
                                );
                              }),
                          const Divider(height: 14),
                          // طريقة الدفع والخصم
                          Row(children: [
                            Container(
                              width: 30,
                              height: 20,
                              decoration: BoxDecoration(color: qafGreen, borderRadius: BorderRadius.circular(4)),
                              child: const Icon(Icons.payments, size: 14, color: Colors.white),
                            ),
                            const SizedBox(width: 10),
                            Text(t('كاش', 'Cash'), style: const TextStyle(fontWeight: FontWeight.w700)),
                            const Spacer(),
                            if (_coupon != null)
                              InputChip(
                                avatar: const Icon(Icons.local_offer, size: 16),
                                label: Text('${_coupon!.code} −${egp(discount)}'),
                                onDeleted: () => setState(() => _coupon = null),
                              )
                            else if (_referral != null)
                              FilterChip(
                                avatar: const Icon(Icons.card_giftcard, size: 16),
                                label: Text(t('خصم الدعوة −${egp(prices.referralDiscount)}',
                                    'Invite reward −${egp(prices.referralDiscount)}')),
                                selected: _useReferral,
                                onSelected: (v) => setState(() => _useReferral = v),
                              )
                            else
                              TextButton.icon(
                                onPressed: _enterCoupon,
                                icon: const Icon(Icons.local_offer_outlined, size: 18),
                                label: Text(t('عندك كود خصم؟', 'Promo code?')),
                              ),
                          ]),
                          if (_coupon == null && _referral != null)
                            Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: TextButton(
                                  onPressed: _enterCoupon, child: Text(t('استخدم كود تاني', 'Use a different code'))),
                            ),
                          if (widget.me.owedFee > 0)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                t('+ ${widget.me.owedFee} ج رسوم إلغاء قديمة · الإجمالي ${egp(total)}',
                                    '+ EGP ${widget.me.owedFee} past cancellation fee · total ${egp(total)}'),
                                style: TextStyle(color: s.onSurfaceVariant, fontSize: 12.5),
                              ),
                            ),
                          Text(
                            t('سعر تقديري. النهائي حسب المسافة والوقت الفعليين، ومايزيدش عن مرة ونص.',
                                'Estimated. The final fare follows the actual distance and time, at most 1.5×.'),
                            style: TextStyle(color: s.onSurfaceVariant, fontSize: 11.5),
                          ),
                          const SizedBox(height: 10),
                          FilledButton(
                            onPressed: r == null || _busy ? null : () => _request(prices),
                            child: Text(_busy
                                ? t('جاري الطلب...', 'Requesting...')
                                : _at == null
                                    ? t('اطلب مشوار ${_vehicle.label}', 'Request ${_vehicle.label}')
                                    : t('احجز ${_vehicle.label} ${fmtDayTime(_at!)}',
                                        'Book ${_vehicle.label} for ${fmtDayTime(_at!)}')),
                          ),
                        ]),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ]),
    );
  }
}

/// يختار يوم وساعة للحجز (من بعد 20 دقيقة لحد أسبوع).
Future<DateTime?> pickScheduleTime(BuildContext context, {DateTime? initial}) async {
  final now = DateTime.now();
  final min = now.add(const Duration(minutes: 20));
  final day = await showDatePicker(
    context: context,
    initialDate: initial ?? min,
    firstDate: DateTime(now.year, now.month, now.day),
    lastDate: now.add(const Duration(days: 7)),
    helpText: t('يوم المشوار', 'Trip day'),
  );
  if (day == null || !context.mounted) return null;
  final base = initial ?? min.add(const Duration(minutes: 10));
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: base.hour, minute: (base.minute ~/ 5) * 5),
    helpText: t('ساعة المشوار', 'Trip time'),
  );
  if (time == null || !context.mounted) return null;
  final at = DateTime(day.year, day.month, day.day, time.hour, time.minute);
  if (at.isBefore(min)) {
    showMsg(context, t('اختار ميعاد بعد 20 دقيقة على الأقل', 'Pick a time at least 20 minutes from now'));
    return null;
  }
  return at;
}

/// شريط معلومة صغير.
class _Banner extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Banner({required this.icon, required this.text});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: qafLime.withValues(alpha: .22),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: qafLime.withValues(alpha: .6))),
        child: Row(children: [
          Icon(icon, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13.5))),
        ]),
      );
}

/// الرحلات المحجوزة للراكب.
class _UpcomingList extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return StreamBuilder<List<Ride>>(
      stream: Repo.instance.watchMyUpcoming(),
      builder: (context, snap) {
        final list = snap.data ?? const <Ride>[];
        if (list.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SectionTitle(t('مشاويرك المحجوزة', 'Your booked trips')),
            for (final r in list)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: SurfaceCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: r.status == RideStatus.booked ? qafLime : s.surfaceContainerHighest,
                    child: Icon(r.status == RideStatus.booked ? Icons.event_available : Icons.event,
                        color: qafMidnight),
                  ),
                  title: Text(fmtDayTime(r.scheduledAt ?? DateTime.now()),
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text(
                    '${r.dropoff.name} · ${r.vehicle.label} · ${egp(r.price - r.discount + r.feeCarried)}\n'
                    '${r.status == RideStatus.booked ? t('${(r.driverName ?? '').split(' ').first} أكّد الحجز', '${(r.driverName ?? '').split(' ').first} confirmed') : t('مستني سواق يأكّد', 'Waiting for a driver to confirm')}',
                  ),
                  isThreeLine: true,
                  trailing: IconButton(
                    tooltip: t('إلغاء الحجز', 'Cancel booking'),
                    icon: const Icon(Icons.close),
                    onPressed: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (c) => AlertDialog(
                          title: Text(t('تلغي الحجز؟', 'Cancel this booking?')),
                          content: Text(t('الإلغاء قبل الميعاد ببلاش.', 'Cancelling before the trip is free.')),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('لأ', 'No'))),
                            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(t('ألغي', 'Cancel it'))),
                          ],
                        ),
                      );
                      if (ok == true) await Repo.instance.cancelRide(r, by: Actor.rider);
                    },
                  ),
                ),
              ),
              ),
          ]),
        );
      },
    );
  }
}

/// ادعي صاحبك: كود الدعوة ومكافآتك.
class _InviteCard extends StatelessWidget {
  final AppUser me;
  const _InviteCard({required this.me});

  Future<void> _share(BuildContext context, int discount) async {
    try {
      final code = await Repo.instance.ensureInviteCode(me);
      if (!context.mounted) return;
      final text = t(
          'جرّب مشوار مايو للتوصيل جوه 15 مايو. سجّل بكود الدعوة $code وخد خصم $discount ج على أول مشوار:\n$kWebAppUrl',
          'Try Mishwar Mayo for rides in 15th of May City. Sign up with invite code $code and get EGP $discount off:\n$kWebAppUrl');
      await shareText(context, text);
    } catch (_) {
      if (context.mounted) showMsg(context, t('حصلت مشكلة، جرّب تاني', 'Something went wrong, try again'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<PriceTable>(
      stream: Repo.instance.watchPrices(),
      builder: (context, snap) {
        final d = (snap.data ?? const PriceTable()).referralDiscount;
        return Material(
          color: qafLime,
          borderRadius: BorderRadius.circular(22),
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: () => _share(context, d),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                const IconBadge(Icons.card_giftcard_rounded, color: qafLime, background: qafMidnight, size: 48),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t('ادعي صاحبك وخدوا خصم', 'Invite a friend, both save'),
                        style: const TextStyle(color: qafMidnight, fontSize: 17, fontWeight: FontWeight.w800)),
                    Text(
                        t('$d ج خصم ليك و$d ج ليه${me.inviteCode == null ? '' : ' · كودك ${me.inviteCode}'}',
                            'EGP $d off for each of you${me.inviteCode == null ? '' : ' · your code ${me.inviteCode}'}'),
                        style: const TextStyle(color: qafMidnight)),
                  ]),
                ),
                const Icon(Icons.ios_share_rounded, color: qafMidnight),
              ]),
            ),
          ),
        );
      },
    );
  }
}

class _RideOption extends StatelessWidget {
  final Vehicle vehicle;
  final int price;
  final int minutes;
  final int? oldPrice;
  final DateTime? at;
  final bool selected;
  final VoidCallback onTap;
  const _RideOption(
      {required this.vehicle,
      required this.price,
      this.oldPrice,
      this.at,
      required this.minutes,
      required this.selected,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final pickupIn = vehicle == Vehicle.moto ? 2 : 4;
    final arrive = (at ?? DateTime.now()).add(Duration(minutes: minutes + (at == null ? pickupIn : 0)));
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
                      child: Text(t('الأسرع', 'Fastest'),
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: qafMidnight)),
                    ),
                  ],
                ]),
                Text('${t('توصل', 'Arrive')} ${fmtTime(arrive)} · ${vehicle.hint}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: s.onSurfaceVariant)),
              ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(egp(price), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              if (oldPrice != null && oldPrice != price)
                Text(egp(oldPrice!),
                    style: TextStyle(
                        fontSize: 12, color: s.onSurfaceVariant, decoration: TextDecoration.lineThrough)),
            ]),
          ]),
        ),
      ),
    );
  }
}
