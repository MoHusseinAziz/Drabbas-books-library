import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/pricing.dart';
import '../../data/repo.dart';
import '../common/theme.dart';

/// حساب الراكب: رحلاتي وإيصالاتها، البلاغات، حذف الحساب، الخروج.
class RiderAccountScreen extends StatelessWidget {
  final AppUser me;
  const RiderAccountScreen({super.key, required this.me});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('حسابي')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(children: [
            CircleAvatar(
              radius: 30,
              backgroundColor: qafMidnight,
              child: Text(me.name.isEmpty ? '؟' : me.name.characters.first,
                  style: const TextStyle(color: qafLime, fontSize: 24, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(me.name, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                Text(me.phone, textDirection: TextDirection.ltr),
              ]),
            ),
          ]),
          const SizedBox(height: 20),
          Text('رحلاتي', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          StreamBuilder<List<Ride>>(
            stream: Repo.instance.watchMyRides(),
            builder: (context, snap) {
              final rides = snap.data ?? const [];
              if (rides.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text('لسه مفيش رحلات.'),
                );
              }
              return Column(
                children: rides
                    .map((r) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(r.status == RideStatus.completed ? Icons.receipt_long : Icons.cancel_outlined),
                          title: Text('${r.pickup.name} ← ${r.dropoff.name}', maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text('${_date(r.createdAt)} · ${r.vehicle.label} · ${r.status.riderLabel}'),
                          trailing: Text('${r.price} ج'),
                          onTap: () => showReceipt(context, r, me),
                        ))
                    .toList(),
              );
            },
          ),
          const Divider(height: 32),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.support_agent),
            title: const Text('بلّغ عن مشكلة'),
            onTap: () => reportProblem(context, me),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.logout),
            title: const Text('خروج'),
            onTap: () {
              Navigator.of(context).pop();
              Repo.instance.signOut();
            },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.delete_forever, color: Theme.of(context).colorScheme.error),
            title: Text('حذف الحساب', style: TextStyle(color: Theme.of(context).colorScheme.error)),
            subtitle: const Text('بيمسح بياناتك نهائياً'),
            onTap: () => _confirmDelete(context),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('تحذف حسابك؟'),
        content: const Text('بياناتك هتتمسح ومش هتقدر ترجعها. رحلاتك القديمة بتفضل عند الإدارة للمحاسبة.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('لا')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('أيوه، احذف')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    Navigator.of(context).pop();
    try {
      await Repo.instance.deleteAccount();
    } catch (_) {
      // Firebase بيطلب تسجيل دخول حديث قبل الحذف.
      await Repo.instance.signOut();
    }
  }
}

String _date(DateTime? d) {
  if (d == null) return '';
  final t = TimeOfDay.fromDateTime(d);
  return '${d.day}/${d.month} ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

/// إيصال الرحلة.
void showReceipt(BuildContext context, Ride r, AppUser me) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (c) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('إيصال الرحلة', textAlign: TextAlign.center, style: Theme.of(c).textTheme.titleLarge),
        const SizedBox(height: 8),
        Text('${r.price} ج.م', textAlign: TextAlign.center,
            style: Theme.of(c).textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        _row('من', r.pickup.name),
        _row('إلى', r.dropoff.name),
        _row('الفئة', r.vehicle.label),
        if (r.distanceM > 0) _row('المسافة', '${(r.distanceM / 1000).toStringAsFixed(1)} كم'),
        if (r.durationS > 0) _row('الوقت التقديري', '${(r.durationS * 1.35 / 60).round()} دقيقة'),
        _row('السواق', r.driverName ?? '—'),
        _row('اللوحة', r.driverPlate ?? '—'),
        _row('الدفع', 'كاش'),
        _row('التاريخ', _date(r.createdAt)),
        _row('الحالة', r.status.riderLabel),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () {
            Navigator.pop(c);
            reportProblem(context, me, rideId: r.id);
          },
          icon: const Icon(Icons.flag_outlined),
          label: const Text('بلّغ عن مشكلة في الرحلة دي'),
        ),
      ]),
    ),
  );
}

Widget _row(String k, String v) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        SizedBox(width: 110, child: Text(k, style: const TextStyle(color: Colors.grey))),
        Expanded(child: Text(v, style: const TextStyle(fontWeight: FontWeight.w600))),
      ]),
    );

/// شكوى أو بلاغ عن مشكلة، بيوصل للوحة الإدارة.
Future<void> reportProblem(BuildContext context, AppUser me, {String? rideId}) async {
  final text = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('بلّغ عن مشكلة'),
      content: TextField(
        controller: text,
        maxLines: 4,
        decoration: const InputDecoration(hintText: 'احكيلنا حصل إيه'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('ابعت')),
      ],
    ),
  );
  if (ok != true || text.text.trim().isEmpty) return;
  await Repo.instance.createReport(me: me, type: ReportType.complaint, rideId: rideId, text: text.text.trim());
  if (context.mounted) showMsg(context, 'البلاغ وصل للإدارة، وهيتواصلوا معاك.');
}
