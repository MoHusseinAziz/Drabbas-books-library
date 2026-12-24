import 'dart:async';

import 'package:geolocator/geolocator.dart';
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
import '../common/chat_screen.dart';
import '../common/city_map.dart';
import '../common/brand.dart';
import '../common/theme.dart';
import '../rider/ride_tracking.dart' show vehicleIcon, FareBreakdown;
import '../rider/rider_account.dart' show confirmDeleteAccount, reportProblem;

class DriverHome extends StatefulWidget {
  final AppUser me;
  const DriverHome({super.key, required this.me});
  @override
  State<DriverHome> createState() => _DriverHomeState();
}

class _DriverHomeState extends State<DriverHome> {
  /// آخر رحلة شغالة، علشان لما تخلص نطلب من السواق يقيّم الراكب.
  Ride? _last;
  String? _toRate;

  @override
  Widget build(BuildContext context) {
    final me = widget.me;
    Widget out() => TextButton(onPressed: () => Repo.instance.signOut(), child: Text(t('خروج', 'Sign out')));
    switch (me.driverStatus) {
      case DriverStatus.pending:
      case null:
        return MessageScreen(
          icon: Icons.hourglass_top,
          title: t('طلبك بيتراجع', 'Your application is under review'),
          body: t(
              'الإدارة هتتواصل معاك على ${me.phone} علشان تشوف البطاقة والرخصة. '
                  'أول ما يوافقوا، الشاشة دي هتتغير لوحدها.',
              'The team will contact you on ${me.phone} to check your ID and licence. '
                  'Once approved, this screen will change by itself.'),
          action: out(),
        );
      case DriverStatus.blocked:
        return MessageScreen(
          icon: Icons.block,
          title: t('حسابك موقوف', 'Your account is suspended'),
          body: t('تواصل مع الإدارة لو فيه سوء فهم.', 'Contact the team if you think this is a mistake.'),
          action: out(),
        );
      case DriverStatus.approved:
        return StreamBuilder<Ride?>(
          stream: Repo.instance.watchMyActiveRideAsDriver(),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) return const LoadingScreen();
            final ride = snap.data;
            if (ride != null) {
              _last = ride;
              return DriverRideScreen(ride: ride);
            }
            final last = _last;
            _last = null;
            if (last != null && last.status == RideStatus.ongoing) _toRate = last.id;
            if (_toRate != null) {
              return RateRiderScreen(
                key: ValueKey(_toRate),
                rideId: _toRate!,
                onClose: () => setState(() => _toRate = null),
              );
            }
            return _DriverDashboard(me: me);
          },
        );
    }
  }
}

