import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/i18n.dart';
import '../../core/models.dart';
import '../../core/pricing.dart';
import '../../data/repo.dart';
import '../common/brand.dart';
import '../common/city_map.dart';
import '../common/theme.dart';
import '../driver/driver_home.dart' show LedgerBuilder, driverNet;

/// لوحة التحكم: تفتح من الموبايل أو من الكمبيوتر (نسخة الويب).
/// المدير بيشوف كل حاجة؛ الموظف بيشوف التشغيل اليومي بس.
class AdminHome extends StatelessWidget {
  final AppUser me;
  const AdminHome({super.key, required this.me});

  bool get _admin => me.role == Role.admin;

  @override
  Widget build(BuildContext context) {
    final tabs = <(Widget, Widget)>[
      (Tab(text: t('نظرة عامة', 'Overview')), const _Overview()),
      (Tab(text: t('السواقين', 'Drivers')), _Drivers(admin: _admin)),
      (Tab(text: t('الركاب', 'Riders')), _Riders(admin: _admin)),
      (Tab(text: t('الرحلات', 'Trips')), const _Rides()),
      (
        Tab(
          child: StreamBuilder<List<Report>>(
            stream: Repo.instance.watchReports(),
            builder: (context, s) {
              final open = (s.data ?? const []).where((r) => r.open).length;
              return Badge(isLabelVisible: open > 0, label: Text('$open'), child: Text(t('البلاغات', 'Reports')));
            },
          ),
        ),
        const _Reports()
      ),
      if (_admin) ...[
        (Tab(text: t('كشف حساب', 'Statements')), const _Statements()),
        (Tab(text: t('الكوبونات', 'Coupons')), const _Coupons()),
        (Tab(text: t('الأسعار والإعدادات', 'Prices & settings')), const _Prices()),
        (Tab(text: t('سجل الإجراءات', 'Audit log')), const _Audit()),
      ],
    ];
    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        appBar: BrandAppBar(
          title: _admin ? t('لوحة التحكم', 'Admin panel') : t('لوحة الموظفين', 'Staff panel'),
          subtitle: '${t('مشوار مايو', 'Mishwar Mayo')} · ${me.name}',
          actions: [
            const LangButton(color: Colors.white),
            IconButton(
                tooltip: t('خروج', 'Sign out'), icon: const Icon(Icons.logout), onPressed: () => Repo.instance.signOut()),
          ],
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelColor: qafLime,
            unselectedLabelColor: Colors.white.withValues(alpha: .72),
            indicatorColor: qafLime,
            indicatorWeight: 3,
            dividerColor: Colors.transparent,
            labelStyle: const TextStyle(fontFamily: 'PlexArabic', fontWeight: FontWeight.w700, fontSize: 14.5),
            unselectedLabelStyle: const TextStyle(fontFamily: 'PlexArabic', fontWeight: FontWeight.w500, fontSize: 14.5),
            tabs: [for (final x in tabs) x.$1],
          ),
        ),
        body: TabBarView(children: [for (final x in tabs) x.$2]),
      ),
    );
  }
}

Widget _empty(String text) => Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(text)));

