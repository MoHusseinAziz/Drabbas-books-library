import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/models.dart';
import '../../core/pricing.dart';
import '../../data/repo.dart';
import '../common/city_map.dart';
import '../common/theme.dart';
import '../driver/driver_home.dart' show LedgerBuilder;

/// لوحة التحكم: تفتح من الموبايل أو من الكمبيوتر (نسخة الويب).
class AdminHome extends StatelessWidget {
  const AdminHome({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('لوحة التحكم'),
          actions: [
            IconButton(
                tooltip: 'خروج', icon: const Icon(Icons.logout), onPressed: () => Repo.instance.signOut()),
          ],
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              const Tab(text: 'نظرة عامة'),
              const Tab(text: 'السواقين'),
              const Tab(text: 'الرحلات'),
              Tab(
                child: StreamBuilder<List<Report>>(
                  stream: Repo.instance.watchReports(),
                  builder: (context, s) {
                    final open = (s.data ?? const []).where((r) => r.open).length;
                    return Badge(isLabelVisible: open > 0, label: Text('$open'), child: const Text('البلاغات'));
                  },
                ),
              ),
              const Tab(text: 'الأسعار'),
            ],
          ),
        ),
        body: const TabBarView(children: [_Overview(), _Drivers(), _Rides(), _Reports(), _Prices()]),
      ),
    );
  }
}

// ---------------- نظرة عامة ----------------
class _Overview extends StatelessWidget {
  const _Overview();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return StreamBuilder<PriceTable>(
      stream: Repo.instance.watchPrices(),
      builder: (context, p) => StreamBuilder<List<Ride>>(
        stream: Repo.instance.watchRecentRides(),
        builder: (context, r) => StreamBuilder<List<AppUser>>(
          stream: Repo.instance.watchDrivers(),
          builder: (context, d) {
            final prices = p.data ?? const PriceTable();
            final rides = r.data ?? const <Ride>[];
            final drivers = d.data ?? const <AppUser>[];
            final now = DateTime.now();
            final today = DateTime(now.year, now.month, now.day);
            final todays = rides.where((x) => (x.createdAt ?? now).isAfter(today)).toList();
            final active = rides.where((x) => x.status.isActive).toList();
            final done = todays.where((x) => x.status == RideStatus.completed).toList();
            final cancelled = todays.where((x) => x.status == RideStatus.cancelled).length;
            final revenue = done.fold<int>(0, (a, x) => a + x.price);
            final commission =
                done.fold<int>(0, (a, x) => a + (x.commission > 0 ? x.commission : prices.commission(x.price)));
            final online = drivers.where((x) => x.online && x.driverStatus == DriverStatus.approved).length;
            final pending = drivers.where((x) => x.driverStatus == DriverStatus.pending).length;
            Widget kpi(String label, String value, {Color? color}) => Card(
                  color: color,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(value, style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                      Text(label, style: t.bodySmall),
                    ]),
                  ),
                );
            final carsOnMap = active
                .where((x) => x.driverLat != null)
                .map((x) => LatLng(x.driverLat!, x.driverLng!))
                .toList();
            return ListView(padding: const EdgeInsets.all(12), children: [
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                childAspectRatio: 2.1,
                children: [
                  kpi('رحلات شغالة دلوقتي', '${active.length}'),
                  kpi('سواقين متاحين', '$online'),
                  kpi('رحلات خلصت النهارده', '${done.length}'),
                  kpi('رحلات اتلغت النهارده', '$cancelled'),
                  kpi('إيرادات الرحلات النهارده', '$revenue ج'),
                  kpi('عمولتكم النهارده', '$commission ج', color: qafLime.withValues(alpha: .35)),
                ],
              ),
              if (pending > 0)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.how_to_reg),
                    title: Text('$pending سواق مستني الموافقة'),
                    subtitle: const Text('من تبويب السواقين'),
                  ),
                ),
              const SizedBox(height: 8),
              Text('الخريطة الحية: ${carsOnMap.length} عربية في رحلات دلوقتي', style: t.titleSmall),
              const SizedBox(height: 8),
              SizedBox(
                height: 280,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: _LiveMap(cars: carsOnMap),
                ),
              ),
            ]);
          },
        ),
      ),
    );
  }
}

