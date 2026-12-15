import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/pricing.dart';
import '../../data/repo.dart';
import '../../data/routing.dart';
import '../common/chat_screen.dart';
import '../common/city_map.dart';
import '../common/theme.dart';
import '../track/track_screen.dart';
import 'rider_account.dart';

/// شاشة الراكب من أول ما يطلب لحد ما يوصل: خريطة بملء الشاشة ودرج تحت.
class RideTrackingScreen extends StatelessWidget {
  final String rideId;
  const RideTrackingScreen({super.key, required this.rideId});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Ride?>(
      stream: Repo.instance.watchRide(rideId),
      builder: (context, snap) {
        final ride = snap.data;
        if (ride == null) return const LoadingScreen();
        final car = ride.driverLat == null ? null : LatLng(ride.driverLat!, ride.driverLng!);
        return Scaffold(
          body: Stack(children: [
            Positioned.fill(
              child: CityMap(
                pickup: ride.status == RideStatus.ongoing ? null : ride.pickup,
                dropoff: ride.dropoff,
                car: car,
                padding: const EdgeInsets.fromLTRB(40, 100, 40, 380),
              ),
            ),
            PositionedDirectional(
              top: MediaQuery.of(context).padding.top + 12,
              end: 12,
              child: _StatusPill(ride: ride),
            ),
            Align(alignment: Alignment.bottomCenter, child: _Sheet(ride: ride, car: car)),
          ]),
        );
      },
    );
  }
}

class _StatusPill extends StatelessWidget {
  final Ride ride;
  const _StatusPill({required this.ride});
  @override
  Widget build(BuildContext context) => Material(
        color: qafMidnight,
        shape: const StadiumBorder(),
        elevation: 3,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(vehicleIcon(ride.vehicle), size: 18, color: qafLime),
            const SizedBox(width: 6),
            Text('${ride.vehicle.label} · ${ride.price} ج.م',
                style: const TextStyle(color: qafIvory, fontWeight: FontWeight.w700)),
          ]),
        ),
      );
}

IconData vehicleIcon(Vehicle v) => switch (v) {
      Vehicle.economy => Icons.directions_car_filled,
      Vehicle.comfort => Icons.local_taxi,
      Vehicle.family => Icons.airport_shuttle,
      Vehicle.moto => Icons.two_wheeler,
    };

class _Sheet extends StatelessWidget {
  final Ride ride;
  final LatLng? car;
  const _Sheet({required this.ride, this.car});