/// صافي السواق من رحلة واحدة.
int driverNet(Ride r) => switch (r.status) {
      RideStatus.completed => r.charged - r.commissionDue,
      RideStatus.cancelled => r.cancelFee,
      _ => 0,
    };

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
  StreamSubscription<List<Ride>>? _bookings;
  List<Ride> _myBookings = const [];

  /// الطلبات اللي السواق رفضها أو عدّى وقتها (بتختفي من عنده بس).
  final Set<String> _skipped = {};

  @override
  void initState() {
    super.initState();
    _bookings = Repo.instance.watchMyBookings().listen((l) {
      if (mounted) setState(() => _myBookings = l);
      Reminders.sync(l, asDriver: true);
    });
    if (Repo.instance.isDemo) return;
    LocationService.current().then((p) {
      if (mounted) setState(() => _pos = p);
    });
  }

  @override
  void dispose() {
    _bookings?.cancel();
    super.dispose();
  }

  double? _distanceTo(Ride r) =>
      _pos == null ? null : distanceMeters(_pos!.latitude, _pos!.longitude, r.pickup.lat, r.pickup.lng);

  Future<void> _accept(Ride r) async {
    setState(() => _accepting = r.id);
    try {
      final ok = await Repo.instance.acceptRide(r.id, widget.me);
      if (!ok && mounted) {
        showMsg(context, t('سواق تاني سبقك للطلب ده', 'Another driver took this request'));
        setState(() => _skipped.add(r.id));
      }
    } catch (_) {
      if (mounted) showMsg(context, t('محصلش قبول، جرّب تاني', 'Could not accept, try again'));
    } finally {
      if (mounted) setState(() => _accepting = null);
    }
  }

  void _openBookings() => Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => DriverBookingsScreen(me: widget.me, myPos: _pos)));

  @override
  Widget build(BuildContext context) {
    final me = widget.me;
    final s = Theme.of(context).colorScheme;
    return LedgerBuilder(
      driverUid: me.uid,
      builder: (context, prices, ledger, rides) {
        final debtBlocked = ledger.blocked(prices.debtLimit);
        final blocked = debtBlocked || me.licenseExpired;
        if (blocked && me.online) {
          WidgetsBinding.instance.addPostFrameCallback((_) => Repo.instance.setOnline(false));
        }
        final online = me.online && !blocked;
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final todayRides = rides.where((r) => (r.completedAt ?? r.createdAt ?? now).isAfter(today)).toList();
        final todayTrips = todayRides.where((r) => r.status == RideStatus.completed).length;
        final todayNet = todayRides.fold<int>(0, (a, r) => a + driverNet(r));
        final myPos = _pos == null ? null : LatLng(_pos!.latitude, _pos!.longitude);
        return Scaffold(
          body: Stack(
            children: [
              Positioned.fill(child: CityMap(car: online ? myPos : null, padding: const EdgeInsets.all(60))),
              // فوق: القايمة، الأرباح، الحالة
              Positioned(
                top: MediaQuery.of(context).padding.top + 12,
                left: 12,
                right: 12,
                child: Row(
                  children: [
                    MapButton(
                        icon: Icons.menu,
                        tooltip: t('القايمة', 'Menu'),
                        onTap: () => _showDriverMenu(context, me, prices, ledger, rides)),
                    const Spacer(),
                    Material(
                      color: qafMidnight,
                      shape: const StadiumBorder(),
                      elevation: 3,
                      child: InkWell(
                        customBorder: const StadiumBorder(),
                        onTap: () => _showEarnings(context, prices, ledger, rides),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                          child: Text(egp(todayNet),
                              style: const TextStyle(color: qafLime, fontSize: 20, fontWeight: FontWeight.w800)),
                        ),
                      ),
                    ),
                    const Spacer(),
                    Material(
                      color: s.surface,
                      shape: const StadiumBorder(),
                      elevation: 3,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          CircleAvatar(radius: 5, backgroundColor: online ? qafGreen : s.outline),
                          const SizedBox(width: 6),
                          Text(online ? t('متاح', 'Online') : t('مش متاح', 'Offline'),
                              style: const TextStyle(fontWeight: FontWeight.w700)),
                        ]),
                      ),
                    ),
                  ],
                ),
              ),
              Align(
                alignment: Alignment.bottomCenter,
                child: online
                    ? StreamBuilder<List<Ride>>(
                        stream: Repo.instance.watchOpenRequests(me.vehicle ?? Vehicle.economy),
                        builder: (context, snap) {
                          final list = [...?snap.data]..removeWhere((r) => _skipped.contains(r.id));
                          list.sort((a, b) => (_distanceTo(a) ?? 0).compareTo(_distanceTo(b) ?? 0));
                          if (list.isEmpty) {
                            return _OnlineIdle(
                              me: me,
                              bookings: _myBookings.length,
                              onBookings: _openBookings,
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
                        debtBlocked: debtBlocked,
                        owed: ledger.owed,
                        debtLimit: prices.debtLimit,
                        todayTrips: todayTrips,
                        todayNet: todayNet,
                        bookings: _myBookings.length,
                        onBookings: _openBookings,
                        onGo: blocked ? null : () => Repo.instance.setOnline(true),
                        onEarnings: () => _showEarnings(context, prices, ledger, rides),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showEarnings(BuildContext context, PriceTable prices, DriverLedger ledger, List<Ride> rides) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(t('أرباحي', 'My earnings'), style: displayStyle(c, size: 22)),
              const SizedBox(height: 12),
              EarningsCard(prices: prices, ledger: ledger, rides: rides),
            ],
          ),
        ),
      ),
    );
  }

  void _showDriverMenu(BuildContext context, AppUser me, PriceTable prices, DriverLedger ledger, List<Ride> rides) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      builder: (c) {
        final s = Theme.of(c).colorScheme;
        final exp = me.licenseExpiry;
        final licWarn = me.licenseExpired || me.licenseExpiringSoon;
        void go(VoidCallback f) {
          Navigator.pop(c);
          f();
        }

        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * .9),
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ClipRRect(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
                child: Container(
                  color: qafMidnight,
                  child: Stack(children: [
                    Positioned.fill(child: CustomPaint(painter: CityPatternPainter(rtl: !isEnglish))),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
                      child: Column(children: [
                        Container(
                            width: 40,
                            height: 4,
                            decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: .3), borderRadius: BorderRadius.circular(2))),
                        const SizedBox(height: 14),
                        Row(children: [
                          InitialAvatar(me.name, radius: 28, onDark: true),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(me.name,
                                  style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
                              Text(
                                  [me.vehicle?.label, me.carModel, me.carColor]
                                      .whereType<String>()
                                      .where((x) => x.isNotEmpty)
                                      .join(' · '),
                                  style: TextStyle(color: Colors.white.withValues(alpha: .7), fontSize: 13)),
                            ]),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(99)),
                            child: DefaultTextStyle.merge(
                                style: const TextStyle(color: qafInk), child: ScoreChip(me.rating)),
                          ),
                        ]),
                        if ((me.plate ?? '').isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Align(alignment: AlignmentDirectional.centerStart, child: EgyptPlate(me.plate!)),
                        ],
                      ]),
                    ),
                  ]),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  MenuGroup(children: [
                    MenuRow(
                      icon: Icons.event_note,
                      title: t('الحجوزات', 'Bookings'),
                      subtitle: t('${_myBookings.length} حجز مأكّد', '${_myBookings.length} confirmed'),
                      onTap: () => go(_openBookings),
                    ),
                    MenuRow(
                      icon: Icons.account_balance_wallet_outlined,
                      title: t('أرباحي والعمولة', 'Earnings & commission'),
                      subtitle: ledger.owed > 0
                          ? t('عليك ${ledger.owed} ج للتطبيق', 'You owe EGP ${ledger.owed}')
                          : t('مفيش مديونية', 'Nothing owed'),
                      onTap: () => go(() => _showEarnings(context, prices, ledger, rides)),
                    ),
                    MenuRow(
                      icon: Icons.badge_outlined,
                      color: licWarn ? s.error : null,
                      title: t('الرخصة', 'Licence'),
                      subtitle: exp == null
                          ? t('مفيش تاريخ انتهاء متسجل', 'No expiry date saved')
                          : '${me.licenseExpired ? t('انتهت', 'Expired') : t('بتنتهي', 'Expires')} ${exp.day}/${exp.month}/${exp.year}',
                      trailing: TextButton(onPressed: () => go(() => renewLicense(context)), child: Text(t('تحديث', 'Update'))),
                      onTap: () => go(() => renewLicense(context)),
                    ),
                  ]),
                  const SizedBox(height: 14),
                  MenuGroup(children: [
                    MenuRow(
                      icon: Icons.translate,
                      title: t('اللغة', 'Language'),
                      subtitle: isEnglish ? 'English' : 'العربية',
                      onTap: () => go(() => setAppLang(isEnglish ? 'ar' : 'en')),
                    ),
                    MenuRow(
                      icon: Icons.support_agent,
                      title: t('المساعدة والبلاغات', 'Help & reports'),
                      onTap: () => go(() => reportProblem(context, me)),
                    ),
                    MenuRow(
                      icon: Icons.privacy_tip_outlined,
                      title: t('الخصوصية والشروط', 'Privacy & terms'),
                      onTap: () => openSite('privacy.html'),
                    ),
                  ]),
                  const SizedBox(height: 14),
                  MenuGroup(children: [
                    MenuRow(
                      icon: Icons.logout,
                      title: t('خروج', 'Sign out'),
                      onTap: () async {
                        Navigator.pop(c);
                        await Repo.instance.setOnline(false);
                        await Repo.instance.signOut();
                      },
                    ),
                    MenuRow(
                      icon: Icons.delete_forever,
                      color: s.error,
                      title: t('حذف الحساب', 'Delete account'),
                      onTap: () => go(() => confirmDeleteAccount(context)),
                    ),
                  ]),
                  const SizedBox(height: 14),
                  const LegalLinks(),
                  SizedBox(height: MediaQuery.of(c).padding.bottom),
                ]),
              ),
            ]),
          ),
        );
      },
    );
  }
}

