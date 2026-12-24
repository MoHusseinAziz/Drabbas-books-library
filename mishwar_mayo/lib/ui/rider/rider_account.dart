import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../core/models.dart';
import '../../core/pricing.dart';
import '../../data/repo.dart';
import '../common/brand.dart';
import '../common/theme.dart';
import 'ride_tracking.dart' show FareBreakdown;

/// حساب الراكب: رحلاتي وإيصالاتها، البلاغات، حذف الحساب، الخروج.
class RiderAccountScreen extends StatelessWidget {
  final AppUser me;
  const RiderAccountScreen({super.key, required this.me});

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final stats = me.riderStats;
    return Scaffold(
      body: ListView(padding: EdgeInsets.zero, children: [
        BrandHeader(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text(t('حسابي', 'Account'),
                  style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w700)),
              const Spacer(),
              const LangButton(color: Colors.white),
            ]),
            const SizedBox(height: 16),
            Row(children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: qafLime, width: 2)),
                child: InitialAvatar(me.name, radius: 32, onDark: true),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(me.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w700)),
                  Text(me.phone,
                      textDirection: TextDirection.ltr,
                      style: TextStyle(color: Colors.white.withValues(alpha: .7), fontSize: 14)),
                ]),
              ),
            ]),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: StatTile(
                  dark: true,
                  icon: Icons.star_rounded,
                  value: stats.avg == null ? t('جديد', 'New') : stats.avg!.toStringAsFixed(1),
                  label: t('تقييمك من السواقين', 'Your rating from drivers'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: StatTile(
                  dark: true,
                  icon: Icons.payments_outlined,
                  value: t('كاش', 'Cash'),
                  label: t('طريقة الدفع', 'Payment method'),
                ),
              ),
            ]),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (me.owedFee > 0) ...[
              MenuGroup(children: [
                MenuRow(
                  icon: Icons.receipt_long,
                  title: t('رسوم إلغاء عليك', 'Cancellation fee due'),
                  subtitle: t('${me.owedFee} ج، بتتدفع مع مشوارك الجاي', 'EGP ${me.owedFee}, paid with your next trip'),
                  color: s.error,
                  onTap: () => showMsg(context, t('الرسوم بتتضاف لسعر مشوارك الجاي وتدفعها كاش للسواق.',
                      'The fee is added to your next trip and paid in cash to the driver.')),
                ),
              ]),
              const SizedBox(height: 18),
            ],
            MenuGroup(title: t('أماكنك', 'Your places'), children: [
              MenuRow(
                  icon: Icons.home_rounded,
                  title: t('البيت', 'Home'),
                  subtitle: me.saved['home']?.name ?? t('لسه متحفظش', 'Not saved yet'),
                  onTap: () => showMsg(context, t('احفظ البيت من الصفحة الرئيسية', 'Save your home from the home screen'))),
              MenuRow(
                  icon: Icons.work_rounded,
                  title: t('الشغل', 'Work'),
                  subtitle: me.saved['work']?.name ?? t('لسه متحفظش', 'Not saved yet'),
                  onTap: () =>
                      showMsg(context, t('احفظ الشغل من الصفحة الرئيسية', 'Save your work place from the home screen'))),
            ]),
            const SizedBox(height: 18),
            MenuGroup(title: t('الإعدادات والمساعدة', 'Settings & help'), children: [
              MenuRow(
                  icon: Icons.translate,
                  title: t('اللغة', 'Language'),
                  subtitle: isEnglish ? 'English' : 'العربية',
                  onTap: () => setAppLang(isEnglish ? 'ar' : 'en')),
              MenuRow(
                  icon: Icons.support_agent,
                  title: t('المساعدة والبلاغات', 'Help & reports'),
                  subtitle: t('بلّغ عن مشكلة أو اسأل', 'Report a problem or ask'),
                  onTap: () => reportProblem(context, me)),
              MenuRow(
                  icon: Icons.shield_outlined,
                  color: qafGreen,
                  title: t('الأمان', 'Safety'),
                  subtitle: t('زرار الطوارئ ومشاركة الرحلة متاحين أثناء أي رحلة',
                      'The SOS button and trip sharing are available on every trip'),
                  onTap: () => showMsg(context, t('أثناء الرحلة: زرار "الأمان" بيبلغ الإدارة ويتصل بالنجدة 122',
                      'During a trip, the "Safety" button alerts the team and calls the police on 122'))),
              MenuRow(
                  icon: Icons.privacy_tip_outlined,
                  title: t('الخصوصية والشروط', 'Privacy & terms'),
                  subtitle: t('إزاي بنتعامل مع بياناتك', 'How we handle your data'),
                  onTap: () => openSite('privacy.html')),
            ]),
            const SizedBox(height: 18),
            MenuGroup(children: [
              MenuRow(icon: Icons.logout, title: t('خروج', 'Sign out'), onTap: () => Repo.instance.signOut()),
              MenuRow(
                  icon: Icons.delete_forever,
                  title: t('حذف الحساب', 'Delete account'),
                  subtitle: t('بيمسح بياناتك نهائياً', 'Permanently erases your data'),
                  color: s.error,
                  onTap: () => confirmDeleteAccount(context)),
            ]),
            const SizedBox(height: 22),
            const LegalLinks(),
            const SizedBox(height: 8),
            Center(
                child: Text('${t('مشوار مايو', 'Mishwar Mayo')} · ${t('نسخة', 'version')} $kAppVersion',
                    style: TextStyle(color: s.onSurfaceVariant, fontSize: 12))),
          ]),
        ),
      ]),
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