// ---------------- نظرة عامة ----------------
class _Overview extends StatelessWidget {
  const _Overview();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Ride>>(
      stream: Repo.instance.watchRecentRides(),
      builder: (context, r) => StreamBuilder<List<AppUser>>(
        stream: Repo.instance.watchDrivers(),
        builder: (context, d) {
          final rides = r.data ?? const <Ride>[];
          final drivers = d.data ?? const <AppUser>[];
          final now = DateTime.now();
          final today = DateTime(now.year, now.month, now.day);
          final todays = rides.where((x) => (x.createdAt ?? now).isAfter(today)).toList();
          final active = rides.where((x) => x.status.isActive).toList();
          final upcoming = rides.where((x) => x.status.isUpcoming).length;
          final done = todays.where((x) => x.status == RideStatus.completed).toList();
          final cancelled = todays.where((x) => x.status == RideStatus.cancelled).length;
          final revenue = done.fold<int>(0, (a, x) => a + x.charged);
          final commission = done.fold<int>(0, (a, x) => a + x.commissionDue);
          final discounts = done.fold<int>(0, (a, x) => a + x.discountUsed);
          final online = drivers.where((x) => x.online && x.driverStatus == DriverStatus.approved).length;
          final pending = drivers.where((x) => x.driverStatus == DriverStatus.pending).length;
          final license = drivers
              .where((x) => x.driverStatus == DriverStatus.approved && (x.licenseExpired || x.licenseExpiringSoon))
              .length;
          final carsOnMap =
              active.where((x) => x.driverLat != null).map((x) => LatLng(x.driverLat!, x.driverLng!)).toList();
          final wide = MediaQuery.of(context).size.width > 700;
          final s = Theme.of(context).colorScheme;
          return ListView(padding: const EdgeInsets.fromLTRB(14, 16, 14, 24), children: [
            // الكارت الكبير: إيرادات وعمولة النهارده
            ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: Container(
                color: qafMidnight,
                child: Stack(children: [
                  Positioned.fill(child: CustomPaint(painter: CityPatternPainter(rtl: !isEnglish, route: true))),
                  Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(t('عمولتكم النهارده', 'Your commission today'),
                          style: TextStyle(color: Colors.white.withValues(alpha: .72), fontWeight: FontWeight.w600)),
                      Text(egp(commission),
                          style: const TextStyle(color: qafLime, fontSize: 38, fontWeight: FontWeight.w800, height: 1.2)),
                      const SizedBox(height: 12),
                      Row(children: [
                        Expanded(
                            child: StatTile(
                                dark: true,
                                icon: Icons.payments_outlined,
                                value: egp(revenue),
                                label: t('إيرادات الرحلات', 'Trip revenue'))),
                        const SizedBox(width: 10),
                        Expanded(
                            child: StatTile(
                                dark: true,
                                icon: Icons.local_offer_outlined,
                                value: egp(discounts),
                                label: t('خصومات', 'Discounts'))),
                      ]),
                    ]),
                  ),
                ]),
              ),
            ),
            const SizedBox(height: 14),
            GridView.count(
              crossAxisCount: wide ? 4 : 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: wide ? 2.2 : 1.85,
              children: [
                StatTile(
                    icon: Icons.route_rounded, value: '${active.length}', label: t('رحلات شغالة دلوقتي', 'Active trips')),
                StatTile(
                    icon: Icons.wifi_tethering_rounded,
                    accent: qafGreen,
                    value: '$online',
                    label: t('سواقين متاحين', 'Drivers online')),
                StatTile(
                    icon: Icons.task_alt_rounded,
                    accent: qafGreen,
                    value: '${done.length}',
                    label: t('رحلات خلصت النهارده', 'Completed today')),
                StatTile(
                    icon: Icons.cancel_outlined,
                    accent: s.error,
                    value: '$cancelled',
                    label: t('رحلات اتلغت النهارده', 'Cancelled today')),
                StatTile(
                    icon: Icons.event_available_rounded,
                    accent: qafRoyal,
                    value: '$upcoming',
                    label: t('حجوزات جاية', 'Upcoming bookings')),
                StatTile(
                    icon: Icons.groups_2_outlined,
                    value: '${drivers.where((x) => x.driverStatus == DriverStatus.approved).length}',
                    label: t('سواقين معتمدين', 'Approved drivers')),
              ],
            ),
            if (pending > 0 || license > 0) ...[
              const SizedBox(height: 18),
              MenuGroup(title: t('محتاج تدخّل', 'Needs attention'), children: [
                if (pending > 0)
                  MenuRow(
                    icon: Icons.how_to_reg,
                    color: qafRoyal,
                    title: t('$pending سواق مستني الموافقة', '$pending drivers awaiting approval'),
                    subtitle: t('من تبويب السواقين', 'See the Drivers tab'),
                    onTap: () => DefaultTabController.of(context).animateTo(1),
                  ),
                if (license > 0)
                  MenuRow(
                    icon: Icons.badge_outlined,
                    color: s.error,
                    title: t('$license سواق رخصته انتهت أو قربت تنتهي', '$license drivers with expired or expiring licences'),
                    subtitle: t('من تبويب السواقين', 'See the Drivers tab'),
                    onTap: () => DefaultTabController.of(context).animateTo(1),
                  ),
              ]),
            ],
            const SizedBox(height: 18),
            SectionTitle(t('الخريطة الحية · ${carsOnMap.length} عربية في رحلات', 'Live map · ${carsOnMap.length} cars on trips')),
            DecoratedBox(
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), boxShadow: softShadow(context)),
              child: SizedBox(
                height: 280,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  // أول عربية بتتعرض على الخريطة، والباقي بيبانوا من العدد.
                  child: CityMap(car: carsOnMap.isEmpty ? null : carsOnMap.first, padding: const EdgeInsets.all(30)),
                ),
              ),
            ),
          ]);
        },
      ),
    );
  }
}

/// خانة بحث صغيرة فوق القوايم.
class _Search extends StatelessWidget {
  final ValueChanged<String> onChanged;
  final String hint;
  const _Search({required this.onChanged, required this.hint});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        child: TextField(
          onChanged: onChanged,
          decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: hint, isDense: true),
        ),
      );
}

bool _matches(AppUser u, String q) {
  if (q.isEmpty) return true;
  final x = q.toLowerCase();
  return u.name.toLowerCase().contains(x) || u.phone.contains(x) || (u.plate ?? '').contains(x);
}

// ---------------- السواقين ----------------
class _Drivers extends StatefulWidget {
  final bool admin;
  const _Drivers({required this.admin});
  @override
  State<_Drivers> createState() => _DriversState();
}

class _DriversState extends State<_Drivers> {
  String _q = '';
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<AppUser>>(
      stream: Repo.instance.watchDrivers(),
      builder: (context, snap) {
        final all = [...?snap.data]..retainWhere((u) => _matches(u, _q));
        // الأول: مستني الموافقة، بعدين الرخص اللي فيها مشكلة.
        int rank(AppUser u) => u.driverStatus == DriverStatus.pending
            ? 0
            : (u.licenseExpired || u.licenseExpiringSoon)
                ? 1
                : 2 + (u.driverStatus?.index ?? 0);
        all.sort((a, b) => rank(a).compareTo(rank(b)));
        return Column(children: [
          _Search(onChanged: (v) => setState(() => _q = v.trim()), hint: t('دوّر بالاسم أو الرقم أو اللوحة', 'Search name, phone or plate')),
          Expanded(
            child: all.isEmpty
                ? _empty(t('مفيش سواقين.', 'No drivers.'))
                : ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: all.length,
                    separatorBuilder: (_, _) => const Divider(),
                    itemBuilder: (context, i) => _DriverTile(d: all[i], admin: widget.admin),
                  ),
          ),
        ]);
      },
    );
  }
}