  Future<void> _cancel(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('تلغي الطلب؟'),
        content: ride.status == RideStatus.accepted
            ? const Text('السواق في الطريق ليك دلوقتي.')
            : null,
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('لا، كمّل')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('أيوه، ألغي')),
        ],
      ),
    );
    if (ok == true) {
      await Repo.instance.setRideStatus(ride.id, RideStatus.cancelled, shareToken: ride.shareToken);
    }
  }

  /// دقايق تقديرية لحد نقطة معينة من مكان العربية الحالي.
  int? _etaTo(Spot s) {
    final c = car;
    if (c == null) return null;
    return Routing.estimate(c, LatLng(s.lat, s.lng)).minutes;
  }

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final first = (ride.driverName ?? 'السواق').split(' ').first;
    final children = <Widget>[const SheetHandle()];

    if (ride.status == RideStatus.searching) {
      children.addAll([
        Text('بندوّر على أقرب سواق...', style: displayStyle(context, size: 22)),
        const SizedBox(height: 10),
        ClipRRect(borderRadius: BorderRadius.circular(4), child: const LinearProgressIndicator(minHeight: 5)),
        const SizedBox(height: 14),
        _TripLine(ride: ride),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => shareTrip(context, ride),
              icon: const Icon(Icons.share_location),
              label: const Text('شارك رحلتك'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(foregroundColor: s.error),
              onPressed: () => _cancel(context),
              child: const Text('إلغاء الطلب'),
            ),
          ),
        ]),
      ]);
    } else {
      final (title, eta) = switch (ride.status) {
        RideStatus.accepted => ('السواق جاي ليك', _etaTo(ride.pickup)),
        RideStatus.arrived => ('السواق وصل، انزل له', null),
        _ => ('في الطريق لـ ${ride.dropoff.name}', _etaTo(ride.dropoff)),
      };
      children.addAll([
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(title, style: displayStyle(context, size: 22))),
          if (eta != null) _EtaBox(minutes: eta),
          if (ride.status == RideStatus.arrived)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: qafLime, borderRadius: BorderRadius.circular(10)),
              child: const Text('مستنيك', style: TextStyle(fontWeight: FontWeight.w700, color: qafMidnight)),
            ),
        ]),
        if (ride.status == RideStatus.arrived)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('اتأكد من رقم اللوحة قبل ما تركب.', style: TextStyle(color: s.onSurfaceVariant)),
          ),
        const SizedBox(height: 14),
        Row(children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: qafMidnight,
            child: Text(first.isEmpty ? '؟' : first.characters.first,
                style: const TextStyle(color: qafLime, fontSize: 22, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(ride.driverName ?? '', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              Text(ride.driverCar ?? '', style: TextStyle(color: s.onSurfaceVariant)),
            ]),
          ),
          EgyptPlate(ride.driverPlate ?? ''),
        ]),
        const SizedBox(height: 16),
        Row(children: [
          _Action(
              icon: Icons.chat_bubble_outline,
              label: 'رسالة',
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => ChatScreen(
                      rideId: ride.id, otherName: first, quickReplies: ChatScreen.riderReplies)))),
          _Action(icon: Icons.call, label: 'اتصال', onTap: () => callNumber(context, ride.driverPhone ?? '')),
          _Action(
              icon: ride.shareToken == null ? Icons.share_location : Icons.share,
              label: 'شارك',
              onTap: () => shareTrip(context, ride)),
          _Action(icon: Icons.shield, label: 'الأمان', danger: true, onTap: () => sendSos(context, ride)),
        ]),
        const SizedBox(height: 14),
        _TripLine(ride: ride),
        const SizedBox(height: 10),
        Row(children: [
          Container(
            width: 30,
            height: 20,
            decoration: BoxDecoration(color: qafGreen, borderRadius: BorderRadius.circular(4)),
            child: const Icon(Icons.payments, size: 14, color: Colors.white),
          ),
          const SizedBox(width: 10),
          Text('${ride.price} ج.م · كاش', style: const TextStyle(fontWeight: FontWeight.w700)),
          const Spacer(),
          if (ride.status == RideStatus.accepted)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: s.error),
              onPressed: () => _cancel(context),
              child: const Text('إلغاء'),
            ),
        ]),
      ]);
    }

    return Material(
      color: s.surface,
      elevation: 16,
      shadowColor: Colors.black45,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        ),
      ),
    );
  }
}

class _EtaBox extends StatelessWidget {
  final int minutes;
  const _EtaBox({required this.minutes});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: qafMidnight, borderRadius: BorderRadius.circular(12)),
        child: Column(children: [
          Text('$minutes', style: const TextStyle(color: qafLime, fontSize: 20, fontWeight: FontWeight.w800, height: 1.1)),
          const Text('دقيقة', style: TextStyle(color: qafIvory, fontSize: 11)),
        ]),
      );
}

class _Action extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;
  const _Action({required this.icon, required this.label, required this.onTap, this.danger = false});
  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Material(
          color: s.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(children: [
                Icon(icon, color: danger ? s.error : s.onSurface),
                const SizedBox(height: 4),
                Text(label,
                    style: TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w600, color: danger ? s.error : s.onSurface)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// سطر "من ← إلى" بنقطة ومربع زي الخريطة.
class _TripLine extends StatelessWidget {
  final Ride ride;
  const _TripLine({required this.ride});
  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: s.surfaceContainerHighest, borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        Column(children: [
          Container(width: 9, height: 9, decoration: BoxDecoration(color: s.onSurface, shape: BoxShape.circle)),
          Container(width: 2, height: 18, color: s.onSurface),
          Container(width: 9, height: 9, color: s.onSurface),
        ]),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(ride.pickup.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Text(ride.dropoff.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600)),
          ]),
        ),
      ]),
    );
  }
}