/// السواق بيسجل تاريخ انتهاء الرخصة الجديدة بعد التجديد.
Future<void> renewLicense(BuildContext context) async {
  final now = DateTime.now();
  final d = await showDatePicker(
    context: context,
    initialDate: now.add(const Duration(days: 365)),
    firstDate: now.add(const Duration(days: 1)),
    lastDate: now.add(const Duration(days: 365 * 10)),
    helpText: t('تاريخ انتهاء الرخصة الجديدة', 'New licence expiry date'),
  );
  if (d == null || !context.mounted) return;
  try {
    await Repo.instance.updateLicenseExpiry(d);
    if (context.mounted) {
      showMsg(context, t('اتسجل. الإدارة ممكن تطلب تشوف الرخصة الجديدة.', 'Saved. The team may ask to see the new licence.'));
    }
  } catch (_) {
    if (context.mounted) showMsg(context, t('محصلش، اتأكد من النت', 'Failed, check your connection'));
  }
}

Widget _sheet(BuildContext context, List<Widget> children, {EdgeInsets? padding}) => Material(
      color: Theme.of(context).colorScheme.surface,
      elevation: 16,
      shadowColor: Colors.black45,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: padding ?? const EdgeInsets.fromLTRB(18, 10, 18, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        ),
      ),
    );

/// شريط كحلي فيه أرقام النهارده.
Widget _statsStrip(BuildContext context, List<(IconData, String, String)> items) => ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Container(
        color: qafMidnight,
        child: Stack(children: [
          Positioned.fill(child: CustomPaint(painter: CityPatternPainter(rtl: !isEnglish))),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
            child: IntrinsicHeight(
              child: Row(children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0) VerticalDivider(width: 1, color: Colors.white.withValues(alpha: .14)),
                  Expanded(
                    child: Column(children: [
                      Icon(items[i].$1, size: 18, color: qafLime),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(items[i].$2,
                            style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                      ),
                      Text(items[i].$3,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white.withValues(alpha: .7), fontSize: 12)),
                    ]),
                  ),
                ],
              ]),
            ),
          ),
        ]),
      ),
    );