class _DriverTile extends StatelessWidget {
  final AppUser d;
  final bool admin;
  const _DriverTile({required this.d, required this.admin});

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final status = switch (d.driverStatus) {
      DriverStatus.approved => d.online ? t('متاح دلوقتي', 'Online now') : t('مقبول', 'Approved'),
      DriverStatus.blocked => t('موقوف', 'Blocked'),
      _ => t('مستني الموافقة', 'Pending'),
    };
    final exp = d.licenseExpiry;
    final licenseText = exp == null
        ? t('الرخصة: مفيش تاريخ', 'Licence: no date')
        : d.licenseExpired
            ? t('الرخصة انتهت ${exp.day}/${exp.month}/${exp.year}', 'Licence expired ${exp.day}/${exp.month}/${exp.year}')
            : t('الرخصة لحد ${exp.day}/${exp.month}/${exp.year}', 'Licence until ${exp.day}/${exp.month}/${exp.year}');
    return LedgerBuilder(
      driverUid: d.uid,
      builder: (context, prices, ledger, rides) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: CircleAvatar(
            backgroundColor: qafMidnight,
            child: Text(d.name.isEmpty ? '?' : d.name.characters.first, style: const TextStyle(color: qafLime)),
          ),
          title: Text(d.name, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(
            '${[d.vehicle?.label, d.carModel, d.carColor, d.plate].whereType<String>().where((x) => x.isNotEmpty).join(' · ')}\n'
            '${d.phone} · $status'
            '${d.rating == null ? '' : ' · ★ ${d.rating!.toStringAsFixed(1)}'}'
            ' · ${t('${ledger.trips} رحلة', '${ledger.trips} trips')}',
          ),
          isThreeLine: true,
          trailing: PopupMenuButton<DriverStatus>(
            onSelected: (st) => Repo.instance.setDriverStatus(d, st),
            itemBuilder: (_) => [
              PopupMenuItem(value: DriverStatus.approved, child: Text(t('موافقة', 'Approve'))),
              PopupMenuItem(value: DriverStatus.blocked, child: Text(t('إيقاف', 'Block'))),
              PopupMenuItem(value: DriverStatus.pending, child: Text(t('رجّعه للمراجعة', 'Back to review'))),
            ],
          ),
        ),
        Text(licenseText,
            style: TextStyle(
                color: d.licenseExpired || d.licenseExpiringSoon ? s.error : s.onSurfaceVariant,
                fontWeight: d.licenseExpired || d.licenseExpiringSoon ? FontWeight.w700 : null)),
        if (d.driverStatus == DriverStatus.pending)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: FilledButton(
              onPressed: d.licenseExpired ? null : () => Repo.instance.setDriverStatus(d, DriverStatus.approved),
              child: Text(d.licenseExpired
                  ? t('الرخصة منتهية، مينفعش يتقبل', 'Licence expired, cannot approve')
                  : t('موافقة بعد مراجعة الأوراق', 'Approve after checking papers')),
            ),
          ),
        if (ledger.trips > 0 || ledger.settled > 0 || ledger.feeCredits > 0)
          Row(children: [
            Expanded(
              child: Text(
                (ledger.owed >= 0
                        ? t('عليه ${ledger.owed} ج', 'Owes EGP ${ledger.owed}')
                        : t('ليه ${-ledger.owed} ج', 'Is owed EGP ${-ledger.owed}')) +
                    t(' (عمولة ${ledger.commission} · سدّد ${ledger.settled})',
                        ' (commission ${ledger.commission} · settled ${ledger.settled})') +
                    (ledger.blocked(prices.debtLimit) ? t(' · متوقف بسبب المديونية', ' · paused for balance') : ''),
                style: TextStyle(color: ledger.blocked(prices.debtLimit) ? s.error : null),
              ),
            ),
            if (admin && ledger.owed > 0)
              TextButton(onPressed: () => _settle(context, d, ledger.owed), child: Text(t('سجّل تحصيل', 'Record payment'))),
          ]),
      ]),
    );
  }

  Future<void> _settle(BuildContext context, AppUser d, int owed) async {
    final c = TextEditingController(text: '$owed');
    final ok = await showDialog<bool>(
      context: context,
      builder: (x) => AlertDialog(
        title: Text(t('تحصيل من ${d.name}', 'Payment from ${d.name}')),
        content: TextField(
          controller: c,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: t('المبلغ اللي استلمته', 'Amount received'), suffixText: t('ج', 'EGP')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(x, false), child: Text(t('إلغاء', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(x, true), child: Text(t('تسجيل', 'Record'))),
        ],
      ),
    );
    final amount = int.tryParse(c.text.trim());
    if (ok != true || amount == null || amount <= 0 || amount > 100000) return;
    try {
      await Repo.instance.addSettlement(d, amount);
      if (context.mounted) showMsg(context, t('اتسجل تحصيل $amount جنيه من ${d.name}', 'Recorded EGP $amount from ${d.name}'));
    } catch (_) {
      if (context.mounted) showMsg(context, t('محصلش، اتأكد من النت', 'Failed, check your connection'));
    }
  }
}

// ---------------- الركاب ----------------
class _Riders extends StatefulWidget {
  final bool admin;
  const _Riders({required this.admin});
  @override
  State<_Riders> createState() => _RidersState();
}

class _RidersState extends State<_Riders> {
  String _q = '';

