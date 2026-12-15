import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/pricing.dart';
import '../../core/zones.dart';
import '../../data/location.dart';
import '../../data/repo.dart';
import '../common/chat_screen.dart';
import '../common/city_map.dart';
import '../common/theme.dart';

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
          body: 'الإدارة هتتواصل معاك على ${me.phone} علشان تشوف البطاقة والرخصة. '
              'أول ما يوافقوا، الشاشة دي هتتغير لوحدها.',
          action: TextButton(
              onPressed: () => Repo.instance.signOut(),
              child: const Text('خروج')),
        );
      case DriverStatus.blocked:
        return MessageScreen(
          icon: Icons.block,
          title: 'حسابك موقوف',
          body: 'تواصل مع الإدارة لو فيه سوء فهم.',
          action: TextButton(
              onPressed: () => Repo.instance.signOut(),
              child: const Text('خروج')),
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

class _DriverDashboard extends StatefulWidget {
  final AppUser me;
  const _DriverDashboard({required this.me});
  @override
  State<_DriverDashboard> createState() => _DriverDashboardState();
}

class _DriverDashboardState extends State<_DriverDashboard> {
  Position? _pos;
  String? _accepting;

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
      : distanceMeters(_pos!.latitude, _pos!.longitude, r.pickup.lat, r.pickup.lng);

  Future<void> _accept(Ride r) async {
    setState(() => _accepting = r.id);
    try {
      final ok = await Repo.instance.acceptRide(r.id, widget.me);
      if (!ok && mounted) showMsg(context, 'سواق تاني سبقك للطلب ده');
    } catch (_) {
      if (mounted) showMsg(context, 'محصلش قبول، جرّب تاني');
    } finally {
      if (mounted) setState(() => _accepting = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = widget.me;
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text('أهلاً ${me.name.split(' ').first}'),
        actions: [
          IconButton(
              tooltip: 'خروج',
              icon: const Icon(Icons.logout),
              onPressed: () async {
                await Repo.instance.setOnline(false);
                await Repo.instance.signOut();
              }),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          LedgerBuilder(
            driverUid: me.uid,
            builder: (context, prices, ledger, rides) {
              final blocked = ledger.blocked(prices.debtLimit);
              if (blocked && me.online) {
                WidgetsBinding.instance.addPostFrameCallback((_) => Repo.instance.setOnline(false));
              }
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Card(
                  child: SwitchListTile(
                    value: me.online && !blocked,
                    onChanged: blocked ? null : (v) => Repo.instance.setOnline(v),
                    title: Text(me.online && !blocked ? 'متاح لاستقبال الطلبات' : 'مش متاح'),
                    subtitle: Text('${me.vehicle?.label ?? ''} · ${me.carModel ?? ''} · ${me.plate ?? ''}'),
                  ),
                ),
                if (blocked)
                  Card(
                    color: Theme.of(context).colorScheme.errorContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        'عليك ${ledger.owed} جنيه عمولة، وده أكتر من الحد (${prices.debtLimit} جنيه). '
                        'سدّد للإدارة علشان ترجع تستقبل طلبات.',
                      ),
                    ),
                  ),
                EarningsCard(prices: prices, ledger: ledger, rides: rides),
              ]);
            },
          ),
          const SizedBox(height: 12),
          if (!me.online)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('شغّل "متاح" علشان تبدأ تشوف الطلبات.',
                  textAlign: TextAlign.center),
            )
          else
            StreamBuilder<List<Ride>>(
              stream: Repo.instance.watchOpenRequests(me.vehicle ?? Vehicle.economy),
              builder: (context, snap) {
                final list = [...?snap.data];
                list.sort((a, b) =>
                    (_distanceTo(a) ?? 0).compareTo(_distanceTo(b) ?? 0));
                if (list.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('مفيش طلبات دلوقتي. أول ما حد يطلب هيظهر هنا.',
                        textAlign: TextAlign.center),
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('طلبات جديدة', style: t.titleMedium),
                    ...list.map((r) {
                      final d = _distanceTo(r);
                      return Card(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(
                              color: Theme.of(context).colorScheme.secondary, width: 2),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text('من: ${r.pickup.name}'),
                              Text('إلى: ${r.dropoff.name}'),
                              Text(
                                '${r.price} جنيه كاش'
                                '${d == null ? '' : ' · على بعد ${(d / 1000).toStringAsFixed(1)} كم'}',
                                style: t.titleMedium,
                              ),
                              const SizedBox(height: 8),
                              FilledButton(
                                onPressed: _accepting == null ? () => _accept(r) : null,
                                child: Text(_accepting == r.id ? 'جاري القبول...' : 'قبول'),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}

/// بيجمع أسعار التطبيق ورحلات السواق وتسوياته ويحسب حسابه.
class LedgerBuilder extends StatelessWidget {
  final String driverUid;
  final Widget Function(BuildContext, PriceTable, DriverLedger, List<Ride>) builder;
  const LedgerBuilder({super.key, required this.driverUid, required this.builder});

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
            return builder(context, prices, ledgerOf(rides, st.data ?? const [], prices), rides);
          },
        ),
      ),
    );
  }
}

/// حساب السواق من رحلاته الكاش وتسوياته.
DriverLedger ledgerOf(List<Ride> rides, List<Settlement> settlements, PriceTable prices) {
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
  const EarningsCard({super.key, required this.prices, required this.ledger, required this.rides});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final week = today.subtract(const Duration(days: 6));
    int net(Iterable<Ride> rs) =>
        rs.fold(0, (a, r) => a + r.price - (r.commission > 0 ? r.commission : prices.commission(r.price)));
    final todayRides = rides.where((r) => (r.createdAt ?? now).isAfter(today));
    final weekRides = rides.where((r) => (r.createdAt ?? now).isAfter(week));
    Widget box(String label, String value, {Color? color}) => Expanded(
          child: Card(
            color: color,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: t.labelMedium),
                Text(value, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
        );
    return Column(children: [
      Row(children: [
        box('النهارده (${todayRides.length} رحلة)', '${net(todayRides)} ج'),
        box('آخر 7 أيام (${weekRides.length})', '${net(weekRides)} ج'),
      ]),
      Row(children: [
        box('عليك للتطبيق', '${ledger.owed} ج',
            color: ledger.owed > prices.debtLimit * 0.8 ? Theme.of(context).colorScheme.errorContainer : null),
        box('سدّدت', '${ledger.settled} ج'),
      ]),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Text(
          'العمولة ${prices.commissionPercent}% من كل رحلة كاش. '
          'لو اللي عليك عدّى ${prices.debtLimit} جنيه هتتوقف عن استقبال الطلبات لحد ما تسدّد.',
          style: t.bodySmall,
        ),
      ),
    ]);
  }
}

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
          .updateDriverLocation(widget.ride.id, p.latitude, p.longitude,
              shareToken: widget.ride.shareToken)
          .catchError((_) {});
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _set(RideStatus s) async {
    setState(() => _busy = true);
    try {
      await Repo.instance.setRideStatus(widget.ride.id, s, shareToken: widget.ride.shareToken);
    } catch (_) {
      if (mounted) showMsg(context, 'محصلش، اتأكد من النت');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.ride;
    final t = Theme.of(context).textTheme;
    final goingTo = r.status == RideStatus.ongoing ? r.dropoff : r.pickup;
    final (title, button, next) = switch (r.status) {
      RideStatus.accepted => ('رايح للراكب', 'وصلت مكان الراكب', RideStatus.arrived),
      RideStatus.arrived => ('مستني الراكب', 'الراكب ركب، بدأت الرحلة', RideStatus.ongoing),
      _ => ('في الطريق إلى ${r.dropoff.name}', 'وصلنا، انتهت الرحلة', RideStatus.completed),
    };
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Column(children: [
        Expanded(child: CityMap(pickup: r.pickup, dropoff: r.dropoff, car: _me ?? (r.driverLat == null ? null : LatLng(r.driverLat!, r.driverLng!)))),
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
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const CircleAvatar(child: Icon(Icons.person)),
                    title: Text(r.riderName),
                    subtitle: Text('${r.pickup.name} ← ${r.dropoff.name}'),
                    trailing: Text('${r.price} ج', style: t.titleLarge),
                  ),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                            builder: (_) => ChatScreen(
                                rideId: r.id,
                                otherName: r.riderName.split(' ').first,
                                quickReplies: ChatScreen.driverReplies))),
                        icon: const Icon(Icons.chat_bubble_outline),
                        label: const Text('رسالة'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.outlined(
                      tooltip: 'اتصل',
                      onPressed: () => callNumber(context, r.riderPhone),
                      icon: const Icon(Icons.call),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => openNavigation(goingTo.lat, goingTo.lng),
                        icon: const Icon(Icons.navigation),
                        label: const Text('الملاحة'),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 8),
                  FilledButton(
                      onPressed: _busy ? null : () => _set(next), child: Text(button)),
                  if (r.status == RideStatus.accepted)
                    TextButton(
                      onPressed: _busy ? null : () => _set(RideStatus.cancelled),
                      child: const Text('مش هقدر أوصل، إلغاء'),
                    ),
                ],
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