class _Offline extends StatelessWidget {
  final AppUser me;
  final bool debtBlocked;
  final int owed;
  final int debtLimit;
  final int todayTrips;
  final int todayNet;
  final int bookings;
  final VoidCallback onBookings;
  final VoidCallback? onGo;
  final VoidCallback onEarnings;
  const _Offline({
    required this.me,
    required this.debtBlocked,
    required this.owed,
    required this.debtLimit,
    required this.todayTrips,
    required this.todayNet,
    required this.bookings,
    required this.onBookings,
    required this.onGo,
    required this.onEarnings,
  });

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final go = Material(
      color: onGo == null ? s.outline : qafLime,
      shape: CircleBorder(side: BorderSide(color: s.surface, width: 6)),
      elevation: 10,
      shadowColor: qafLime,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onGo,
        child: SizedBox(
          width: 84,
          height: 84,
          child: Center(
            child: Text(t('ابدأ', 'GO'),
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: qafMidnight)),
          ),
        ),
      ),
    );
    final (title, body) = me.licenseExpired
        ? (
            t('رخصتك انتهت', 'Your licence has expired'),
            t('جدّد الرخصة وسجّل التاريخ الجديد علشان ترجع تستقبل طلبات.',
                'Renew your licence and enter the new date to receive requests again.')
          )
        : debtBlocked
            ? (
                t('متوقف بسبب المديونية', 'Paused: balance due'),
                t('عليك $owed جنيه للتطبيق (الحد $debtLimit). سدّد للإدارة علشان ترجع تشتغل.',
                    'You owe EGP $owed (limit $debtLimit). Settle with the team to start again.')
              )
            : (
                t('انت مش متاح', 'You are offline'),
                t('دوس "ابدأ" علشان طلبات ${me.vehicle?.label ?? ''} توصلك.',
                    'Tap "GO" to receive ${me.vehicle?.label ?? ''} requests.')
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
            Text(title, textAlign: TextAlign.center, style: displayStyle(context, size: 22)),
            const SizedBox(height: 2),
            Text(body,
                textAlign: TextAlign.center,
                style: TextStyle(color: onGo == null ? s.error : s.onSurfaceVariant)),
            if (me.licenseExpired)
              Center(
                child: TextButton.icon(
                  onPressed: () => renewLicense(context),
                  icon: const Icon(Icons.badge_outlined),
                  label: Text(t('جدّدت الرخصة', 'I renewed my licence')),
                ),
              )
            else if (me.licenseExpiringSoon)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Material(
                  color: s.errorContainer.withValues(alpha: .6),
                  borderRadius: BorderRadius.circular(16),
                  child: ListTile(
                    dense: true,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    leading: Icon(Icons.warning_amber_rounded, color: s.onErrorContainer),
                    title: Text(
                        t('رخصتك بتنتهي ${fmtDay(me.licenseExpiry!)}', 'Your licence expires ${fmtDay(me.licenseExpiry!)}'),
                        style: TextStyle(color: s.onErrorContainer, fontWeight: FontWeight.w700)),
                    trailing: TextButton(onPressed: () => renewLicense(context), child: Text(t('جدّدت', 'Renewed'))),
                  ),
                ),
              ),
            const SizedBox(height: 14),
            _statsStrip(context, [
              (Icons.route_rounded, '$todayTrips', t('رحلات النهارده', 'Trips today')),
              (Icons.payments_outlined, egp(todayNet), t('صافي النهارده', 'Net today')),
              (Icons.star_rounded, me.rating == null ? '—' : me.rating!.toStringAsFixed(1), t('تقييمك', 'Rating')),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onBookings,
                  icon: const Icon(Icons.event_note, size: 18),
                  label: Text(bookings == 0 ? t('الحجوزات', 'Bookings') : t('الحجوزات ($bookings)', 'Bookings ($bookings)')),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onEarnings,
                  icon: const Icon(Icons.account_balance_wallet_outlined, size: 18),
                  label: Text(t('أرباحي', 'Earnings')),
                ),
              ),
            ]),
          ]),
        ),
        go,
      ],
    );
  }
}

class _OnlineIdle extends StatelessWidget {
  final AppUser me;
  final int bookings;
  final VoidCallback onBookings;
  final VoidCallback onStop;
  const _OnlineIdle({required this.me, required this.bookings, required this.onBookings, required this.onStop});
  @override
  Widget build(BuildContext context) => _sheet(context, [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t('بتدوّر على طلبات...', 'Looking for requests...'), style: displayStyle(context, size: 21)),
              Text('${me.vehicle?.label ?? ''} · ${me.carModel ?? ''}',
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ]),
          ),
          Material(
            color: Theme.of(context).colorScheme.error,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onStop,
              child: SizedBox(
                width: 58,
                height: 58,
                child: Center(
                  child: Text(t('وقف', 'Stop'),
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                ),
              ),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        ClipRRect(borderRadius: BorderRadius.circular(4), child: const LinearProgressIndicator(minHeight: 5)),
        const SizedBox(height: 10),
        Text(
          t('خلي التطبيق مفتوح علشان الطلبات توصلك ومكانك يتحدث.',
              'Keep the app open so requests reach you and your location stays updated.'),
          style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 6),
        OutlinedButton.icon(
          onPressed: onBookings,
          icon: const Icon(Icons.event_note, size: 18),
          label: Text(bookings == 0 ? t('حجوزات لمواعيد جاية', 'Scheduled trips') : t('$bookings حجز مأكّد · شوف الحجوزات', '$bookings booked · see bookings')),
        ),
      ]);
}

/// خط "من ← إلى" للسواق.
Widget _route(BuildContext context, Ride r) {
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
          Text(r.pickup.name, style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text(r.dropoff.name, style: const TextStyle(fontWeight: FontWeight.w700)),
        ]),
      ),
    ]),
  );
}