class _LiveMap extends StatelessWidget {
  final List<LatLng> cars;
  const _LiveMap({required this.cars});
  @override
  Widget build(BuildContext context) {
    // أول عربية بتتعرض كعربية على الخريطة، والباقي بيبانوا من العدد.
    return CityMap(car: cars.isEmpty ? null : cars.first, padding: const EdgeInsets.all(30));
  }
}

// ---------------- السواقين ----------------
class _Drivers extends StatelessWidget {
  const _Drivers();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<AppUser>>(
      stream: Repo.instance.watchDrivers(),
      builder: (context, snap) {
        final all = [...?snap.data];
        all.sort((a, b) => (a.driverStatus?.index ?? 0).compareTo(b.driverStatus?.index ?? 0));
        if (all.isEmpty) return const Center(child: Text('لسه مفيش سواقين مسجلين.'));
        return ListView.separated(
          padding: const EdgeInsets.all(12),
          itemCount: all.length,
          separatorBuilder: (_, _) => const Divider(),
          itemBuilder: (context, i) => _DriverTile(d: all[i]),
        );
      },
    );
  }
}

class _DriverTile extends StatelessWidget {
  final AppUser d;
  const _DriverTile({required this.d});

  @override
  Widget build(BuildContext context) {
    final status = switch (d.driverStatus) {
      DriverStatus.approved => d.online ? 'متاح دلوقتي' : 'مقبول',
      DriverStatus.blocked => 'موقوف',
      _ => 'مستني الموافقة',
    };
    return LedgerBuilder(
      driverUid: d.uid,
      builder: (context, prices, ledger, rides) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: CircleAvatar(
            backgroundColor: qafMidnight,
            child: Text(d.name.isEmpty ? '؟' : d.name.characters.first, style: const TextStyle(color: qafLime)),
          ),
          title: Text(d.name, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(
            '${d.vehicle?.label ?? ''} · ${d.carModel ?? ''} · ${d.plate ?? ''}\n'
            '${d.phone} · $status'
            '${d.rating == null ? '' : ' · ★ ${d.rating!.toStringAsFixed(1)}'}'
            ' · ${ledger.trips} رحلة',
          ),
          isThreeLine: true,
          trailing: PopupMenuButton<DriverStatus>(
            onSelected: (s) => Repo.instance.setDriverStatus(d.uid, s),
            itemBuilder: (_) => const [
              PopupMenuItem(value: DriverStatus.approved, child: Text('موافقة')),
              PopupMenuItem(value: DriverStatus.blocked, child: Text('إيقاف')),
              PopupMenuItem(value: DriverStatus.pending, child: Text('رجّعه للمراجعة')),
            ],
          ),
        ),
        if (d.driverStatus == DriverStatus.pending)
          Row(children: [
            Expanded(
              child: FilledButton(
                onPressed: () => Repo.instance.setDriverStatus(d.uid, DriverStatus.approved),
                child: const Text('موافقة بعد مراجعة الأوراق'),
              ),
            ),
          ]),
        if (ledger.trips > 0 || ledger.settled > 0)
          Row(children: [
            Expanded(
              child: Text(
                'عليه ${ledger.owed} ج عمولة (سدّد ${ledger.settled} من ${ledger.commission})'
                '${ledger.blocked(prices.debtLimit) ? ' · متوقف بسبب المديونية' : ''}',
                style: TextStyle(
                    color: ledger.blocked(prices.debtLimit) ? Theme.of(context).colorScheme.error : null),
              ),
            ),
            if (ledger.owed > 0)
              TextButton(
                onPressed: () => _settle(context, d, ledger.owed),
                child: const Text('سجّل تحصيل'),
              ),
          ]),
      ]),
    );
  }

  Future<void> _settle(BuildContext context, AppUser d, int owed) async {
    final c = TextEditingController(text: '$owed');
    final ok = await showDialog<bool>(
      context: context,
      builder: (x) => AlertDialog(
        title: Text('تحصيل من ${d.name}'),
        content: TextField(
          controller: c,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'المبلغ اللي استلمته', suffixText: 'ج'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(x, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(x, true), child: const Text('تسجيل')),
        ],
      ),
    );
    final amount = int.tryParse(c.text.trim());
    if (ok != true || amount == null || amount <= 0 || amount > 100000) return;
    await Repo.instance.addSettlement(d.uid, amount);
    if (context.mounted) showMsg(context, 'اتسجل تحصيل $amount جنيه من ${d.name}');
  }
}

