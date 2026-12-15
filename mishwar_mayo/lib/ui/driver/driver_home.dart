import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/pricing.dart';
import '../../core/zones.dart';
import '../../data/location.dart';
import '../../data/repo.dart';
import '../../data/routing.dart';
import '../common/chat_screen.dart';
import '../common/city_map.dart';
import '../common/theme.dart';
import '../rider/ride_tracking.dart' show vehicleIcon;

class DriverHome extends StatelessWidget {
  final AppUser me;
  const DriverHome({super.key, required this.me});

  @override
  Widget build(BuildContext context) {
    switch (me.driverStatus) {
      case DriverStatus.pending:
      case null:
        return MessageScreen(
          icon: Icons.hourglass_top,
          title: 'طلبك بيتراجع',
          body:
              'الإدارة هتتواصل معاك على ${me.phone} علشان تشوف البطاقة والرخصة. '
              'أول ما يوافقوا، الشاشة دي هتتغير لوحدها.',
          action: TextButton(
            onPressed: () => Repo.instance.signOut(),
            child: const Text('خروج'),
          ),
        );
      case DriverStatus.blocked:
        return MessageScreen(
          icon: Icons.block,
          title: 'حسابك موقوف',
          body: 'تواصل مع الإدارة لو فيه سوء فهم.',
          action: TextButton(
            onPressed: () => Repo.instance.signOut(),
            child: const Text('خروج'),
          ),
        );
      case DriverStatus.approved:
        return StreamBuilder<Ride?>(
          stream: Repo.instance.watchMyActiveRideAsDriver(),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const LoadingScreen();
            }
            final ride = snap.data;
            if (ride != null) return DriverRideScreen(ride: ride);
            return _DriverDashboard(me: me);
          },
        );
    }
  }
}

// ======================= الشاشة الرئيسية للسواق =======================
class _DriverDashboard extends StatefulWidget {
  final AppUser me;
  const _DriverDashboard({required this.me});
  @override
  State<_DriverDashboard> createState() => _DriverDashboardState();
}

class _DriverDashboardState extends State<_DriverDashboard> {
  Position? _pos;
  String? _accepting;

  /// الطلبات اللي السواق رفضها أو عدّى وقتها (بتختفي من عنده بس).
  final Set<String> _skipped = {};

  @override
  void initState() {
    super.initState();
    if (Repo.instance.isDemo) return;
    LocationService.current().then((p) {
      if (mounted) setState(() => _pos = p);
    });
  }

  double? _distanceTo(Ride r) => _pos == null
      ? null
      : distanceMeters(
          _pos!.latitude,
          _pos!.longitude,
          r.pickup.lat,
          r.pickup.lng,
        );

  Future<void> _accept(Ride r) async {
    setState(() => _accepting = r.id);
    try {
      final ok = await Repo.instance.acceptRide(r.id, widget.me);
      if (!ok && mounted) {
        showMsg(context, 'سواق تاني سبقك للطلب ده');
        setState(() => _skipped.add(r.id));
      }
    } catch (_) {
      if (mounted) showMsg(context, 'محصلش قبول، جرّب تاني');
    } finally {
      if (mounted) setState(() => _accepting = null);
    }
  }