/// سطر الفلوس اللي السواق هيحصّلها كاش (لو فيها خصم أو رسوم قديمة).
String _cashNote(Ride r) {
  final parts = <String>[];
  if (r.discountUsed > 0) parts.add(t('خصم ${r.discountUsed} على التطبيق', '${r.discountUsed} discount paid by the app'));
  if (r.feeCarried > 0) parts.add(t('+${r.feeCarried} رسوم إلغاء قديمة', '+${r.feeCarried} old cancellation fee'));
  return parts.join(' · ');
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

class _OfferCardState extends State<_OfferCard> with SingleTickerProviderStateMixin {
  static const _seconds = 15;
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: _seconds))
    ..forward()
    ..addStatusListener((st) {
      if (st == AnimationStatus.completed && !widget.accepting) widget.onSkip();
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
    final trip = r.distanceM > 0 ? '${(r.distanceM / 1000).toStringAsFixed(1)} ${t('كم', 'km')}' : '';
    final away = widget.distanceM == null
        ? null
        : t('${(widget.distanceM! / 1000).toStringAsFixed(1)} كم منك', '${(widget.distanceM! / 1000).toStringAsFixed(1)} km away');
    final note = _cashNote(r);
    return _sheet(context, [
      Row(children: [
        SizedBox(
          width: 74,
          height: 74,
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, _) => Stack(alignment: Alignment.center, children: [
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
              Text('${(_seconds * (1 - _c.value)).ceil()}',
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            ]),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(egp(r.price), style: displayStyle(context, size: 30)),
            Row(children: [
              Icon(vehicleIcon(r.vehicle), size: 16, color: s.onSurfaceVariant),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  [r.vehicle.label, t('كاش', 'Cash'), trip, ?away].where((x) => x.isNotEmpty).join(' · '),
                  style: TextStyle(color: s.onSurfaceVariant, fontSize: 13),
                ),
              ),
            ]),
            const SizedBox(height: 2),
            Row(children: [
              Text(t('الراكب', 'Rider'), style: TextStyle(color: s.onSurfaceVariant, fontSize: 13)),
              const SizedBox(width: 6),
              ScoreChip(r.riderScore.avg),
            ]),
          ]),
        ),
      ]),
      if (note.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(t('تحصّل كاش ${egp(r.toPay)} · $note', 'Collect ${egp(r.toPay)} cash · $note'),
              style: TextStyle(fontSize: 12.5, color: s.onSurfaceVariant)),
        ),
      const SizedBox(height: 12),
      _route(context, r),
      if (widget.more > 0)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(t('و${widget.more} طلب تاني مستني', 'and ${widget.more} more waiting'),
              style: TextStyle(fontSize: 12, color: s.onSurfaceVariant)),
        ),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(54)),
            onPressed: widget.accepting ? null : widget.onSkip,
            child: Text(t('رفض', 'Decline')),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          flex: 2,
          child: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: qafLime, foregroundColor: qafMidnight),
            onPressed: widget.accepting ? null : widget.onAccept,
            child: Text(widget.accepting ? t('جاري القبول...', 'Accepting...') : t('قبول', 'Accept')),
          ),
        ),
      ]),
    ]);
  }
}

// ======================= الحجوزات =======================
/// حجوزات السواق: اللي أكّدها، واللي مفتوحة لفئته.
class DriverBookingsScreen extends StatefulWidget {
  final AppUser me;
  final Position? myPos;
  const DriverBookingsScreen({super.key, required this.me, this.myPos});
  @override
  State<DriverBookingsScreen> createState() => _DriverBookingsScreenState();
}

class _DriverBookingsScreenState extends State<DriverBookingsScreen> {
  String? _busy;
  late final Timer _tick = Timer.periodic(const Duration(seconds: 30), (_) {
    if (mounted) setState(() {});
  });

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  Future<void> _run(String id, Future<void> Function() f) async {
    setState(() => _busy = id);
    try {
      await f();
    } catch (_) {
      if (mounted) showMsg(context, t('محصلش، اتأكد من النت وجرّب تاني', 'Failed. Check your connection and try again'));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Widget _card(Ride r, {required bool mine}) {
    final s = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final startable = mine && bookingStartable(r, now);
    final busy = _busy == r.id;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.event, color: s.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(fmtDayTime(r.scheduledAt ?? now),
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            ),
            Text(egp(r.price), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          ]),
          const SizedBox(height: 4),
          Row(children: [
            Text('${r.riderName.split(' ').first} · ${r.vehicle.label}', style: TextStyle(color: s.onSurfaceVariant)),
            const SizedBox(width: 6),
            ScoreChip(r.riderScore.avg),
          ]),
          const SizedBox(height: 8),
          _route(context, r),
          const SizedBox(height: 8),
          if (!mine)
            FilledButton(
              onPressed: busy
                  ? null
                  : () => _run(r.id, () async {
                        final ok = await Repo.instance.bookRide(r.id, widget.me);
                        if (!ok && mounted) showMsg(context, t('سواق تاني أكّد الحجز ده', 'Another driver booked this'));
                        if (ok && mounted) {
                          showMsg(context, t('اتأكد الحجز. هنفكرك قبلها بنص ساعة.', 'Booked. We will remind you 30 minutes before.'));
                        }
                      }),
              child: Text(t('أكّد الحجز', 'Confirm booking')),
            )
          else
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(foregroundColor: s.error),
                  onPressed: busy
                      ? null
                      : () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (c) => AlertDialog(
                              title: Text(t('تعتذر عن الحجز؟', 'Give up this booking?')),
                              content: Text(t('الحجز هيرجع مفتوح لسواقين تانيين.', 'The booking goes back to other drivers.')),
                              actions: [
                                TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('لا', 'No'))),
                                TextButton(onPressed: () => Navigator.pop(c, true), child: Text(t('أيوه', 'Yes'))),
                              ],
                            ),
                          );
                          if (ok == true) await _run(r.id, () => Repo.instance.unbookRide(r));
                        },
                  child: Text(t('اعتذار', 'Give up')),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: FilledButton(
                  onPressed: busy || !startable
                      ? null
                      : () => _run(r.id, () async {
                            await Repo.instance.startBooked(r);
                            if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
                          }),
                  child: Text(startable
                      ? t('اتحرك للراكب', 'Head to rider')
                      : t('تقدر تبدأ قبلها بـ 45 دقيقة', 'Start 45 min before')),
                ),
              ),
            ]),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: BrandAppBar(
          title: t('الحجوزات', 'Bookings'), subtitle: t('مشاوير لمواعيد جاية', 'Trips booked for later')),
      body: StreamBuilder<List<Ride>>(
        stream: Repo.instance.watchMyBookings(),
        builder: (context, mineSnap) => StreamBuilder<List<Ride>>(
          stream: Repo.instance.watchScheduledRequests(widget.me.vehicle ?? Vehicle.economy),
          builder: (context, openSnap) {
            final mine = mineSnap.data ?? const <Ride>[];
            final open = openSnap.data ?? const <Ride>[];
            return ListView(padding: const EdgeInsets.all(16), children: [
              Text(t('حجوزاتي', 'My bookings'), style: displayStyle(context, size: 19)),
              const SizedBox(height: 8),
              if (mine.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(t('لسه ماأكدتش أي حجز.', 'You have not confirmed any booking yet.'),
                      style: TextStyle(color: s.onSurfaceVariant)),
                ),
              for (final r in mine) _card(r, mine: true),
              const SizedBox(height: 8),
              Text(t('حجوزات مفتوحة لـ ${widget.me.vehicle?.label ?? ''}', 'Open bookings for ${widget.me.vehicle?.label ?? ''}'),
                  style: displayStyle(context, size: 19)),
              const SizedBox(height: 8),
              if (open.isEmpty)
                Text(t('مفيش حجوزات مفتوحة دلوقتي.', 'No open bookings right now.'),
                    style: TextStyle(color: s.onSurfaceVariant)),
              for (final r in open) _card(r, mine: false),
              const SizedBox(height: 8),
              Text(
                t('لو أكدت حجز لازم تلتزم بيه. لو ظرفك اتغير اعتذر بدري علشان سواق تاني ياخده.',
                    'If you confirm a booking, keep it. If plans change, give it up early so another driver can take it.'),
                style: TextStyle(fontSize: 12.5, color: s.onSurfaceVariant),
              ),
            ]);
          },
        ),
      ),
    );
  }
}