// ---------------- الرحلات ----------------
class _Rides extends StatelessWidget {
  const _Rides();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Ride>>(
      stream: Repo.instance.watchRecentRides(),
      builder: (context, snap) {
        final rides = snap.data ?? const [];
        if (rides.isEmpty) return const Center(child: Text('لسه مفيش رحلات.'));
        return ListView(
          padding: const EdgeInsets.all(12),
          children: rides
              .map((r) => ListTile(
                    title: Text('${r.pickup.name} ← ${r.dropoff.name}'),
                    subtitle: Text('${r.vehicle.label} · ${r.riderName} · ${r.driverName ?? 'لسه مفيش سواق'}'
                        '\n${r.status.riderLabel}'
                        '${r.distanceM > 0 ? ' · ${(r.distanceM / 1000).toStringAsFixed(1)} كم' : ''}'),
                    isThreeLine: true,
                    trailing: Text('${r.price} ج'),
                  ))
              .toList(),
        );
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
        if (list.isEmpty) return const Center(child: Text('مفيش بلاغات.'));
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
                    Icon(sos ? Icons.sos : Icons.report_outlined,
                        color: sos ? Theme.of(context).colorScheme.error : null),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(sos ? 'استغاثة' : 'شكوى',
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                    Text(r.open ? 'مفتوح' : 'اتقفل'),
                  ]),
                  const SizedBox(height: 6),
                  Text(r.text),
                  Text('من ${r.byName} · ${r.byPhone}', style: Theme.of(context).textTheme.bodySmall),
                  Wrap(spacing: 8, children: [
                    TextButton.icon(
                      onPressed: () => callNumber(context, r.byPhone),
                      icon: const Icon(Icons.call),
                      label: const Text('اتصل'),
                    ),
                    if (r.lat != null)
                      TextButton.icon(
                        onPressed: () => launchUrl(
                            Uri.parse('https://www.google.com/maps/search/?api=1&query=${r.lat},${r.lng}'),
                            mode: LaunchMode.externalApplication),
                        icon: const Icon(Icons.place),
                        label: const Text('المكان على الخريطة'),
                      ),
                    if (r.open)
                      TextButton.icon(
                        onPressed: () => Repo.instance.closeReport(r.id),
                        icon: const Icon(Icons.check),
                        label: const Text('اتحل، اقفله'),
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

// ---------------- الأسعار ----------------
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
  bool _loaded = false;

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
        showMsg(context, 'راجع أرقام فئة ${v.label}: الكيلو أكبر من صفر، وأقل سعر 5 جنيه على الأقل');
        return;
      }
      fares[v] = f;
    }
    final com = int.tryParse(_commission.text.trim());
    final debt = int.tryParse(_debt.text.trim());
    if (com == null || com < 0 || com > 50 || debt == null || debt < 0 || debt > 100000) {
      showMsg(context, 'العمولة من 0 لـ 50%، وحد المديونية رقم موجب');
      return;
    }
    await Repo.instance.savePrices(PriceTable(fares: fares, commissionPercent: com, debtLimit: debt));
    if (mounted) showMsg(context, 'الأسعار اتحفظت، وهتطبق على الطلبات الجديدة بس');
  }

  @override
  Widget build(BuildContext context) {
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
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            const Text('السعر = فتح العداد + (الكيلو × المسافة) + (الدقيقة × الوقت)، وما يقلش عن أقل سعر. '
                'التعديل بيطبق على الطلبات الجديدة بس.'),
            const SizedBox(height: 12),
            Table(
              columnWidths: const {0: FlexColumnWidth(1.3)},
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              children: [
                const TableRow(children: [
                  Text('الفئة'),
                  Text('فتح عداد', textAlign: TextAlign.center),
                  Text('الكيلو', textAlign: TextAlign.center),
                  Text('الدقيقة', textAlign: TextAlign.center),
                  Text('أقل سعر', textAlign: TextAlign.center),
                ]),
                for (final v in Vehicle.values)
                  TableRow(children: [
                    Text(v.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                    for (final c in _c[v]!) field(c),
                  ]),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _commission,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'عمولة التطبيق من كل رحلة', suffixText: '%'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _debt,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'أقصى مديونية على السواق قبل إيقافه',
                suffixText: 'ج',
                helperText: 'لو عمولته المتأخرة عدّت الرقم ده، مش هيقدر يبقى متاح لحد ما يسدّد',
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _save, child: const Text('حفظ الأسعار')),
          ],
        );
      },
    );
  }
}
