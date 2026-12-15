import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../data/demo_repo.dart';
import '../../data/repo.dart';
import '../common/theme.dart';

/// شاشة الدخول في وضع العرض: يختار يجرّب التطبيق كراكب أو سواق أو إدارة.
class DemoLoginScreen extends StatelessWidget {
  const DemoLoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    void go(Role r) => (Repo.instance as DemoRepo).signInAs(r);
    Widget option(IconData icon, String title, String sub, Role r, {bool main = false}) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Material(
            color: main ? qafMidnight : Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => go(r),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: main ? qafLime : Theme.of(context).colorScheme.surfaceContainerHighest,
                    child: Icon(icon, color: qafMidnight),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title,
                          style: t.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700, color: main ? qafLime : null)),
                      Text(sub, style: t.bodySmall?.copyWith(color: main ? qafIvory : null)),
                    ]),
                  ),
                  Icon(Icons.chevron_left, color: main ? qafLime : null),
                ]),
              ),
            ),
          ),
        );
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const SizedBox(height: 24),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text('مشوار',
                  style: t.displaySmall?.copyWith(fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.primary)),
              const SizedBox(width: 6),
              const CircleAvatar(radius: 6, backgroundColor: qafLime),
            ]),
            Text('توصيل جوه 15 مايو بسعر معروف', textAlign: TextAlign.center, style: t.bodyLarge),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: qafLime.withValues(alpha: .25),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'نسخة عرض: الخريطة والطرق والأسعار حقيقية، بس السواقين والركاب '
                'وهميين والبيانات بتتمسح لما تقفل الصفحة.',
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 24),
            option(Icons.person, 'جرّب كراكب', 'اطلب مشوار، وسواق وهمي هيقبل ويوصلك', Role.rider, main: true),
            option(Icons.drive_eta, 'جرّب كسواق', 'شغّل "متاح" وهيجيلك طلب من راكب وهمي', Role.driver),
            option(Icons.dashboard, 'لوحة الإدارة', 'السواقين والأسعار والرحلات', Role.admin),
          ],
        ),
      ),
    );
  }
}
