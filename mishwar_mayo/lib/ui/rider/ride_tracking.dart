import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/pricing.dart';
import '../../data/repo.dart';
import '../common/city_map.dart';
import '../common/theme.dart';
import '../common/chat_screen.dart';
import '../track/track_screen.dart';
import 'rider_account.dart';

/// شاشة الراكب من أول ما يطلب لحد ما يوصل ويقيّم.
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
        final car = ride.driverLat == null
            ? null
            : LatLng(ride.driverLat!, ride.driverLng!);
        return Scaffold(
          appBar: AppBar(title: Text(ride.status.riderLabel)),
          body: Column(children: [
            Expanded(child: CityMap(pickup: ride.pickup, dropoff: ride.dropoff, car: car)),
            Material(
              elevation: 8,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: _Panel(ride: ride),
                ),
              ),
            ),
          ]),
        );
      },
    );
  }
}

class _Panel extends StatelessWidget {
  final Ride ride;
  const _Panel({required this.ride});

  Future<void> _cancel(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('تلغي الطلب؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('لا')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('أيوه، ألغي')),
        ],
      ),
    );
    if (ok == true) {
      await Repo.instance.setRideStatus(ride.id, RideStatus.cancelled, shareToken: ride.shareToken);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final trip = Text('${ride.pickup.name} ← ${ride.dropoff.name}',
        textAlign: TextAlign.center, style: t.bodyMedium);

    if (ride.status == RideStatus.searching) {
      return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const LinearProgressIndicator(),
        const SizedBox(height: 12),
        Text('بندوّر على أقرب سواق...', textAlign: TextAlign.center, style: t.titleMedium),
        trip,
        Text('${ride.vehicle.label} · ${ride.price} جنيه', textAlign: TextAlign.center),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => shareTrip(context, ride),
          icon: const Icon(Icons.share_location),
          label: const Text('شارك رحلتك مع أهلك'),
        ),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: () => _cancel(context), child: const Text('إلغاء الطلب')),
      ]);
    }

    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: CircleAvatar(child: Text((ride.driverName ?? '؟').characters.first)),
        title: Text(ride.driverName ?? ''),
        subtitle: Text('${ride.driverCar ?? ''}\nلوحة: ${ride.driverPlate ?? ''}'),
        isThreeLine: true,
        trailing: Text('${ride.price} ج', style: t.titleLarge),
      ),
      trip,
      const SizedBox(height: 12),
      Row(children: [
        Expanded(
          child: FilledButton.tonalIcon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => ChatScreen(
                    rideId: ride.id,
                    otherName: (ride.driverName ?? 'السواق').split(' ').first,
                    quickReplies: ChatScreen.riderReplies))),
            icon: const Icon(Icons.chat_bubble_outline),
            label: Text('رسالة لـ ${(ride.driverName ?? 'السواق').split(' ').first}'),
          ),
        ),
        const SizedBox(width: 8),
        IconButton.outlined(
          tooltip: 'اتصل بالسواق',
          onPressed: () => callNumber(context, ride.driverPhone ?? ''),
          icon: const Icon(Icons.call),
        ),
        const SizedBox(width: 8),
        IconButton.outlined(
          tooltip: 'شارك رحلتك',
          onPressed: () => shareTrip(context, ride),
          icon: Icon(ride.shareToken == null ? Icons.share_location : Icons.share),
        ),
      ]),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(
          child: ride.status == RideStatus.ongoing
              ? FilledButton.icon(
                  style: FilledButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.error,
                      minimumSize: const Size.fromHeight(48)),
                  onPressed: () => sendSos(context, ride),
                  icon: const Icon(Icons.sos),
                  label: const Text('طوارئ'),
                )
              : OutlinedButton(
                  onPressed: ride.status == RideStatus.accepted ? () => _cancel(context) : null,
                  child: const Text('إلغاء'),
                ),
        ),
      ]),
    ]);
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

  Future<void> _finish() async {
    if (_stars > 0 && widget.ride.driverId != null) {
      try {
        await Repo.instance.rateDriver(widget.ride, _stars);
      } catch (_) {/* التقييم مش أساسي */}
    }
    widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return MessageScreen(
      icon: Icons.check_circle,
      title: 'وصلت بالسلامة',
      body: 'ادفع ${widget.ride.price} جنيه كاش لـ ${widget.ride.driverName ?? 'السواق'}',
      action: Column(children: [
        Text('قيّم السواق', style: t.titleMedium),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          textDirection: TextDirection.ltr,
          children: List.generate(
            5,
            (i) => IconButton(
              iconSize: 36,
              onPressed: () => setState(() => _stars = i + 1),
              icon: Icon(i < _stars ? Icons.star : Icons.star_border, color: Colors.amber),
            ),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(onPressed: _finish, child: const Text('تمام')),
        TextButton.icon(
          onPressed: () => reportProblem(context, riderOf(widget.ride), rideId: widget.ride.id),
          icon: const Icon(Icons.flag_outlined),
          label: const Text('بلّغ عن مشكلة'),
        ),
      ]),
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
      title: const Text('استغاثة'),
      content: const Text('هنبلّغ الإدارة فوراً بمكانك وبيانات الرحلة، وبعدين نتصل بالنجدة 122.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Theme.of(c).colorScheme.error),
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