  Future<void> _logout() async {
    await Repo.instance.setOnline(false);
    await Repo.instance.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final me = widget.me;
    final s = Theme.of(context).colorScheme;
    return LedgerBuilder(
      driverUid: me.uid,
      builder: (context, prices, ledger, rides) {
        final blocked = ledger.blocked(prices.debtLimit);
        if (blocked && me.online) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => Repo.instance.setOnline(false),
          );
        }
        final online = me.online && !blocked;
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final todayRides = rides
            .where((r) => (r.createdAt ?? now).isAfter(today))
            .toList();
        final todayNet = todayRides.fold<int>(
          0,
          (a, r) =>
              a +
              r.price -
              (r.commission > 0 ? r.commission : prices.commission(r.price)),
        );
        final myPos = _pos == null
            ? null
            : LatLng(_pos!.latitude, _pos!.longitude);
        return Scaffold(
          body: Stack(
            children: [
              Positioned.fill(
                child: CityMap(
                  car: online ? myPos : null,
                  padding: const EdgeInsets.all(60),
                ),
              ),
              // فوق: خروج، الأرباح، الحالة
              Positioned(
                top: MediaQuery.of(context).padding.top + 12,
                left: 12,
                right: 12,
                child: Row(
                  children: [
                    MapButton(
                      icon: Icons.logout,
                      tooltip: 'خروج',
                      onTap: _logout,
                    ),
                    const Spacer(),
                    Material(
                      color: qafMidnight,
                      shape: const StadiumBorder(),
                      elevation: 3,
                      child: InkWell(
                        customBorder: const StadiumBorder(),
                        onTap: () =>
                            _showEarnings(context, prices, ledger, rides),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 9,
                          ),
                          child: Text(
                            '$todayNet ج.م',
                            style: const TextStyle(
                              color: qafLime,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                    Material(
                      color: s.surface,
                      shape: const StadiumBorder(),
                      elevation: 3,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircleAvatar(
                              radius: 5,
                              backgroundColor: online ? qafGreen : s.outline,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              online ? 'متاح' : 'مش متاح',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Align(
                alignment: Alignment.bottomCenter,
                child: online
                    ? StreamBuilder<List<Ride>>(
                        stream: Repo.instance.watchOpenRequests(
                          me.vehicle ?? Vehicle.economy,
                        ),
                        builder: (context, snap) {
                          final list = [...?snap.data]
                            ..removeWhere((r) => _skipped.contains(r.id));
                          list.sort(
                            (a, b) => (_distanceTo(a) ?? 0).compareTo(
                              _distanceTo(b) ?? 0,
                            ),
                          );
                          if (list.isEmpty) {
                            return _OnlineIdle(
                              me: me,
                              todayTrips: todayRides.length,
                              onStop: () => Repo.instance.setOnline(false),
                            );
                          }
                          final r = list.first;
                          return _OfferCard(
                            key: ValueKey(r.id),
                            ride: r,
                            distanceM: _distanceTo(r),
                            accepting: _accepting == r.id,
                            more: list.length - 1,
                            onAccept: () => _accept(r),
                            onSkip: () => setState(() => _skipped.add(r.id)),
                          );
                        },
                      )
                    : _Offline(
                        me: me,
                        blocked: blocked,
                        owed: ledger.owed,
                        debtLimit: prices.debtLimit,
                        todayTrips: todayRides.length,
                        todayNet: todayNet,
                        onGo: blocked
                            ? null
                            : () => Repo.instance.setOnline(true),
                        onEarnings: () =>
                            _showEarnings(context, prices, ledger, rides),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showEarnings(
    BuildContext context,
    PriceTable prices,
    DriverLedger ledger,
    List<Ride> rides,
  ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('أرباحي', style: displayStyle(c, size: 22)),
              const SizedBox(height: 12),
              EarningsCard(prices: prices, ledger: ledger, rides: rides),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _sheet(
  BuildContext context,
  List<Widget> children, {
  EdgeInsets? padding,
}) => Material(
  color: Theme.of(context).colorScheme.surface,
  elevation: 16,
  shadowColor: Colors.black45,
  borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
  child: SafeArea(
    top: false,
    child: Padding(
      padding: padding ?? const EdgeInsets.fromLTRB(18, 10, 18, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  ),
);

Widget _stat(BuildContext context, String value, String label) => Expanded(
  child: Container(
    margin: const EdgeInsets.symmetric(horizontal: 4),
    padding: const EdgeInsets.symmetric(vertical: 10),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      children: [
        Text(
          value,
          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
        ),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    ),
  ),
);

class _Offline extends StatelessWidget {
  final AppUser me;
  final bool blocked;
  final int owed;
  final int debtLimit;
  final int todayTrips;
  final int todayNet;
  final VoidCallback? onGo;
  final VoidCallback onEarnings;
  const _Offline({
    required this.me,
    required this.blocked,
    required this.owed,
    required this.debtLimit,
    required this.todayTrips,
    required this.todayNet,
    required this.onGo,
    required this.onEarnings,
  });

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final go = Material(
      color: onGo == null ? s.outline : qafLime,
      shape: const CircleBorder(
        side: BorderSide(color: Colors.white, width: 5),
      ),
      elevation: 8,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onGo,
        child: const SizedBox(
          width: 84,
          height: 84,
          child: Center(
            child: Text(
              'ابدأ',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: qafMidnight,
              ),
            ),
          ),
        ),
      ),
    );
    // الزرار الكبير نصه فوق الدرج ونصه جواه.
    return Stack(
      alignment: Alignment.topCenter,
      clipBehavior: Clip.none,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 42),
          child: _sheet(context, [
            const SizedBox(height: 40),
            Text(
              blocked ? 'متوقف بسبب المديونية' : 'انت مش متاح',
              textAlign: TextAlign.center,
              style: displayStyle(context, size: 22),
            ),
            Text(
              blocked
                  ? 'عليك $owed جنيه عمولة (الحد $debtLimit). سدّد للإدارة علشان ترجع تشتغل.'
                  : 'دوس "ابدأ" علشان طلبات ${me.vehicle?.label ?? ''} توصلك.',
              textAlign: TextAlign.center,
              style: TextStyle(color: blocked ? s.error : s.onSurfaceVariant),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                _stat(context, '$todayTrips', 'رحلات النهارده'),
                _stat(context, '$todayNet ج', 'صافي النهارده'),
                _stat(
                  context,
                  me.rating == null ? '—' : me.rating!.toStringAsFixed(1),
                  'تقييمك',
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: onEarnings,
              child: const Text('تفاصيل الأرباح والعمولة'),
            ),
          ]),
        ),
        go,
      ],
    );
  }
}

class _OnlineIdle extends StatelessWidget {
  final AppUser me;
  final int todayTrips;
  final VoidCallback onStop;
  const _OnlineIdle({
    required this.me,
    required this.todayTrips,
    required this.onStop,
  });
  @override
  Widget build(BuildContext context) => _sheet(context, [
    Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'بتدوّر على طلبات...',
                style: displayStyle(context, size: 21),
              ),
              Text(
                '${me.vehicle?.label ?? ''} · ${me.carModel ?? ''}',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        Material(
          color: Theme.of(context).colorScheme.error,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onStop,
            child: const SizedBox(
              width: 58,
              height: 58,
              child: Center(
                child: Text(
                  'وقف',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
    const SizedBox(height: 12),
    ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: const LinearProgressIndicator(minHeight: 5),
    ),
    const SizedBox(height: 10),
    Text(
      'خلي التطبيق مفتوح علشان الطلبات توصلك ومكانك يتحدث.',
      style: TextStyle(
        fontSize: 13,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  ]);
}

/// كارت طلب جديد بعداد 15 ثانية. لو الوقت خلص بيختفي من عند السواق.
class _OfferCard extends StatefulWidget {
  final Ride ride;
  final double? distanceM;
  final bool accepting;
  final int more;
  final VoidCallback onAccept;
  final VoidCallback onSkip;
  const _OfferCard({
    super.key,
    required this.ride,
    required this.distanceM,
    required this.accepting,
    required this.more,
    required this.onAccept,
    required this.onSkip,
  });
  @override
  State<_OfferCard> createState() => _OfferCardState();
}

class _OfferCardState extends State<_OfferCard>
    with SingleTickerProviderStateMixin {
  static const _seconds = 15;
  late final AnimationController _c =
      AnimationController(
          vsync: this,
          duration: const Duration(seconds: _seconds),
        )
        ..forward()
        ..addStatusListener((st) {
          if (st == AnimationStatus.completed && !widget.accepting) {
            widget.onSkip();
          }
        });

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.ride;
    final s = Theme.of(context).colorScheme;
    final trip = r.distanceM > 0
        ? '${(r.distanceM / 1000).toStringAsFixed(1)} كم'
        : '';
    final away = widget.distanceM == null
        ? null
        : '${(widget.distanceM! / 1000).toStringAsFixed(1)} كم منك';
    return _sheet(context, [
      Row(
        children: [
          SizedBox(
            width: 74,
            height: 74,
            child: AnimatedBuilder(
              animation: _c,
              builder: (context, _) => Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 74,
                    height: 74,
                    child: CircularProgressIndicator(
                      value: 1 - _c.value,
                      strokeWidth: 6,
                      backgroundColor: s.surfaceContainerHighest,
                      color: qafRoyal,
                    ),
                  ),
                  Text(
                    '${(_seconds * (1 - _c.value)).ceil()}',
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${r.price} ج.م', style: displayStyle(context, size: 30)),
                Row(
                  children: [
                    Icon(
                      vehicleIcon(r.vehicle),
                      size: 16,
                      color: s.onSurfaceVariant,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      [
                        r.vehicle.label,
                        'كاش',
                        trip,
                        ?away,
                      ].where((x) => x.isNotEmpty).join(' · '),
                      style: TextStyle(color: s.onSurfaceVariant, fontSize: 13),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: s.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Column(
              children: [
                Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: s.onSurface,
                    shape: BoxShape.circle,
                  ),
                ),
                Container(width: 2, height: 18, color: s.onSurface),
                Container(width: 9, height: 9, color: s.onSurface),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    r.pickup.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    r.dropoff.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      if (widget.more > 0)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            'و${widget.more} طلب تاني مستني',
            style: TextStyle(fontSize: 12, color: s.onSurfaceVariant),
          ),
        ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(54),
              ),
              onPressed: widget.accepting ? null : widget.onSkip,
              child: const Text('رفض'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: qafLime,
                foregroundColor: qafMidnight,
              ),
              onPressed: widget.accepting ? null : widget.onAccept,
              child: Text(widget.accepting ? 'جاري القبول...' : 'قبول'),
            ),
          ),
        ],
      ),
    ]);
  }
}

/// بيجمع أسعار التطبيق ورحلات السواق وتسوياته ويحسب حسابه.
class LedgerBuilder extends StatelessWidget {
  final String driverUid;
  final Widget Function(BuildContext, PriceTable, DriverLedger, List<Ride>)
  builder;
  const LedgerBuilder({
    super.key,
    required this.driverUid,
    required this.builder,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<PriceTable>(
      stream: Repo.instance.watchPrices(),
      builder: (context, p) => StreamBuilder<List<Ride>>(
        stream: Repo.instance.watchDriverCompleted(driverUid),
        builder: (context, r) => StreamBuilder<List<Settlement>>(
          stream: Repo.instance.watchSettlements(driverUid),
          builder: (context, st) {
            final prices = p.data ?? const PriceTable();
            final rides = r.data ?? const <Ride>[];
            return builder(
              context,
              prices,
              ledgerOf(rides, st.data ?? const [], prices),
              rides,
            );
          },
        ),
      ),
    );
  }
}

/// حساب السواق من رحلاته الكاش وتسوياته.
DriverLedger ledgerOf(
  List<Ride> rides,
  List<Settlement> settlements,
  PriceTable prices,
) {
  var collected = 0, commission = 0;
  for (final r in rides) {
    collected += r.price;
    commission += r.commission > 0 ? r.commission : prices.commission(r.price);
  }
  return DriverLedger(
    trips: rides.length,
    collected: collected,
    commission: commission,
    settled: settlements.fold(0, (a, x) => a + x.amount),
  );
}

/// أرباح السواق: النهارده، الأسبوع، واللي عليه للتطبيق.
class EarningsCard extends StatelessWidget {
  final PriceTable prices;
  final DriverLedger ledger;
  final List<Ride> rides;
  const EarningsCard({
    super.key,
    required this.prices,
    required this.ledger,
    required this.rides,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final week = today.subtract(const Duration(days: 6));
    int net(Iterable<Ride> rs) => rs.fold(
      0,
      (a, r) =>
          a +
          r.price -
          (r.commission > 0 ? r.commission : prices.commission(r.price)),
    );
    final todayRides = rides.where((r) => (r.createdAt ?? now).isAfter(today));
    final weekRides = rides.where((r) => (r.createdAt ?? now).isAfter(week));
    Widget box(String label, String value, {Color? color}) => Expanded(
      child: Card(
        color: color,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: t.labelMedium),
              Text(
                value,
                style: t.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ),
    );
    return Column(
      children: [
        Row(
          children: [
            box('النهارده (${todayRides.length} رحلة)', '${net(todayRides)} ج'),
            box('آخر 7 أيام (${weekRides.length})', '${net(weekRides)} ج'),
          ],
        ),
        Row(
          children: [
            box(
              'عليك للتطبيق',
              '${ledger.owed} ج',
              color: ledger.owed > prices.debtLimit * 0.8
                  ? Theme.of(context).colorScheme.errorContainer
                  : null,
            ),
            box('سدّدت', '${ledger.settled} ج'),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            'العمولة ${prices.commissionPercent}% من كل رحلة كاش. '
            'لو اللي عليك عدّى ${prices.debtLimit} جنيه هتتوقف عن استقبال الطلبات لحد ما تسدّد.',
            style: t.bodySmall,
          ),
        ),
      ],
    );
  }
}

// ======================= أثناء الرحلة =======================
/// شاشة السواق أثناء الرحلة. بتبعت موقعه كل ما يتحرك علشان الراكب يتابعه.
class DriverRideScreen extends StatefulWidget {
  final Ride ride;
  const DriverRideScreen({super.key, required this.ride});
  @override
  State<DriverRideScreen> createState() => _DriverRideScreenState();
}

class _DriverRideScreenState extends State<DriverRideScreen> {
  StreamSubscription<Position>? _sub;
  LatLng? _me;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (Repo.instance.isDemo) return; // في العرض العربية بتتحرك لوحدها
    _sub = LocationService.track().listen((p) {
      setState(() => _me = LatLng(p.latitude, p.longitude));
      Repo.instance
          .updateDriverLocation(
            widget.ride.id,
            p.latitude,
            p.longitude,
            shareToken: widget.ride.shareToken,
          )
          .catchError((_) {});
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _set(RideStatus s) async {
    if (s == RideStatus.cancelled) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('تلغي الرحلة؟'),
          content: const Text('الراكب هيرجع يدوّر على سواق تاني.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('لا'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('أيوه، ألغي'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    setState(() => _busy = true);
    try {
      await Repo.instance.setRideStatus(
        widget.ride.id,
        s,
        shareToken: widget.ride.shareToken,
      );
    } catch (_) {
      if (mounted) showMsg(context, 'محصلش، اتأكد من النت');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.ride;
    final s = Theme.of(context).colorScheme;
    final car =
        _me ??
        (r.driverLat == null ? null : LatLng(r.driverLat!, r.driverLng!));
    final goingTo = r.status == RideStatus.ongoing ? r.dropoff : r.pickup;
    final eta = car == null
        ? null
        : Routing.estimate(car, LatLng(goingTo.lat, goingTo.lng)).minutes;
    final (title, sub, button, next) = switch (r.status) {
      RideStatus.accepted => (
        'رايح للراكب',
        'استلم من ${r.pickup.name}',
        'وصلت مكان الراكب',
        RideStatus.arrived,
      ),
      RideStatus.arrived => (
        'مستني الراكب',
        'أول ما يركب ابدأ الرحلة',
        'الراكب ركب، ابدأ الرحلة',
        RideStatus.ongoing,
      ),
      _ => (
        'في الطريق لـ ${r.dropoff.name}',
        'هتاخد ${r.price} ج.م كاش',
        'وصلنا، إنهاء الرحلة',
        RideStatus.completed,
      ),
    };
    final buttonColor = switch (next) {
      RideStatus.ongoing => qafLime,
      RideStatus.completed => s.error,
      _ => qafMidnight,
    };
    final first = r.riderName.split(' ').first;
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: CityMap(
              pickup: r.status == RideStatus.ongoing ? null : r.pickup,
              dropoff: r.dropoff,
              car: car,
              padding: const EdgeInsets.fromLTRB(40, 100, 40, 360),
            ),
          ),
          PositionedDirectional(
            top: MediaQuery.of(context).padding.top + 12,
            end: 12,
            child: Material(
              color: qafMidnight,
              shape: const StadiumBorder(),
              elevation: 3,
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: () => openNavigation(goingTo.lat, goingTo.lng),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.navigation, color: qafLime, size: 20),
                      SizedBox(width: 6),
                      Text(
                        'الملاحة',
                        style: TextStyle(
                          color: qafIvory,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: _sheet(context, [
              const SheetHandle(),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: displayStyle(context, size: 22)),
                        Text(sub, style: TextStyle(color: s.onSurfaceVariant)),
                      ],
                    ),
                  ),
                  if (eta != null && r.status != RideStatus.arrived)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: qafMidnight,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: [
                          Text(
                            '$eta',
                            style: const TextStyle(
                              color: qafLime,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              height: 1.1,
                            ),
                          ),
                          const Text(
                            'دقيقة',
                            style: TextStyle(color: qafIvory, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: s.surfaceContainerHighest,
                    child: Text(
                      first.isEmpty ? '؟' : first.characters.first,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: s.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r.riderName,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                        Text(
                          '${r.vehicle.label} · ${r.price} ج.م كاش',
                          style: TextStyle(
                            color: s.onSurfaceVariant,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'رسالة',
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => ChatScreen(
                          rideId: r.id,
                          otherName: first,
                          quickReplies: ChatScreen.driverReplies,
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.chat_bubble_outline),
                  ),
                  const SizedBox(width: 4),
                  IconButton.filledTonal(
                    tooltip: 'اتصال',
                    onPressed: () => callNumber(context, r.riderPhone),
                    icon: const Icon(Icons.call),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: buttonColor,
                  foregroundColor: buttonColor == qafLime
                      ? qafMidnight
                      : Colors.white,
                  minimumSize: const Size.fromHeight(58),
                ),
                onPressed: _busy ? null : () => _set(next),
                child: Text(button, style: const TextStyle(fontSize: 18)),
              ),
              if (r.status == RideStatus.accepted)
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: s.error),
                  onPressed: _busy ? null : () => _set(RideStatus.cancelled),
                  child: const Text('مش هقدر أوصل، إلغاء'),
                ),
            ]),
          ),
        ],
      ),
    );
  }
}