  Future<void> _confirm(String title, String body, Future<void> Function() action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('لا', 'No'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(t('أيوه', 'Yes'))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await action();
    } catch (_) {
      if (mounted) showMsg(context, t('محصلش، ممكن مايكونش عندك صلاحية', 'Failed. You may not have permission'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return StreamBuilder<List<AppUser>>(
      stream: Repo.instance.watchRiders(),
      builder: (context, snap) {
        final all = [...?snap.data]..retainWhere((u) => _matches(u, _q));
        all.sort((a, b) => (b.suspended ? 1 : 0).compareTo(a.suspended ? 1 : 0));
        return Column(children: [
          _Search(onChanged: (v) => setState(() => _q = v.trim()), hint: t('دوّر بالاسم أو الرقم', 'Search name or phone')),
          Expanded(
            child: all.isEmpty
                ? _empty(t('مفيش ركاب.', 'No riders.'))
                : ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: all.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final u = all[i];
                      final staff = u.role == Role.staff;
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          backgroundColor: u.suspended ? s.errorContainer : s.surfaceContainerHighest,
                          child: Icon(staff ? Icons.badge : (u.suspended ? Icons.block : Icons.person),
                              color: u.suspended ? s.error : s.onSurface),
                        ),
                        title: Row(children: [
                          Flexible(child: Text(u.name, style: const TextStyle(fontWeight: FontWeight.w700))),
                          const SizedBox(width: 6),
                          ScoreChip(u.riderStats.avg),
                          if (staff) ...[
                            const SizedBox(width: 6),
                            Chip(label: Text(t('موظف', 'Staff')), visualDensity: VisualDensity.compact),
                          ],
                        ]),
                        subtitle: Text([
                          u.phone,
                          if (u.suspended) t('موقوف', 'Suspended'),
                          if (u.owedFee > 0) t('عليه ${u.owedFee} ج رسوم', 'Owes EGP ${u.owedFee} fees'),
                          if (u.createdAt != null) t('من ${u.createdAt!.day}/${u.createdAt!.month}/${u.createdAt!.year}', 'Since ${u.createdAt!.day}/${u.createdAt!.month}/${u.createdAt!.year}'),
                        ].join(' · ')),
                        trailing: PopupMenuButton<String>(
                          onSelected: (v) => switch (v) {
                            'call' => callNumber(context, u.phone),
                            'suspend' => _confirm(
                                t('إيقاف ${u.name}؟', 'Suspend ${u.name}?'),
                                t('مش هيقدر يطلب رحلات، ورقمه مش هيقدر يعمل حساب جديد.',
                                    'They cannot request trips, and their number cannot open a new account.'),
                                () => Repo.instance.setSuspended(u, true)),
                            'unsuspend' => _confirm(t('رفع الإيقاف عن ${u.name}؟', 'Unsuspend ${u.name}?'), '',
                                () => Repo.instance.setSuspended(u, false)),
                            'staff' => _confirm(
                                t('تخلي ${u.name} موظف؟', 'Make ${u.name} staff?'),
                                t('هيقدر يقبل ويوقف سواقين، يوقف ركاب، يقفل بلاغات، ويلغي رحلات. مش هيشوف الأسعار ولا الحسابات.',
                                    'They can approve and block drivers, suspend riders, close reports and cancel trips. No access to prices or accounts.'),
                                () => Repo.instance.setStaff(u, true)),
                            'unstaff' => _confirm(t('تشيل صلاحية الموظف من ${u.name}؟', 'Remove staff access from ${u.name}?'), '',
                                () => Repo.instance.setStaff(u, false)),
                            _ => null,
                          },
                          itemBuilder: (_) => [
                            PopupMenuItem(value: 'call', child: Text(t('اتصال', 'Call'))),
                            if (!staff)
                              PopupMenuItem(
                                  value: u.suspended ? 'unsuspend' : 'suspend',
                                  child: Text(u.suspended ? t('رفع الإيقاف', 'Unsuspend') : t('إيقاف', 'Suspend'))),
                            if (widget.admin)
                              PopupMenuItem(
                                  value: staff ? 'unstaff' : 'staff',
                                  child: Text(staff ? t('شيل صلاحية الموظف', 'Remove staff') : t('اعمله موظف', 'Make staff'))),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ]);
      },
    );
  }
}

// ---------------- الرحلات ----------------
class _Rides extends StatefulWidget {
  const _Rides();
  @override
  State<_Rides> createState() => _RidesState();
}

class _RidesState extends State<_Rides> {
  String _filter = 'all';

  Future<void> _cancel(Ride r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(t('تلغي الرحلة دي؟', 'Cancel this trip?')),
        content: Text(t('الرحلة هتتلغي عند الراكب والسواق من غير رسوم.', 'The trip will be cancelled for both sides with no fee.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('لا', 'No'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(t('ألغي', 'Cancel it'))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Repo.instance.cancelRide(r, by: Actor.admin);
    } catch (_) {
      if (mounted) showMsg(context, t('محصلش، اتأكد من النت', 'Failed, check your connection'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return StreamBuilder<List<Ride>>(
      stream: Repo.instance.watchRecentRides(),
      builder: (context, snap) {
        final rides = (snap.data ?? const <Ride>[]).where((r) => switch (_filter) {
              'active' => r.status.isActive,
              'upcoming' => r.status.isUpcoming,
              'done' => r.status == RideStatus.completed,
              'cancelled' => r.status == RideStatus.cancelled,
              _ => true,
            }).toList();
        return Column(children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            child: Row(children: [
              for (final (k, label) in [
                ('all', t('الكل', 'All')),
                ('active', t('شغالة', 'Active')),
                ('upcoming', t('محجوزة', 'Booked')),
                ('done', t('خلصت', 'Completed')),
                ('cancelled', t('اتلغت', 'Cancelled')),
              ])
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: ChoiceChip(label: Text(label), selected: _filter == k, onSelected: (_) => setState(() => _filter = k)),
                ),
            ]),
          ),
          Expanded(
            child: rides.isEmpty
                ? _empty(t('مفيش رحلات.', 'No trips.'))
                : ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: rides.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final r = rides[i];
                      final extra = [
                        r.status.riderLabel,
                        if (r.scheduledAt != null) fmtDayTime(r.scheduledAt!),
                        if (r.distanceM > 0) '${(r.distanceM / 1000).toStringAsFixed(1)} ${t('كم', 'km')}',
                        if (r.finalPrice != null && r.finalPrice != r.price) t('تقديري ${r.price}', 'est. ${r.price}'),
                        if (r.discountUsed > 0) t('خصم ${r.discountUsed}', '${r.discountUsed} off'),
                        if (r.cancelFee > 0) t('رسوم إلغاء ${r.cancelFee}', 'fee ${r.cancelFee}'),
                      ].join(' · ');
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('${r.pickup.name} ← ${r.dropoff.name}'),
                        subtitle: Text(
                            '${r.vehicle.label} · ${r.riderName} · ${r.driverName ?? t('لسه مفيش سواق', 'no driver yet')}\n$extra'),
                        isThreeLine: true,
                        trailing: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
                          Text(egp(r.status == RideStatus.cancelled ? r.cancelFee : r.charged),
                              style: const TextStyle(fontWeight: FontWeight.w700)),
                          if (r.status.isActive || r.status.isUpcoming)
                            InkWell(
                              onTap: () => _cancel(r),
                              child: Text(t('إلغاء', 'Cancel'), style: TextStyle(color: s.error, fontSize: 13)),
                            ),
                        ]),
                      );
                    },
                  ),
          ),
        ]);
      },
    );
  }
}

// ---------------- البلاغات ----------------
class _Reports extends StatelessWidget {
  const _Reports();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Report>>(
      stream: Repo.instance.watchReports(),
      builder: (context, snap) {
        final list = [...?snap.data];
        list.sort((a, b) => (b.open ? 1 : 0).compareTo(a.open ? 1 : 0));
        if (list.isEmpty) return _empty(t('مفيش بلاغات.', 'No reports.'));
        return ListView.separated(
          padding: const EdgeInsets.all(12),
          itemCount: list.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, i) {
            final r = list[i];
            final sos = r.type == ReportType.sos;
            return Card(
              color: r.open && sos ? Theme.of(context).colorScheme.errorContainer : null,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Icon(sos ? Icons.sos : Icons.report_outlined, color: sos ? Theme.of(context).colorScheme.error : null),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(sos ? t('استغاثة', 'SOS') : t('شكوى', 'Complaint'),
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                    Text(r.open ? t('مفتوح', 'Open') : t('اتقفل', 'Closed')),
                  ]),
                  const SizedBox(height: 6),
                  Text(r.text),
                  Text(t('من ${r.byName} · ${r.byPhone}', 'From ${r.byName} · ${r.byPhone}'),
                      style: Theme.of(context).textTheme.bodySmall),
                  Wrap(spacing: 8, children: [
                    TextButton.icon(
                      onPressed: () => callNumber(context, r.byPhone),
                      icon: const Icon(Icons.call),
                      label: Text(t('اتصل', 'Call')),
                    ),
                    if (r.lat != null)
                      TextButton.icon(
                        onPressed: () => launchUrl(Uri.parse('https://www.google.com/maps/search/?api=1&query=${r.lat},${r.lng}'),
                            mode: LaunchMode.externalApplication),
                        icon: const Icon(Icons.place),
                        label: Text(t('المكان على الخريطة', 'Show on map')),
                      ),
                    if (r.open)
                      TextButton.icon(
                        onPressed: () => Repo.instance.closeReport(r.id),
                        icon: const Icon(Icons.check),
                        label: Text(t('اتحل، اقفله', 'Resolved, close')),
                      ),
                  ]),
                ]),
              ),
            );
          },
        );
      },
    );
  }
}