/// بعد ما الرحلة تخلص: المبلغ والتقييم.
class RideDoneScreen extends StatefulWidget {
  final Ride ride;
  final VoidCallback onClose;
  const RideDoneScreen({super.key, required this.ride, required this.onClose});
  @override
  State<RideDoneScreen> createState() => _RideDoneScreenState();
}

class _RideDoneScreenState extends State<RideDoneScreen> {
  int _stars = 0;
  bool _busy = false;

  Future<void> _finish() async {
    setState(() => _busy = true);
    if (_stars > 0 && widget.ride.driverId != null) {
      try {
        await Repo.instance.rateDriver(widget.ride, _stars);
      } catch (_) {/* التقييم مش أساسي */}
    }
    widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.ride;
    final s = Theme.of(context).colorScheme;
    final first = (r.driverName ?? 'السواق').split(' ').first;
    const labels = ['', 'وحشة', 'مش أحسن حاجة', 'كويسة', 'حلوة', 'ممتازة'];
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(24), children: [
          const SizedBox(height: 16),
          Center(
            child: Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(color: qafLime, shape: BoxShape.circle),
              child: const Icon(Icons.check, size: 42, color: qafMidnight),
            ),
          ),
          const SizedBox(height: 16),
          Text('وصلت بالسلامة', textAlign: TextAlign.center, style: displayStyle(context)),
          const SizedBox(height: 6),
          Text('${r.price} ج.م',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 44, fontWeight: FontWeight.w800, color: s.primary)),
          Text('ادفع كاش لـ $first', textAlign: TextAlign.center, style: TextStyle(color: s.onSurfaceVariant)),
          const SizedBox(height: 18),
          _TripLine(ride: r),
          const SizedBox(height: 28),
          Text('رحلتك مع $first كانت عاملة إزاي؟',
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            textDirection: TextDirection.ltr,
            children: List.generate(
              5,
              (i) => IconButton(
                iconSize: 44,
                tooltip: '${i + 1}',
                onPressed: () => setState(() => _stars = i + 1),
                icon: Icon(i < _stars ? Icons.star_rounded : Icons.star_outline_rounded,
                    color: i < _stars ? const Color(0xFFE8B300) : s.outline),
              ),
            ),
          ),
          SizedBox(
            height: 22,
            child: Text(labels[_stars], textAlign: TextAlign.center, style: TextStyle(color: s.onSurfaceVariant)),
          ),
          const SizedBox(height: 18),
          FilledButton(onPressed: _busy ? null : _finish, child: Text(_stars == 0 ? 'تم' : 'ابعت التقييم')),
          TextButton.icon(
            onPressed: () => reportProblem(context, riderOf(r), rideId: r.id),
            icon: const Icon(Icons.flag_outlined),
            label: const Text('بلّغ عن مشكلة في الرحلة'),
          ),
        ]),
      ),
    );
  }
}

AppUser riderOf(Ride r) => AppUser(uid: r.riderId, name: r.riderName, phone: r.riderPhone, role: Role.rider);

/// زرار الطوارئ: بيبعت استغاثة للوحة الإدارة بمكان العربية دلوقتي،
/// وبعدين يتصل بالنجدة 122.
Future<void> sendSos(BuildContext context, Ride ride) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      icon: Icon(Icons.shield, color: Theme.of(c).colorScheme.error, size: 36),
      title: const Text('استغاثة'),
      content: const Text('هنبلّغ الإدارة فوراً بمكانك وبيانات الرحلة، وبعدين نتصل بالنجدة 122.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
        FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: Theme.of(c).colorScheme.error, minimumSize: const Size(120, 44)),
          onPressed: () => Navigator.pop(c, true),
          child: const Text('استغاثة'),
        ),
      ],
    ),
  );
  if (ok != true) return;
  try {
    await Repo.instance.createReport(
      me: riderOf(ride),
      type: ReportType.sos,
      rideId: ride.id,
      text: 'استغاثة أثناء الرحلة مع ${ride.driverName ?? ''} (لوحة ${ride.driverPlate ?? ''})',
      lat: ride.driverLat,
      lng: ride.driverLng,
    );
  } catch (_) {/* الاتصال بالنجدة أهم */}
  if (context.mounted) await callNumber(context, '122');
}