// ======================= الحساب =======================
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
        stream: Repo.instance.watchDriverRides(driverUid),
        builder: (context, r) => StreamBuilder<List<Settlement>>(
          stream: Repo.instance.watchSettlements(driverUid),
          builder: (context, st) {
            final prices = p.data ?? const PriceTable();
            final rides = r.data ?? const <Ride>[];
            return builder(context, prices, ledgerFrom(driverUid, rides, st.data ?? const []), rides);
          },
        ),
      ),
    );
  }
}

/// أرباح السواق: النهارده، الأسبوع، واللي عليه للتطبيق.
class EarningsCard extends StatelessWidget {
  final PriceTable prices;
  final DriverLedger ledger;
  final List<Ride> rides;
  const EarningsCard({super.key, required this.prices, required this.ledger, required this.rides});

  @override
  Widget build(BuildContext context) {
    final txt = Theme.of(context).textTheme;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final week = today.subtract(const Duration(days: 6));
    DateTime at(Ride r) => r.completedAt ?? r.createdAt ?? now;
    int net(Iterable<Ride> rs) => rs.fold(0, (a, r) => a + driverNet(r));
    int trips(Iterable<Ride> rs) => rs.where((r) => r.status == RideStatus.completed).length;
    final todayRides = rides.where((r) => at(r).isAfter(today));
    final weekRides = rides.where((r) => at(r).isAfter(week));
    final owed = ledger.owed;
    final warn = owed > prices.debtLimit * 0.8;
    Widget gap() => const SizedBox(width: 10, height: 10);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
            child: StatTile(
                highlight: true,
                icon: Icons.today_rounded,
                value: egp(net(todayRides)),
                label: t('النهارده · ${trips(todayRides)} رحلة', 'Today · ${trips(todayRides)} trips'))),
        gap(),
        Expanded(
            child: StatTile(
                icon: Icons.date_range_rounded,
                value: egp(net(weekRides)),
                label: t('آخر 7 أيام · ${trips(weekRides)} رحلة', 'Last 7 days · ${trips(weekRides)} trips'))),
      ]),
      gap(),
      Row(children: [
        Expanded(
          child: StatTile(
            icon: owed >= 0 ? Icons.call_made_rounded : Icons.call_received_rounded,
            accent: warn ? Theme.of(context).colorScheme.error : null,
            value: egp(owed.abs()),
            label: owed >= 0 ? t('عليك للتطبيق', 'You owe the app') : t('ليك عند التطبيق', 'The app owes you'),
          ),
        ),
        gap(),
        Expanded(
            child: StatTile(icon: Icons.task_alt_rounded, value: egp(ledger.settled), label: t('سدّدت', 'Settled'))),
      ]),
      const SizedBox(height: 10),
      if (ledger.discounts > 0 || ledger.feeCredits > 0 || ledger.feesCollected > 0)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Text(
            [
              if (ledger.discounts > 0)
                t('خصومات اتخصمت من عمولتك: ${ledger.discounts} ج', 'Discounts credited to you: EGP ${ledger.discounts}'),
              if (ledger.feeCredits > 0)
                t('رسوم إلغاء ليك: ${ledger.feeCredits} ج', 'Cancellation fees for you: EGP ${ledger.feeCredits}'),
              if (ledger.feesCollected > 0)
                t('رسوم حصّلتها لسواقين تانيين: ${ledger.feesCollected} ج',
                    'Fees you collected for other drivers: EGP ${ledger.feesCollected}'),
            ].join('\n'),
            style: txt.bodySmall,
          ),
        ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Text(
          t(
              'العمولة ${prices.commissionPercent}% من كل رحلة كاش. الخصومات على التطبيق وبتتخصم من اللي عليك. '
                  'لو اللي عليك عدّى ${prices.debtLimit} جنيه هتتوقف عن استقبال الطلبات لحد ما تسدّد.',
              'Commission is ${prices.commissionPercent}% of each cash trip. Discounts are paid by the app and deducted from what you owe. '
                  'If you owe more than EGP ${prices.debtLimit} you stop receiving requests until you settle.'),
          style: txt.bodySmall,
        ),
      ),
    ]);
  }
}