// ---------------- كشف الحساب (تقارير بالفترة) ----------------
class _Statements extends StatefulWidget {
  const _Statements();
  @override
  State<_Statements> createState() => _StatementsState();
}

class _StatementsState extends State<_Statements> {
  late DateTimeRange _range = _preset('week');
  String _which = 'week';
  late Stream<List<Ride>> _stream = _load();

  static DateTimeRange _preset(String k) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final end = today.add(const Duration(days: 1));
    return switch (k) {
      'today' => DateTimeRange(start: today, end: end),
      'month' => DateTimeRange(start: DateTime(now.year, now.month), end: end),
      'lastMonth' => DateTimeRange(start: DateTime(now.year, now.month - 1), end: DateTime(now.year, now.month)),
      _ => DateTimeRange(start: today.subtract(const Duration(days: 6)), end: end),
    };
  }

  Stream<List<Ride>> _load() => Repo.instance.watchRidesBetween(_range.start, _range.end);

  void _set(String k, [DateTimeRange? custom]) => setState(() {
        _which = k;
        _range = custom ?? _preset(k);
        _stream = _load();
      });

  String _d(DateTime d) => '${d.day}/${d.month}/${d.year}';

  String _csv(List<Ride> rides) {
    final b = StringBuffer('date,status,vehicle,rider,driver,from,to,estimate,fare,discount,commission,cancel_fee\n');
    String q(String v) => '"${v.replaceAll('"', '""')}"';
    for (final r in rides) {
      b.writeln([
        r.createdAt?.toIso8601String() ?? '',
        r.status.name,
        r.vehicle.name,
        q(r.riderName),
        q(r.driverName ?? ''),
        q(r.pickup.name),
        q(r.dropoff.name),
        r.price,
        r.status == RideStatus.completed ? r.charged : 0,
        r.status == RideStatus.completed ? r.discountUsed : 0,
        r.status == RideStatus.completed ? r.commissionDue : 0,
        r.cancelFee,
      ].join(','));
    }
    return b.toString();
  }

  @override
  Widget build(BuildContext context) {
    final txt = Theme.of(context).textTheme;
    return StreamBuilder<List<Ride>>(
      stream: _stream,
      builder: (context, snap) {
        final rides = snap.data ?? const <Ride>[];
        final done = rides.where((r) => r.status == RideStatus.completed).toList();
        final cancelled = rides.where((r) => r.status == RideStatus.cancelled).toList();
        int sum(Iterable<Ride> rs, int Function(Ride) f) => rs.fold(0, (a, r) => a + f(r));
        final gross = sum(done, (r) => r.charged);
        final commission = sum(done, (r) => r.commissionDue);
        final discounts = sum(done, (r) => r.discountUsed);
        final fees = sum(cancelled, (r) => r.cancelFee);
        final byVehicle = {
          for (final v in Vehicle.values) v: done.where((r) => r.vehicle == v).toList(),
        };
        final drivers = <String, (String, int, int)>{};
        for (final r in [...done, ...cancelled]) {
          if (r.driverId == null) continue;
          final x = drivers[r.driverId!] ?? (r.driverName ?? '', 0, 0);
          drivers[r.driverId!] = (x.$1, x.$2 + (r.status == RideStatus.completed ? 1 : 0), x.$3 + driverNet(r));
        }
        final top = drivers.values.toList()..sort((a, b) => b.$2.compareTo(a.$2));
        Widget row(String a, String b, {bool bold = false}) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                Expanded(child: Text(a)),
                Text(b, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w600)),
              ]),
            );
        return ListView(padding: const EdgeInsets.all(12), children: [
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final (k, label) in [
              ('today', t('النهارده', 'Today')),
              ('week', t('آخر 7 أيام', 'Last 7 days')),
              ('month', t('الشهر ده', 'This month')),
              ('lastMonth', t('الشهر اللي فات', 'Last month')),
            ])
              ChoiceChip(label: Text(label), selected: _which == k, onSelected: (_) => _set(k)),
            ActionChip(
              avatar: const Icon(Icons.date_range, size: 18),
              label: Text(_which == 'custom' ? '${_d(_range.start)} – ${_d(_range.end.subtract(const Duration(days: 1)))}' : t('فترة تانية', 'Custom')),
              onPressed: () async {
                final now = DateTime.now();
                final r = await showDateRangePicker(
                  context: context,
                  firstDate: DateTime(2025),
                  lastDate: now,
                  initialDateRange: DateTimeRange(start: _range.start, end: _range.end.subtract(const Duration(days: 1))),
                );
                if (r != null) _set('custom', DateTimeRange(start: r.start, end: r.end.add(const Duration(days: 1))));
              },
            ),
          ]),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(t('من ${_d(_range.start)} لـ ${_d(_range.end.subtract(const Duration(days: 1)))}',
                    'From ${_d(_range.start)} to ${_d(_range.end.subtract(const Duration(days: 1)))}'),
                    style: txt.titleMedium),
                const Divider(),
                row(t('رحلات خلصت', 'Completed trips'), '${done.length}'),
                row(t('رحلات اتلغت', 'Cancelled trips'), '${cancelled.length}'),
                row(t('إجمالي الأجرة', 'Total fares'), egp(gross)),
                row(t('متوسط الرحلة', 'Average trip'), egp(done.isEmpty ? 0 : (gross / done.length).round())),
                row(t('خصومات (على التطبيق)', 'Discounts (paid by app)'), '− ${egp(discounts)}'),
                row(t('رسوم إلغاء (للسواقين)', 'Cancellation fees (to drivers)'), egp(fees)),
                const Divider(),
                row(t('العمولة', 'Commission'), egp(commission)),
                row(t('صافي دخل التطبيق', 'App net income'), egp(commission - discounts), bold: true),
              ]),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(t('حسب الفئة', 'By ride type'), style: txt.titleMedium),
                const SizedBox(height: 6),
                for (final e in byVehicle.entries)
                  row('${e.key.label} (${e.value.length})', egp(sum(e.value, (r) => r.charged))),
              ]),
            ),
          ),
          if (top.isNotEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(t('السواقين', 'Drivers'), style: txt.titleMedium),
                  const SizedBox(height: 6),
                  for (final d in top.take(10))
                    row(t('${d.$1} · ${d.$2} رحلة', '${d.$1} · ${d.$2} trips'), t('صافي ${egp(d.$3)}', 'net ${egp(d.$3)}')),
                ]),
              ),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: rides.isEmpty
                ? null
                : () async {
                    await Clipboard.setData(ClipboardData(text: _csv(rides)));
                    if (context.mounted) {
                      showMsg(context, t('اتنسخ. الصقه في Excel أو Google Sheets.', 'Copied. Paste it into Excel or Google Sheets.'));
                    }
                  },
            icon: const Icon(Icons.table_chart_outlined),
            label: Text(t('انسخ الرحلات كجدول (CSV)', 'Copy trips as a table (CSV)')),
          ),
        ]);
      },
    );
  }
}

