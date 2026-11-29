import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/pricing.dart';
import '../../data/repo.dart';
import '../common/theme.dart';

/// لوحة التحكم: تفتح من الموبايل أو من الكمبيوتر (نسخة الويب).
class AdminHome extends StatelessWidget {
  const AdminHome({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('لوحة التحكم'),
          actions: [
            IconButton(
                tooltip: 'خروج',
                icon: const Icon(Icons.logout),
                onPressed: () => Repo.instance.auth.signOut()),
          ],
          bottom: const TabBar(tabs: [
            Tab(text: 'السواقين'),
            Tab(text: 'الرحلات'),
            Tab(text: 'الأسعار'),
          ]),
        ),
        body: const TabBarView(children: [_Drivers(), _Rides(), _Prices()]),
      ),
    );
  }
}

class _Drivers extends StatelessWidget {
  const _Drivers();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<AppUser>>(
      stream: Repo.instance.watchDrivers(),
      builder: (context, snap) {
        final all = [...?snap.data];
        // المستنيين الموافقة الأول
        all.sort((a, b) => (a.driverStatus?.index ?? 0).compareTo(b.driverStatus?.index ?? 0));
        if (all.isEmpty) {
          return const Center(child: Text('لسه مفيش سواقين مسجلين.'));
        }
        return ListView.separated(
          padding: const EdgeInsets.all(12),
          itemCount: all.length,
          separatorBuilder: (_, _) => const Divider(),
          itemBuilder: (context, i) {
            final d = all[i];
            final status = switch (d.driverStatus) {
              DriverStatus.approved => d.online ? 'متاح دلوقتي' : 'مقبول',
              DriverStatus.blocked => 'موقوف',
              _ => 'مستني الموافقة',
            };
            return ListTile(
              leading: CircleAvatar(child: Text(d.name.isEmpty ? '؟' : d.name.characters.first)),
              title: Text(d.name),
              subtitle: Text(
                '${d.vehicle?.label ?? ''} · ${d.carModel ?? ''} · ${d.plate ?? ''}\n'
                '${d.phone} · $status'
                '${d.rating == null ? '' : ' · ★ ${d.rating!.toStringAsFixed(1)}'}',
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
            );
          },
        );
      },
    );
  }
}

class _Rides extends StatelessWidget {
  const _Rides();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return StreamBuilder<PriceTable>(
      stream: Repo.instance.watchPrices(),
      builder: (context, pSnap) {
        final prices = pSnap.data ?? const PriceTable();
        return StreamBuilder<List<Ride>>(
          stream: Repo.instance.watchRecentRides(),
          builder: (context, snap) {
            final rides = snap.data ?? const [];
            final done = rides.where((r) => r.status == RideStatus.completed).toList();
            final total = done.fold<int>(0, (a, r) => a + r.price);
            final fee = done.fold<int>(0, (a, r) => a + prices.commission(r.price));
            return ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Text('آخر ${rides.length} طلب: ${done.length} رحلة خلصت، '
                    'إجمالي الأجرة $total جنيه، وعمولتكم $fee جنيه',
                    style: t.titleSmall),
                const SizedBox(height: 8),
                ...rides.map((r) => ListTile(
                      title: Text('${r.pickup.name} ← ${r.dropoff.name}'),
                      subtitle: Text('${r.riderName} · ${r.driverName ?? 'لسه مفيش سواق'}'
                          '\n${r.status.riderLabel}'),
                      isThreeLine: true,
                      trailing: Text('${r.price} ج'),
                    )),
              ],
            );
          },
        );
      },
    );
  }
}

class _Prices extends StatefulWidget {
  const _Prices();
  @override
  State<_Prices> createState() => _PricesState();
}

class _PricesState extends State<_Prices> {
  // [فتح العداد، الكيلو، أقل سعر] لكل نوع
  final _car = List.generate(3, (_) => TextEditingController());
  final _moto = List.generate(3, (_) => TextEditingController());
  final _commission = TextEditingController();
  bool _loaded = false;

  void _fill(PriceTable p) {
    void set(List<TextEditingController> c, Fare f) {
      c[0].text = _fmt(f.base);
      c[1].text = _fmt(f.perKm);
      c[2].text = '${f.minimum}';
    }

    set(_car, p.car);
    set(_moto, p.moto);
    _commission.text = '${p.commissionPercent}';
    _loaded = true;
  }

  String _fmt(double v) => v == v.roundToDouble() ? '${v.toInt()}' : '$v';

  Fare? _read(List<TextEditingController> c) {
    final b = double.tryParse(c[0].text.trim());
    final k = double.tryParse(c[1].text.trim());
    final m = int.tryParse(c[2].text.trim());
    if (b == null || k == null || m == null || b < 0 || k <= 0 || k > 100 || m < 5 || m > PriceTable.maxFare) {
      return null;
    }
    return Fare(b, k, m);
  }

  Future<void> _save() async {
    final car = _read(_car), moto = _read(_moto);
    final com = int.tryParse(_commission.text.trim());
    if (car == null || moto == null || com == null || com < 0 || com > 50) {
      showMsg(context, 'راجع الأرقام: الكيلو أكبر من صفر، وأقل سعر 5 جنيه على الأقل، والعمولة من 0 لـ 50%');
      return;
    }
    await Repo.instance.savePrices(PriceTable(car: car, moto: moto, commissionPercent: com));
    if (mounted) showMsg(context, 'الأسعار اتحفظت، وهتظهر للركاب على طول');
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<PriceTable>(
      stream: Repo.instance.watchPrices(),
      builder: (context, snap) {
        if (!_loaded && snap.hasData) _fill(snap.data!);
        Widget field(TextEditingController c) => Padding(
              padding: const EdgeInsets.all(4),
              child: TextField(
                  controller: c,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textAlign: TextAlign.center,
                  decoration: const InputDecoration(isDense: true, suffixText: 'ج')),
            );
        const labels = ['فتح العداد', 'لكل كيلو', 'أقل سعر'];
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Table(
              columnWidths: const {0: FlexColumnWidth(1.4)},
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              children: [
                const TableRow(children: [Text(''), Text('عربية'), Text('موتو')]),
                for (var i = 0; i < 3; i++)
                  TableRow(children: [Text(labels[i]), field(_car[i]), field(_moto[i])]),
              ],
            ),
            const SizedBox(height: 8),
            const Text('السعر = فتح العداد + (الكيلو × المسافة الحقيقية على الطريق)، '
                'وما يقلش عن أقل سعر. أقصى سعر للرحلة ${PriceTable.maxFare} جنيه.'),
            const SizedBox(height: 16),
            TextField(
              controller: _commission,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'عمولة التطبيق من كل رحلة', suffixText: '%'),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _save, child: const Text('حفظ الأسعار')),
          ],
        );
      },
    );
  }
}