// ======================= أثناء الرحلة =======================
/// شاشة السواق أثناء الرحلة. بتبعت موقعه كل ما يتحرك علشان الراكب يتابعه،
/// وبتحسب المسافة الفعلية وهي ماشية علشان السعر النهائي.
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
  double _meters = 0;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted && widget.ride.status == RideStatus.arrived) setState(() {});
    });
    if (Repo.instance.isDemo) return; // في العرض العربية بتتحرك لوحدها
    _sub = LocationService.track().listen((p) {
      final here = LatLng(p.latitude, p.longitude);
      final prev = _me;
      // المسافة الفعلية بتتحسب بس والراكب راكب، ونهمل القفزات الغريبة في الـ GPS.
      if (prev != null && widget.ride.status == RideStatus.ongoing) {
        final d = distanceMeters(prev.latitude, prev.longitude, here.latitude, here.longitude);
        if (d < 500) _meters += d;
      }
      setState(() => _me = here);
      Repo.instance
          .updateDriverLocation(widget.ride.id, p.latitude, p.longitude, shareToken: widget.ride.shareToken)
          .catchError((_) {});
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() f) async {
    setState(() => _busy = true);
    try {
      await f();
    } catch (_) {
      if (mounted) showMsg(context, t('محصلش، اتأكد من النت', 'Failed, check your connection'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _next(RideStatus next) async {
    final r = widget.ride;
    if (next == RideStatus.completed) {
      await _run(() => Repo.instance.completeRide(r, _meters.round()));
    } else {
      await _run(() => Repo.instance.setRideStatus(r.id, next, shareToken: r.shareToken));
    }
  }

  Future<void> _cancel({required bool noShow}) async {
    final r = widget.ride;
    PriceTable prices = const PriceTable();
    try {
      prices = await Repo.instance.watchPrices().first;
    } catch (_) {}
    final fee = noShow ? cancelFeeFor(r, Actor.driver, prices, DateTime.now()) : 0;
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(noShow ? t('الراكب مجاش؟', 'Rider did not show up?') : t('تلغي الرحلة؟', 'Cancel this trip?')),
        content: Text(noShow
            ? t('هنلغي الرحلة${fee > 0 ? '، و$fee ج رسوم الإلغاء هتتحسب لك في حسابك' : ''}.',
                'We will cancel the trip${fee > 0 ? ' and credit you the EGP $fee cancellation fee' : ''}.')
            : t('الطلب هيتلغي عند الراكب ويطلب تاني. الإلغاء الكتير بيأثر على حسابك.',
                'The rider will need to request again. Frequent cancelling affects your account.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('لا', 'No'))),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text(t('أيوه، ألغي', 'Yes, cancel'))),
        ],
      ),
    );
    if (ok != true) return;
    await _run(() => Repo.instance.cancelRide(r, by: Actor.driver, fee: fee));
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.ride;
    final s = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final car = _me ?? (r.driverLat == null ? null : LatLng(r.driverLat!, r.driverLng!));
    final goingTo = r.status == RideStatus.ongoing ? r.dropoff : r.pickup;
    final eta = car == null ? null : Routing.estimate(car, LatLng(goingTo.lat, goingTo.lng)).minutes;
    final waited = r.arrivedAt == null ? 0 : now.difference(r.arrivedAt!).inMinutes;
    final (title, sub, button, next) = switch (r.status) {
      RideStatus.accepted => (
          t('رايح للراكب', 'Heading to rider'),
          t('استلم من ${r.pickup.name}', 'Pick up at ${r.pickup.name}'),
          t('وصلت مكان الراكب', 'I have arrived'),
          RideStatus.arrived,
        ),
      RideStatus.arrived => (
          t('مستني الراكب', 'Waiting for rider'),
          t('مستني من $waited دقيقة · أول ما يركب ابدأ الرحلة', 'Waiting $waited min · start when they get in'),
          t('الراكب ركب، ابدأ الرحلة', 'Rider is in, start trip'),
          RideStatus.ongoing,
        ),
      _ => (
          t('في الطريق لـ ${r.dropoff.name}', 'Heading to ${r.dropoff.name}'),
          t('حوالي ${egp(r.toPay)} كاش · السعر النهائي بالمسافة والوقت', 'About ${egp(r.toPay)} cash · final fare by distance & time'),
          t('وصلنا، إنهاء الرحلة', 'Arrived, end trip'),
          RideStatus.completed,
        ),
    };
    final buttonColor = switch (next) {
      RideStatus.ongoing => qafLime,
      RideStatus.completed => s.error,
      _ => qafMidnight,
    };
    final first = r.riderName.split(' ').first;
    final note = _cashNote(r);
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
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.navigation, color: qafLime, size: 20),
                    const SizedBox(width: 6),
                    Text(t('الملاحة', 'Navigate'),
                        style: const TextStyle(color: qafIvory, fontWeight: FontWeight.w700)),
                  ]),
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: _sheet(context, [
              const SheetHandle(),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: displayStyle(context, size: 22)),
                    Text(sub, style: TextStyle(color: s.onSurfaceVariant)),
                  ]),
                ),
                if (eta != null && r.status != RideStatus.arrived)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(color: qafMidnight, borderRadius: BorderRadius.circular(12)),
                    child: Column(children: [
                      Text('$eta',
                          style: const TextStyle(color: qafLime, fontSize: 20, fontWeight: FontWeight.w800, height: 1.1)),
                      Text(t('دقيقة', 'min'), style: const TextStyle(color: qafIvory, fontSize: 11)),
                    ]),
                  ),
              ]),
              const SizedBox(height: 14),
              Row(children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: s.surfaceContainerHighest,
                  child: Text(first.isEmpty ? '?' : first.characters.first,
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: s.onSurface)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Flexible(
                        child: Text(r.riderName,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                      ),
                      const SizedBox(width: 6),
                      ScoreChip(r.riderScore.avg),
                    ]),
                    Text('${r.vehicle.label} · ${egp(r.toPay)} ${t('كاش', 'cash')}',
                        style: TextStyle(color: s.onSurfaceVariant, fontSize: 13)),
                  ]),
                ),
                IconButton.filledTonal(
                  tooltip: t('رسالة', 'Message'),
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) =>
                          ChatScreen(rideId: r.id, otherName: first, quickReplies: ChatScreen.driverReplies))),
                  icon: const Icon(Icons.chat_bubble_outline),
                ),
                const SizedBox(width: 4),
                IconButton.filledTonal(
                  tooltip: t('اتصال', 'Call'),
                  onPressed: () => callNumber(context, r.riderPhone),
                  icon: const Icon(Icons.call),
                ),
              ]),
              if (note.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(note, style: TextStyle(fontSize: 12.5, color: s.onSurfaceVariant)),
                ),
              const SizedBox(height: 14),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: buttonColor,
                  foregroundColor: buttonColor == qafLime ? qafMidnight : Colors.white,
                  minimumSize: const Size.fromHeight(58),
                ),
                onPressed: _busy ? null : () => _next(next),
                child: Text(button, style: const TextStyle(fontSize: 18)),
              ),
              if (r.status == RideStatus.accepted)
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: s.error),
                  onPressed: _busy ? null : () => _cancel(noShow: false),
                  child: Text(t('مش هقدر أوصل، إلغاء', 'I cannot make it, cancel')),
                ),
              if (r.status == RideStatus.arrived)
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: s.error),
                  onPressed: _busy || !driverMayCancelNoShow(r, now) ? null : () => _cancel(noShow: true),
                  child: Text(driverMayCancelNoShow(r, now)
                      ? t('الراكب مجاش، إلغاء', 'Rider no-show, cancel')
                      : t('تقدر تلغي لو الراكب مجاش بعد ${PriceTable.noShowMinutes} دقايق',
                          'You can cancel for a no-show after ${PriceTable.noShowMinutes} minutes')),
                ),
            ]),
          ),
        ],
      ),
    );
  }
}