// ---------------- الكوبونات ----------------
class _Coupons extends StatelessWidget {
  const _Coupons();

  Future<void> _create(BuildContext context) async {
    final code = TextEditingController();
    final value = TextEditingController(text: '10');
    final max = TextEditingController(text: '20');
    final uses = TextEditingController(text: '100');
    final days = TextEditingController(text: '30');
    var percent = true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(t('كوبون جديد', 'New coupon')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                controller: code,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                    labelText: t('الكود', 'Code'), helperText: t('من 4 لـ 12 حرف إنجليزي أو رقم', '4–12 letters or digits')),
              ),
              const SizedBox(height: 8),
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment(value: true, label: Text(t('نسبة %', 'Percent'))),
                  ButtonSegment(value: false, label: Text(t('مبلغ ثابت', 'Fixed'))),
                ],
                selected: {percent},
                onSelectionChanged: (v) => set(() => percent = v.first),
              ),
              TextField(
                controller: value,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: t('قيمة الخصم', 'Discount'), suffixText: percent ? '%' : t('ج', 'EGP')),
              ),
              if (percent)
                TextField(
                  controller: max,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: t('أقصى خصم', 'Max discount'), suffixText: t('ج', 'EGP')),
                ),
              TextField(
                controller: uses,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: t('عدد مرات الاستخدام (كل راكب مرة)', 'Total uses (once per rider)')),
              ),
              TextField(
                controller: days,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: t('صالح لمدة', 'Valid for'), suffixText: t('يوم', 'days')),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('إلغاء', 'Cancel'))),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(t('إضافة', 'Add'))),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    final k = code.text.trim().toUpperCase();
    final v = int.tryParse(value.text.trim());
    final m = int.tryParse(max.text.trim()) ?? 0;
    final u = int.tryParse(uses.text.trim());
    final d = int.tryParse(days.text.trim());
    if (!Coupon.codePattern.hasMatch(k) ||
        v == null ||
        v <= 0 ||
        (percent && (v > 100 || m <= 0 || m > PriceTable.maxFare)) ||
        (!percent && v > PriceTable.maxFare) ||
        u == null ||
        u <= 0 ||
        u > 100000 ||
        d == null ||
        d <= 0 ||
        d > 366) {
      showMsg(context, t('راجع البيانات: الكود 4-12 حرف إنجليزي أو رقم، والأرقام موجبة ومعقولة', 'Check the values: code 4–12 letters/digits, sensible positive numbers'));
      return;
    }
    try {
      await Repo.instance.createCoupon(Coupon(
        code: k,
        percent: percent,
        value: v,
        maxDiscount: percent ? m : v,
        maxUses: u,
        expiresAt: DateTime.now().add(Duration(days: d)),
      ));
      if (context.mounted) showMsg(context, t('الكوبون $k اتضاف', 'Coupon $k added'));
    } catch (_) {
      if (context.mounted) showMsg(context, t('محصلش. ممكن الكود ده موجود قبل كده.', 'Failed. This code may already exist.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _create(context),
        icon: const Icon(Icons.add),
        label: Text(t('كوبون جديد', 'New coupon')),
      ),
      body: StreamBuilder<List<Coupon>>(
        stream: Repo.instance.watchCoupons(),
        builder: (context, snap) {
          final list = snap.data ?? const <Coupon>[];
          return ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 90), children: [
            Text(
              t('الكوبون بيتكتب في شاشة الطلب، وكل راكب يستخدمه مرة واحدة. الخصم على التطبيق: بيتخصم من عمولة السواق.',
                  'Riders enter coupons on the request screen, once per rider. The app pays the discount; it is deducted from the driver\'s commission.'),
              style: TextStyle(color: s.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            if (list.isEmpty) _empty(t('لسه مفيش كوبونات.', 'No coupons yet.')),
            for (final c in list)
              Card(
                child: SwitchListTile(
                  value: c.active,
                  onChanged: (v) => Repo.instance.setCouponActive(c, v),
                  title: Text('${c.code} · ${c.label}${c.percent ? t(' (لحد ${c.maxDiscount} ج)', ' (up to ${c.maxDiscount})') : ''}',
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text([
                    t('استُخدم ${c.used} من ${c.maxUses}', 'Used ${c.used} of ${c.maxUses}'),
                    t('لحد ${c.expiresAt.day}/${c.expiresAt.month}/${c.expiresAt.year}',
                        'Until ${c.expiresAt.day}/${c.expiresAt.month}/${c.expiresAt.year}'),
                    if (!c.usable) t('مش شغال', 'Not usable'),
                  ].join(' · ')),
                ),
              ),
          ]);
        },
      ),
    );
  }
}

