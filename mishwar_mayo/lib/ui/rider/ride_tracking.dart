import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../core/models.dart';
import '../../core/pricing.dart';
import '../../data/repo.dart';
import '../../data/routing.dart';
import '../common/chat_screen.dart';
import '../common/city_map.dart';
import '../common/brand.dart';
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
            Text('${ride.vehicle.label} · ${egp(ride.price - ride.discountUsed + ride.feeCarried)}',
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
    PriceTable prices = const PriceTable();
    try {
      prices = await Repo.instance.watchPrices().first;
    } catch (_) {}
    final fee = cancelFeeFor(ride, Actor.rider, prices, DateTime.now());
    if (!context.mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(t('تلغي الطلب؟', 'Cancel this ride?')),
        content: Text(fee > 0
            ? t('السواق ${ride.status == RideStatus.arrived ? 'وصل' : 'في الطريق ليك من أكتر من ${PriceTable.freeCancelMinutes} دقيقة'}، '
                'فهيتحسب عليك $fee ج رسوم إلغاء تتدفع مع مشوارك الجاي.',
                'Your driver ${ride.status == RideStatus.arrived ? 'has arrived' : 'has been on the way for over ${PriceTable.freeCancelMinutes} minutes'}, '
                'so an EGP $fee cancellation fee will be added to your next trip.')
            : ride.status == RideStatus.accepted
                ? t('الإلغاء ببلاش خلال أول ${PriceTable.freeCancelMinutes} دقيقة من قبول السواق.',
                    'Cancelling is free within ${PriceTable.freeCancelMinutes} minutes of the driver accepting.')
                : t('لسه محدش قبل طلبك، الإلغاء ببلاش.', 'No driver yet, cancelling is free.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('لا، كمّل', 'No, keep it'))),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text(t('أيوه، ألغي', 'Yes, cancel'))),
        ],
      ),
    );
    if (ok == true) {
      try {
        await Repo.instance.cancelRide(ride, by: Actor.rider, fee: fee);
      } catch (_) {
        if (context.mounted) showMsg(context, t('الإلغاء موصلش، جرّب تاني', 'Could not cancel, try again'));
      }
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
    final first = (ride.driverName ?? t('السواق', 'Driver')).split(' ').first;
    final children = <Widget>[const SheetHandle()];

    if (ride.status == RideStatus.searching) {
      children.addAll([
        Text(t('بندوّر على أقرب سواق...', 'Finding a nearby driver...'), style: displayStyle(context, size: 22)),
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
              label: Text(t('شارك رحلتك', 'Share trip')),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(foregroundColor: s.error),
              onPressed: () => _cancel(context),
              child: Text(t('إلغاء الطلب', 'Cancel request')),
            ),
          ),
        ]),
      ]);
    } else {
      final (title, eta) = switch (ride.status) {
        RideStatus.accepted => (t('السواق جاي ليك', 'Your driver is on the way'), _etaTo(ride.pickup)),
        RideStatus.arrived => (t('السواق وصل، انزل له', 'Your driver is here'), null),
        _ => (t('في الطريق لـ ${ride.dropoff.name}', 'Heading to ${ride.dropoff.name}'), _etaTo(ride.dropoff)),
      };
      children.addAll([
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(title, style: displayStyle(context, size: 22))),
          if (eta != null) _EtaBox(minutes: eta),
          if (ride.status == RideStatus.arrived)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: qafLime, borderRadius: BorderRadius.circular(10)),
              child: Text(t('مستنيك', 'Waiting'), style: TextStyle(fontWeight: FontWeight.w700, color: qafMidnight)),
            ),
        ]),
        if (ride.status == RideStatus.arrived)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(t('اتأكد من رقم اللوحة ولون العربية قبل ما تركب.', 'Check the plate and car colour before you get in.'), style: TextStyle(color: s.onSurfaceVariant)),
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
              Row(children: [
                Flexible(
                  child: Text(ride.driverName ?? '',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: 6),
                ScoreChip(ride.driverScore?.avg),
              ]),
              Text([ride.driverCar ?? '', if ((ride.driverColor ?? '').isNotEmpty) ride.driverColor!].join(' · '),
                  style: TextStyle(color: s.onSurfaceVariant)),
            ]),
          ),
          EgyptPlate(ride.driverPlate ?? ''),
        ]),
        const SizedBox(height: 16),
        Row(children: [
          _Action(
              icon: Icons.chat_bubble_outline,
              label: t('رسالة', 'Message'),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => ChatScreen(
                      rideId: ride.id, otherName: first, quickReplies: ChatScreen.riderReplies)))),
          _Action(icon: Icons.call, label: t('اتصال', 'Call'), onTap: () => callNumber(context, ride.driverPhone ?? '')),
          _Action(
              icon: ride.shareToken == null ? Icons.share_location : Icons.share,
              label: t('شارك', 'Share'),
              onTap: () => shareTrip(context, ride)),
          _Action(icon: Icons.shield, label: t('الأمان', 'Safety'), danger: true, onTap: () => sendSos(context, ride)),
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
          Flexible(
            child: Text(
                '${egp(ride.price - ride.discountUsed + ride.feeCarried)} · ${t('كاش', 'Cash')}'
                '${ride.discountUsed > 0 ? t(' · خصم ${ride.discountUsed}', ' · ${ride.discountUsed} off') : ''}',
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          const Spacer(),
          if (ride.status == RideStatus.accepted || ride.status == RideStatus.arrived)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: s.error),
              onPressed: () => _cancel(context),
              child: Text(t('إلغاء', 'Cancel')),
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
          Text(t('دقيقة', 'min'), style: const TextStyle(color: qafIvory, fontSize: 11)),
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
    final first = (r.driverName ?? t('السواق', 'the driver')).split(' ').first;
    final labels = isEnglish
        ? const ['', 'Bad', 'Not great', 'OK', 'Good', 'Excellent']
        : const ['', 'وحشة', 'مش أحسن حاجة', 'كويسة', 'حلوة', 'ممتازة'];
    return Scaffold(
      body: ListView(padding: EdgeInsets.zero, children: [
        BrandHeader(
          padding: const EdgeInsets.fromLTRB(24, 30, 24, 30),
          child: Column(children: [
            const SizedBox(height: 28),
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: qafLime,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: qafLime.withValues(alpha: .35), blurRadius: 24)],
              ),
              child: const Icon(Icons.check_rounded, size: 38, color: qafMidnight),
            ),
            const SizedBox(height: 14),
            Text(t('وصلت بالسلامة', 'You arrived safely'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(egp(r.toPay),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 46, fontWeight: FontWeight.w800, color: qafLime, height: 1.15)),
            Container(
              margin: const EdgeInsets.only(top: 6),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .1), borderRadius: BorderRadius.circular(99)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.payments_outlined, size: 18, color: qafLime),
                const SizedBox(width: 8),
                Text(t('ادفع كاش لـ $first', 'Pay $first in cash'),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
              ]),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // التقييم
            SurfaceCard(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
              child: Column(children: [
                InitialAvatar(r.driverName ?? '', radius: 28),
                const SizedBox(height: 10),
                Text(t('رحلتك مع $first كانت عاملة إزاي؟', 'How was your trip with $first?'),
                    textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                if ((r.driverCar ?? '').isNotEmpty)
                  Text([r.driverCar!, if ((r.driverPlate ?? '').isNotEmpty) r.driverPlate!].join(' · '),
                      style: TextStyle(color: s.onSurfaceVariant, fontSize: 13)),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  textDirection: TextDirection.ltr,
                  children: List.generate(
                    5,
                    (i) => IconButton(
                      iconSize: 42,
                      tooltip: '${i + 1}',
                      onPressed: () => setState(() => _stars = i + 1),
                      icon: AnimatedScale(
                        scale: i < _stars ? 1.1 : 1,
                        duration: const Duration(milliseconds: 160),
                        child: Icon(i < _stars ? Icons.star_rounded : Icons.star_outline_rounded,
                            color: i < _stars ? const Color(0xFFF5B301) : s.outlineVariant),
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  height: 22,
                  child: Text(labels[_stars],
                      textAlign: TextAlign.center,
                      style: TextStyle(color: s.onSurface, fontWeight: FontWeight.w600)),
                ),
              ]),
            ),
            const SizedBox(height: 14),
            SurfaceCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(t('تفاصيل الحساب', 'Fare details'), style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                FareBreakdown(ride: r),
                const SizedBox(height: 12),
                _TripLine(ride: r),
              ]),
            ),
            const SizedBox(height: 20),
            FilledButton(
                onPressed: _busy ? null : _finish,
                child: Text(_stars == 0 ? t('تم', 'Done') : t('ابعت التقييم', 'Submit rating'))),
            const SizedBox(height: 4),
            TextButton.icon(
              onPressed: () => reportProblem(context, riderOf(r), rideId: r.id),
              icon: const Icon(Icons.flag_outlined),
              label: Text(t('بلّغ عن مشكلة في الرحلة', 'Report a problem with this trip')),
            ),
          ]),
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
      icon: Icon(Icons.shield, color: Theme.of(c).colorScheme.error, size: 36),
      title: Text(t('استغاثة', 'Emergency')),
      content: Text(t('هنبلّغ الإدارة فوراً بمكانك وبيانات الرحلة، وبعدين نتصل بالنجدة 122.',
          'We will alert the team right away with your location and trip details, then call the police on 122.')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('إلغاء', 'Cancel'))),
        FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: Theme.of(c).colorScheme.error, minimumSize: const Size(120, 44)),
          onPressed: () => Navigator.pop(c, true),
          child: Text(t('استغاثة', 'SOS')),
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