// ======================= بعد الرحلة =======================
/// السواق بيشوف الحساب النهائي ويقيّم الراكب.
class RateRiderScreen extends StatefulWidget {
  final String rideId;
  final VoidCallback onClose;
  const RateRiderScreen({super.key, required this.rideId, required this.onClose});
  @override
  State<RateRiderScreen> createState() => _RateRiderScreenState();
}

class _RateRiderScreenState extends State<RateRiderScreen> {
  int _stars = 0;
  bool _busy = false;

  Future<void> _finish(Ride r) async {
    setState(() => _busy = true);
    if (_stars > 0) {
      try {
        await Repo.instance.rateRider(r, _stars);
      } catch (_) {/* التقييم مش أساسي */}
    }
    widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return StreamBuilder<Ride?>(
      stream: Repo.instance.watchRide(widget.rideId),
      builder: (context, snap) {
        final r = snap.data;
        if (r == null) return const LoadingScreen();
        if (r.status != RideStatus.completed) {
          WidgetsBinding.instance.addPostFrameCallback((_) => widget.onClose());
          return const LoadingScreen();
        }
        final first = r.riderName.split(' ').first;
        return Scaffold(
          body: ListView(padding: EdgeInsets.zero, children: [
            BrandHeader(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 30),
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
                Text(t('الرحلة خلصت', 'Trip completed'),
                    style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w700)),
                Text(egp(r.toPay),
                    style: const TextStyle(fontSize: 46, fontWeight: FontWeight.w800, color: qafLime, height: 1.15)),
                Container(
                  margin: const EdgeInsets.only(top: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .1), borderRadius: BorderRadius.circular(99)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.payments_outlined, size: 18, color: qafLime),
                    const SizedBox(width: 8),
                    Text(t('حصّل المبلغ ده كاش من $first', 'Collect this in cash from $first'),
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                  ]),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SurfaceCard(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
                  child: Column(children: [
                    InitialAvatar(r.riderName, radius: 28),
                    const SizedBox(height: 10),
                    Text(t('الراكب كان عامل إزاي؟', 'How was the rider?'),
                        textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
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
                          icon: Icon(i < _stars ? Icons.star_rounded : Icons.star_outline_rounded,
                              color: i < _stars ? const Color(0xFFF5B301) : s.outlineVariant),
                        ),
                      ),
                    ),
                  ]),
                ),
                const SizedBox(height: 14),
                SurfaceCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(t('تفاصيل الحساب', 'Fare details'), style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 10),
                    FareBreakdown(ride: r),
                  ]),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _busy ? null : () => _finish(r),
                  child: Text(_stars == 0 ? t('تم', 'Done') : t('ابعت التقييم', 'Submit rating')),
                ),
                const SizedBox(height: 4),
                TextButton.icon(
                  onPressed: () => reportProblem(
                      context,
                      AppUser(uid: r.driverId ?? '', name: r.driverName ?? '', phone: r.driverPhone ?? '', role: Role.driver),
                      rideId: r.id),
                  icon: const Icon(Icons.flag_outlined),
                  label: Text(t('بلّغ عن مشكلة مع الراكب', 'Report a problem with the rider')),
                ),
              ]),
            ),
          ]),
        );
      },
    );
  }
}