// ---------------- الأسعار والإعدادات ----------------
class _Prices extends StatefulWidget {
  const _Prices();
  @override
  State<_Prices> createState() => _PricesState();
}

class _PricesState extends State<_Prices> {
  // لكل فئة: [فتح العداد، الكيلو، الدقيقة، أقل سعر]
  final _c = {for (final v in Vehicle.values) v: List.generate(4, (_) => TextEditingController())};
  final _commission = TextEditingController();
  final _debt = TextEditingController();
  final _cancelFee = TextEditingController();
  final _referral = TextEditingController();
  ServiceArea _area = ServiceArea.city;
  bool _loaded = false;
  bool _saving = false;

  String _fmt(double v) => v == v.roundToDouble() ? '${v.toInt()}' : '$v';

  void _fill(PriceTable p) {
    for (final v in Vehicle.values) {
      final f = p.fare(v), c = _c[v]!;
      c[0].text = _fmt(f.base);
      c[1].text = _fmt(f.perKm);
      c[2].text = _fmt(f.perMin);
      c[3].text = '${f.minimum}';
    }
    _commission.text = '${p.commissionPercent}';
    _debt.text = '${p.debtLimit}';
    _cancelFee.text = '${p.cancelFee}';
    _referral.text = '${p.referralDiscount}';
    _area = p.area;
    _loaded = true;
  }

  Fare? _read(List<TextEditingController> c) {
    final b = double.tryParse(c[0].text.trim());
    final k = double.tryParse(c[1].text.trim());
    final m = double.tryParse(c[2].text.trim());
    final n = int.tryParse(c[3].text.trim());
    if (b == null || k == null || m == null || n == null) return null;
    if (b < 0 || k <= 0 || k > 100 || m < 0 || m > 20 || n < 5 || n > PriceTable.maxFare) return null;
    return Fare(b, k, m, n);
  }

