import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../common/brand.dart';
import '../common/theme.dart';

/// هيكل شاشات الدخول: هيدر كحلي فيه خريطة مرسومة وطريق، وتحته كارت أبيض
/// فيه المحتوى، وعربية "راكنة" على حرف الكارت.
class AuthScaffold extends StatelessWidget {
  final Widget child;
  const AuthScaffold({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: qafMidnight,
      body: LayoutBuilder(builder: (context, box) {
        final top = MediaQuery.of(context).padding.top;
        final heroH = math.max(300.0, math.min(400.0, box.maxHeight * 0.44)) + top;
        return SingleChildScrollView(
          child: Column(children: [
            SizedBox(height: heroH, child: _Hero(topPadding: top)),
            Stack(clipBehavior: Clip.none, children: [
              Container(
                width: double.infinity,
                constraints: BoxConstraints(minHeight: math.max(0, box.maxHeight - heroH)),
                decoration: BoxDecoration(
                  color: s.surface,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
                ),
                child: SafeArea(
                  top: false,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: Padding(padding: const EdgeInsets.fromLTRB(24, 34, 24, 24), child: child),
                    ),
                  ),
                ),
              ),
              // العربية راكنة على حرف الكارت.
              PositionedDirectional(
                top: -46,
                end: 22,
                child: IgnorePointer(child: vehicleArt('economy', width: 128)),
              ),
            ]),
          ]),
        );
      }),
    );
  }
}

class _Hero extends StatelessWidget {
  final double topPadding;
  const _Hero({required this.topPadding});

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      Positioned.fill(child: CustomPaint(painter: CityPatternPainter(rtl: !isEnglish, route: true))),
      Padding(
        padding: EdgeInsets.fromLTRB(24, topPadding + 14, 24, 54),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(t('مشوار', 'Mishwar'),
                style: const TextStyle(
                    fontFamily: 'PlexArabic', color: Colors.white, fontSize: 28, fontWeight: FontWeight.w700, height: 1)),
            const SizedBox(width: 5),
            Container(width: 9, height: 9, decoration: const BoxDecoration(color: qafLime, shape: BoxShape.circle)),
            const Spacer(),
            const LangButton(color: Colors.white),
          ]),
          const Spacer(),
          Text.rich(
            TextSpan(children: [
              TextSpan(text: t('مشوارك جوه ', 'Rides in ')),
              TextSpan(text: t('15 مايو', '15th of May'), style: const TextStyle(color: qafLime)),
              TextSpan(text: t('\nبسعر تعرفه قبل ما تركب', '\npriced before you ride')),
            ]),
            style: const TextStyle(
                fontFamily: 'PlexArabic', color: Colors.white, fontSize: 28, fontWeight: FontWeight.w700, height: 1.3),
          ),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [
            _Pill(Icons.sell_outlined, t('سعر واضح', 'Clear price')),
            _Pill(Icons.payments_outlined, t('كاش', 'Cash')),
            _Pill(Icons.verified_user_outlined, t('سواقين متراجعين', 'Checked drivers')),
          ]),
        ]),
      ),
    ]);
  }
}

class _Pill extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Pill(this.icon, this.text);
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .08),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: Colors.white.withValues(alpha: .14)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 16, color: qafLime),
          const SizedBox(width: 6),
          Text(text, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
        ]),
      );
}

/// علم مصر صغير جنب كود الدولة.
class EgyptFlag extends StatelessWidget {
  const EgyptFlag({super.key});
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: SizedBox(
          width: 24,
          height: 16,
          child: Column(children: [
            Expanded(child: Container(color: const Color(0xFFCE1126))),
            Expanded(
              child: Container(
                color: Colors.white,
                alignment: Alignment.center,
                child: Container(width: 4, height: 3, color: const Color(0xFFC09300)),
              ),
            ),
            Expanded(child: Container(color: Colors.black)),
          ]),
        ),
      );
}