/// تفاصيل الحساب: الأجرة التقديرية والنهائية والخصم والرسوم.
class FareBreakdown extends StatelessWidget {
  final Ride ride;
  const FareBreakdown({super.key, required this.ride});
  @override
  Widget build(BuildContext context) {
    final r = ride;
    final s = Theme.of(context).colorScheme;
    Widget row(String a, String b, {bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Expanded(child: Text(a, style: TextStyle(color: bold ? s.onSurface : s.onSurfaceVariant))),
            Text(b, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w600)),
          ]),
        );
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: s.surfaceContainerHighest, borderRadius: BorderRadius.circular(14)),
      child: Column(children: [
        if (r.status == RideStatus.cancelled) ...[
          row(t('رسوم الإلغاء', 'Cancellation fee'), egp(r.cancelFee), bold: true),
        ] else ...[
          if (r.finalPrice != null && r.finalPrice != r.price) row(t('السعر التقديري', 'Estimate'), egp(r.price)),
          row(
              r.finalPrice == null ? t('الأجرة', 'Fare') : t('الأجرة الفعلية', 'Actual fare'),
              egp(r.charged)),
          if (r.finalDistanceM != null)
            row(t('المسافة والوقت', 'Distance & time'),
                '${(r.finalDistanceM! / 1000).toStringAsFixed(1)} ${t('كم', 'km')} · ${((r.finalDurationS ?? 0) / 60).ceil()} ${t('دقيقة', 'min')}'),
          if (r.discountUsed > 0)
            row(r.promo?.kind == 'coupon' ? t('خصم الكوبون ${r.promo!.code}', 'Coupon ${r.promo!.code}') : t('خصم الدعوة', 'Invite reward'),
                '− ${egp(r.discountUsed)}'),
          if (r.feeCarried > 0) row(t('رسوم إلغاء سابقة', 'Earlier cancellation fee'), '+ ${egp(r.feeCarried)}'),
          const Divider(height: 12),
          row(t('المطلوب كاش', 'Cash to pay'), egp(r.toPay), bold: true),
        ],
      ]),
    );
  }
}