  Future<void> _save() async {
    final fares = <Vehicle, Fare>{};
    for (final v in Vehicle.values) {
      final f = _read(_c[v]!);
      if (f == null) {
        showMsg(context, t('راجع أرقام فئة ${v.label}: الكيلو أكبر من صفر، وأقل سعر 5 جنيه على الأقل',
            'Check the ${v.label} numbers: per-km above zero, minimum at least EGP 5'));
        return;
      }
      fares[v] = f;
    }
    final com = int.tryParse(_commission.text.trim());
    final debt = int.tryParse(_debt.text.trim());
    final fee = int.tryParse(_cancelFee.text.trim());
    final ref = int.tryParse(_referral.text.trim());
    if (com == null || com < 0 || com > 50 || debt == null || debt < 0 || debt > 100000) {
      showMsg(context, t('العمولة من 0 لـ 50%، وحد المديونية رقم موجب', 'Commission 0–50%, debt limit a positive number'));
      return;
    }
    if (fee == null || fee < 0 || fee > 100 || ref == null || ref < 0 || ref > 100) {
      showMsg(context, t('رسوم الإلغاء وخصم الدعوة من 0 لـ 100 جنيه', 'Cancellation fee and invite reward must be EGP 0–100'));
      return;
    }
    setState(() => _saving = true);
    try {
      await Repo.instance.savePrices(PriceTable(
        fares: fares,
        commissionPercent: com,
        debtLimit: debt,
        cancelFee: fee,
        referralDiscount: ref,
        area: _area,
      ));
      if (mounted) {
        showMsg(context, t('الإعدادات اتحفظت، وهتطبق على الطلبات الجديدة بس', 'Settings saved. They apply to new requests only'));
      }
    } catch (_) {
      if (mounted) showMsg(context, t('محصلش الحفظ، راجع الأرقام والنت', 'Could not save. Check the values and connection'));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return StreamBuilder<PriceTable>(
      stream: Repo.instance.watchPrices(),
      builder: (context, snap) {
        if (!_loaded && snap.hasData) _fill(snap.data!);
        Widget field(TextEditingController c) => Padding(
              padding: const EdgeInsets.all(3),
              child: TextField(
                controller: c,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                textAlign: TextAlign.center,
                decoration: const InputDecoration(isDense: true),
              ),
            );
        Widget head(String x) => Padding(
              padding: const EdgeInsets.only(top: 20, bottom: 8),
              child: Text(x, style: displayStyle(context, size: 18)),
            );
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            head(t('الأسعار', 'Fares')),
            Text(t('السعر = فتح العداد + (الكيلو × المسافة) + (الدقيقة × الوقت)، وما يقلش عن أقل سعر. '
                'السعر النهائي بيتحسب بالمسافة والوقت الفعليين ومايزيدش عن مرة ونص التقديري.',
                'Fare = base + (per km × distance) + (per minute × time), never below the minimum. '
                'The final fare uses the actual distance and time, capped at 1.5× the estimate.')),
            const SizedBox(height: 12),
            Table(
              columnWidths: const {0: FlexColumnWidth(1.3)},
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              children: [
                TableRow(children: [
                  Text(t('الفئة', 'Type')),
                  Text(t('فتح عداد', 'Base'), textAlign: TextAlign.center),
                  Text(t('الكيلو', 'Per km'), textAlign: TextAlign.center),
                  Text(t('الدقيقة', 'Per min'), textAlign: TextAlign.center),
                  Text(t('أقل سعر', 'Minimum'), textAlign: TextAlign.center),
                ]),
                for (final v in Vehicle.values)
                  TableRow(children: [
                    Text(v.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                    for (final c in _c[v]!) field(c),
                  ]),
              ],
            ),
            head(t('العمولة والرسوم', 'Commission & fees')),
            TextField(
              controller: _commission,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: t('عمولة التطبيق من كل رحلة', 'App commission per trip'), suffixText: '%'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _debt,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: t('أقصى مديونية على السواق قبل إيقافه', 'Max driver balance before pausing'),
                suffixText: t('ج', 'EGP'),
                helperText: t('لو اللي عليه عدّى الرقم ده، مش هيقدر يبقى متاح لحد ما يسدّد',
                    'Above this the driver cannot go online until they settle'),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _cancelFee,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: t('رسوم الإلغاء', 'Cancellation fee'),
                suffixText: t('ج', 'EGP'),
                helperText: t(
                    'على الراكب لو لغى بعد ${PriceTable.freeCancelMinutes} دقيقة من قبول السواق أو بعد ما وصل، أو لو مجاش خلال ${PriceTable.noShowMinutes} دقايق. بتتدفع في الرحلة الجاية وتروح للسواق. 0 = من غير رسوم.',
                    'Charged if the rider cancels ${PriceTable.freeCancelMinutes}+ min after acceptance or after arrival, or does not show within ${PriceTable.noShowMinutes} min. Paid on the next trip, goes to the driver. 0 = none.'),
                helperMaxLines: 4,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _referral,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: t('خصم ادعي صاحبك (لكل طرف)', 'Invite-a-friend reward (each side)'),
                suffixText: t('ج', 'EGP'),
                helperText: t('اللي اتدعى ياخده على أول رحلة، واللي دعا ياخده بعدها.',
                    'The new rider gets it on their first trip, the inviter after that.'),
              ),
            ),
            head(t('منطقة الخدمة', 'Service area')),
            Text(t('دوس على الخريطة علشان تغيّر المركز، وحرّك الشريط للمسافة. الطلبات برا الدايرة مش هتتقبل.',
                'Tap the map to move the centre and use the slider for the radius. Requests outside the circle are refused.'),
                style: TextStyle(color: s.onSurfaceVariant)),
            const SizedBox(height: 8),
            SizedBox(
              height: 300,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: CityMap(
                  area: _area,
                  onTap: (p) => setState(() => _area = ServiceArea(
                      double.parse(p.latitude.toStringAsFixed(5)), double.parse(p.longitude.toStringAsFixed(5)), _area.radiusM)),
                  padding: const EdgeInsets.all(20),
                ),
              ),
            ),
            Row(children: [
              Text(t('نص القطر', 'Radius')),
              Expanded(
                child: Slider(
                  value: _area.radiusM.toDouble().clamp(2000, 15000),
                  min: 2000,
                  max: 15000,
                  divisions: 26,
                  label: '${(_area.radiusM / 1000).toStringAsFixed(1)} ${t('كم', 'km')}',
                  onChanged: (v) => setState(() => _area = ServiceArea(_area.lat, _area.lng, v.round())),
                ),
              ),
              Text('${(_area.radiusM / 1000).toStringAsFixed(1)} ${t('كم', 'km')}'),
            ]),
            TextButton(
              onPressed: () => setState(() => _area = ServiceArea.city),
              child: Text(t('رجّع منطقة 15 مايو الافتراضية', 'Reset to the default 15th of May area')),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _saving ? null : _save, child: Text(t('حفظ الإعدادات', 'Save settings'))),
          ],
        );
      },
    );
  }
}

// ---------------- سجل الإجراءات ----------------
class _Audit extends StatelessWidget {
  const _Audit();
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<AuditEntry>>(
      stream: Repo.instance.watchAudit(),
      builder: (context, snap) {
        final list = snap.data ?? const <AuditEntry>[];
        if (list.isEmpty) return _empty(t('لسه مفيش إجراءات متسجلة.', 'No actions recorded yet.'));
        return ListView.separated(
          padding: const EdgeInsets.all(12),
          itemCount: list.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, i) {
            final a = list[i];
            return ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.history),
              title: Text(a.action, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text([a.target, t('بواسطة ${a.byName}', 'by ${a.byName}')].where((x) => x.isNotEmpty).join(' · ')),
              trailing: a.at == null
                  ? null
                  : Text('${a.at!.day}/${a.at!.month}\n${fmtTime(a.at!)}',
                      textAlign: TextAlign.end, style: Theme.of(context).textTheme.bodySmall),
            );
          },
        );
      },
    );
  }
}
