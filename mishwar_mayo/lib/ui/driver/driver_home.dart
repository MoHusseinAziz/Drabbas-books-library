import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/pricing.dart';
import '../../core/zones.dart';
import '../../data/location.dart';
import '../../data/repo.dart';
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
          Card(
            child: SwitchListTile(
              value: me.online,
              onChanged: (v) => Repo.instance.setOnline(v),
              title: Text(me.online ? 'متاح لاستقبال الطلبات' : 'مش متاح'),
              subtitle: Text('${me.carModel ?? ''} · ${me.plate ?? ''}'),
            ),
          ),
          _TodayEarnings(),
          const SizedBox(height: 12),
          if (!me.online)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('شغّل "متاح" علشان تبدأ تشوف الطلبات.',
                  textAlign: TextAlign.center),
            )
          else
            StreamBuilder<List<Ride>>(
              stream: Repo.instance.watchOpenRequests(me.vehicle ?? Vehicle.car),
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

class _TodayEarnings extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return StreamBuilder<PriceTable>(
      stream: Repo.instance.watchPrices(),
      builder: (context, pSnap) {
        final prices = pSnap.data ?? const PriceTable();
        return StreamBuilder<List<Ride>>(
          stream: Repo.instance.watchDriverToday(),
          builder: (context, snap) {
            final rides = snap.data ?? const [];
            final total = rides.fold<int>(0, (a, r) => a + r.price);
            final fee = rides.fold<int>(0, (a, r) => a + prices.commission(r.price));
            Widget box(String label, String value) => Expanded(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(label, style: t.labelMedium),
                        Text(value, style: t.titleLarge),
                      ]),
                    ),
                  ),
                );
            return Row(children: [
              box('رحلات النهارده', '${rides.length}'),
              box('أرباح النهارده', '${total - fee} ج'),
              box('عليك للتطبيق', '$fee ج'),
            ]);
          },
        );
      },
    );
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
          .updateDriverLocation(widget.ride.id, p.latitude, p.longitude)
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
      await Repo.instance.setRideStatus(widget.ride.id, s);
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
                        onPressed: () => callNumber(context, r.riderPhone),
                        icon: const Icon(Icons.call),
                        label: const Text('اتصل'),
                      ),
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
