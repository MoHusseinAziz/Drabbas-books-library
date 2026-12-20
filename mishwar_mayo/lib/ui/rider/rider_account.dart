import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../core/models.dart';
import '../../core/pricing.dart';
import '../../data/repo.dart';
import '../common/theme.dart';
import 'ride_tracking.dart' show FareBreakdown;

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
          trailing: Icon(isEnglish ? Icons.chevron_right : Icons.chevron_left),
          onTap: onTap,
        );
    return Scaffold(
      appBar: AppBar(title: Text(t('حسابي', 'Account'))),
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
                  const SizedBox(height: 4),
                  Row(children: [
                    ScoreChip(me.riderStats.avg),
                    const SizedBox(width: 6),
                    Text(t('تقييمك من السواقين', 'Your rating from drivers'),
                        style: TextStyle(color: s.onSurfaceVariant, fontSize: 12)),
                  ]),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          Container(
            decoration: BoxDecoration(color: s.surface, borderRadius: BorderRadius.circular(18)),
            child: Column(children: [
              item(Icons.home_outlined, t('البيت', 'Home'), sub: me.saved['home']?.name ?? t('لسه متحفظش', 'Not saved yet'),
                  onTap: () => showMsg(context, t('احفظ البيت من الصفحة الرئيسية', 'Save your home from the home screen'))),
              item(Icons.work_outline, t('الشغل', 'Work'), sub: me.saved['work']?.name ?? t('لسه متحفظش', 'Not saved yet'),
                  onTap: () => showMsg(context, t('احفظ الشغل من الصفحة الرئيسية', 'Save your work place from the home screen'))),
              if (me.owedFee > 0)
                item(Icons.receipt_long, t('رسوم إلغاء عليك', 'Cancellation fee due'),
                    sub: t('${me.owedFee} ج، بتتدفع مع مشوارك الجاي', 'EGP ${me.owedFee}, paid with your next trip'),
                    color: s.error,
                    onTap: () => showMsg(context, t('الرسوم بتتضاف لسعر مشوارك الجاي وتدفعها كاش للسواق.',
                        'The fee is added to your next trip and paid in cash to the driver.'))),
              item(Icons.translate, t('اللغة', 'Language'), sub: isEnglish ? 'English' : 'العربية',
                  onTap: () => setAppLang(isEnglish ? 'ar' : 'en')),
              item(Icons.support_agent, t('المساعدة والبلاغات', 'Help & reports'), sub: t('بلّغ عن مشكلة أو اسأل', 'Report a problem or ask'),
                  onTap: () => reportProblem(context, me)),
              item(Icons.shield_outlined, t('الأمان', 'Safety'),
                  sub: t('زرار الطوارئ ومشاركة الرحلة متاحين أثناء أي رحلة', 'The SOS button and trip sharing are available on every trip'),
                  onTap: () => showMsg(context, t('أثناء الرحلة: زرار "الأمان" بيبلغ الإدارة ويتصل بالنجدة 122',
                      'During a trip, the "Safety" button alerts the team and calls the police on 122'))),
              item(Icons.privacy_tip_outlined, t('الخصوصية والشروط', 'Privacy & terms'),
                  sub: t('إزاي بنتعامل مع بياناتك', 'How we handle your data'), onTap: () => openSite('privacy.html')),
            ]),
          ),
          const SizedBox(height: 16),
          Container(
            decoration: BoxDecoration(color: s.surface, borderRadius: BorderRadius.circular(18)),
            child: Column(children: [
              item(Icons.logout, t('خروج', 'Sign out'), onTap: () => Repo.instance.signOut()),
              item(Icons.delete_forever, t('حذف الحساب', 'Delete account'),
                  sub: t('بيمسح بياناتك نهائياً', 'Permanently erases your data'), color: s.error, onTap: () => confirmDeleteAccount(context)),
            ]),
          ),
          const SizedBox(height: 16),
          const LegalLinks(),
          const SizedBox(height: 8),
          Center(child: Text('${t('مشوار مايو', 'Mishwar Mayo')} · ${t('نسخة', 'version')} $kAppVersion', style: TextStyle(color: s.onSurfaceVariant, fontSize: 12))),
        ],
      ),
    );
  }

}

Future<void> confirmDeleteAccount(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(t('تحذف حسابك؟', 'Delete your account?')),
      content: Text(t('بياناتك هتتمسح ومش هتقدر ترجعها. رحلاتك القديمة بتفضل عند الإدارة للمحاسبة.',
          'Your data will be erased and cannot be recovered. Past trips stay with the team for accounting.')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('لا', 'No'))),
        TextButton(onPressed: () => Navigator.pop(c, true), child: Text(t('أيوه، احذف', 'Yes, delete'))),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  try {
    await Repo.instance.deleteAccount();
  } catch (_) {
    // Firebase بيطلب تسجيل دخول حديث قبل الحذف.
    if (context.mounted) {
      showMsg(context, t('سجّل دخول تاني وبعدين احذف الحساب', 'Please sign in again, then delete your account'));
    }
    await Repo.instance.signOut();
  }
}

String _date(DateTime? d) => d == null ? '' : '${d.day}/${d.month}/${d.year} ${fmtTime(d)}';

/// إيصال الرحلة.
void showReceipt(BuildContext context, Ride r, AppUser me) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(t('إيصال الرحلة', 'Trip receipt'), textAlign: TextAlign.center, style: Theme.of(c).textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(egp(r.status == RideStatus.cancelled ? r.cancelFee : r.toPay), textAlign: TextAlign.center,
            style: Theme.of(c).textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        FareBreakdown(ride: r),
        const SizedBox(height: 8),
        _row(t('من', 'From'), r.pickup.name),
        _row(t('إلى', 'To'), r.dropoff.name),
        _row(t('الفئة', 'Type'), r.vehicle.label),
        if (r.distanceM > 0) _row(t('المسافة التقديرية', 'Est. distance'), '${(r.distanceM / 1000).toStringAsFixed(1)} ${t('كم', 'km')}'),
        _row(t('السواق', 'Driver'), r.driverName ?? '—'),
        _row(t('العربية', 'Car'), [r.driverCar ?? '—', if ((r.driverColor ?? '').isNotEmpty) r.driverColor!].join(' · ')),
        _row(t('اللوحة', 'Plate'), r.driverPlate ?? '—'),
        _row(t('الدفع', 'Payment'), t('كاش', 'Cash')),
        if (r.scheduledAt != null) _row(t('ميعاد الحجز', 'Booked for'), _date(r.scheduledAt)),
        _row(t('التاريخ', 'Date'), _date(r.createdAt)),
        _row(t('الحالة', 'Status'), r.status.riderLabel),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () {
            Navigator.pop(c);
            reportProblem(context, me, rideId: r.id);
          },
          icon: const Icon(Icons.flag_outlined),
          label: Text(t('بلّغ عن مشكلة في الرحلة دي', 'Report a problem with this trip')),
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
      title: Text(t('بلّغ عن مشكلة', 'Report a problem')),
      content: TextField(
        controller: text,
        maxLines: 4,
        decoration: InputDecoration(hintText: t('احكيلنا حصل إيه', 'Tell us what happened')),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('إلغاء', 'Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(t('ابعت', 'Send'))),
      ],
    ),
  );
  if (ok != true || text.text.trim().isEmpty) return;
  await Repo.instance.createReport(me: me, type: ReportType.complaint, rideId: rideId, text: text.text.trim());
  if (context.mounted) showMsg(context, t('البلاغ وصل للإدارة، وهيتواصلوا معاك.', 'Your report reached the team. They will contact you.'));
}
