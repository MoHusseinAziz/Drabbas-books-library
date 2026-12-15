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
    final s = Theme.of(context).colorScheme;
    Widget item(IconData icon, String title, {String? sub, Color? color, VoidCallback? onTap}) => ListTile(
          leading: CircleAvatar(
              backgroundColor: s.surfaceContainerHighest, child: Icon(icon, color: color ?? s.onSurface, size: 20)),
          title: Text(title, style: TextStyle(fontWeight: FontWeight.w600, color: color)),
          subtitle: sub == null ? null : Text(sub),
          trailing: const Icon(Icons.chevron_left),
          onTap: onTap,
        );
    return Scaffold(
      appBar: AppBar(title: const Text('حسابي')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: s.surface, borderRadius: BorderRadius.circular(18)),
            child: Row(children: [
              CircleAvatar(
                radius: 32,
                backgroundColor: qafMidnight,
                child: Text(me.name.isEmpty ? '؟' : me.name.characters.first,
                    style: const TextStyle(color: qafLime, fontSize: 26, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(me.name, style: displayStyle(context, size: 22)),
                  Text(me.phone, textDirection: TextDirection.ltr, style: TextStyle(color: s.onSurfaceVariant)),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          Container(
            decoration: BoxDecoration(color: s.surface, borderRadius: BorderRadius.circular(18)),
            child: Column(children: [
              item(Icons.home_outlined, 'البيت', sub: me.saved['home']?.name ?? 'لسه متحفظش',
                  onTap: () => showMsg(context, 'احفظ البيت من الصفحة الرئيسية')),
              item(Icons.work_outline, 'الشغل', sub: me.saved['work']?.name ?? 'لسه متحفظش',
                  onTap: () => showMsg(context, 'احفظ الشغل من الصفحة الرئيسية')),
              item(Icons.support_agent, 'المساعدة والبلاغات', sub: 'بلّغ عن مشكلة أو اسأل',
                  onTap: () => reportProblem(context, me)),
              item(Icons.shield_outlined, 'الأمان',
                  sub: 'زرار الطوارئ ومشاركة الرحلة متاحين أثناء أي رحلة',
                  onTap: () => showMsg(context, 'أثناء الرحلة: زرار "الأمان" بيبلغ الإدارة ويتصل بالنجدة 122')),
            ]),
          ),
          const SizedBox(height: 16),
          Container(
            decoration: BoxDecoration(color: s.surface, borderRadius: BorderRadius.circular(18)),
            child: Column(children: [
              item(Icons.logout, 'خروج', onTap: () => Repo.instance.signOut()),
              item(Icons.delete_forever, 'حذف الحساب',
                  sub: 'بيمسح بياناتك نهائياً', color: s.error, onTap: () => _confirmDelete(context)),
            ]),
          ),
          const SizedBox(height: 16),
          Center(child: Text('مشوار مايو · نسخة 1.1', style: TextStyle(color: s.onSurfaceVariant, fontSize: 12))),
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
