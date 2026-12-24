import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import 'theme.dart';

/// ظل ناعم للكروت البيضا فوق الخلفية الفاتحة.
List<BoxShadow> softShadow(BuildContext context) => Theme.of(context).brightness == Brightness.dark
    ? const []
    : [
        BoxShadow(color: qafMidnight.withValues(alpha: .06), blurRadius: 18, offset: const Offset(0, 6)),
        BoxShadow(color: qafMidnight.withValues(alpha: .04), blurRadius: 3, offset: const Offset(0, 1)),
      ];

/// لوجو مشوار مايو (المربع وحرف الميم) بأي لون.
/// على الخلفية الكحلي بيبقى ليموني، وعلى الفاتح كحلي.
class BrandLogo extends StatelessWidget {
  final double height;
  final Color color;
  const BrandLogo({super.key, this.height = 32, this.color = qafLime});
  @override
  Widget build(BuildContext context) => Image.asset(
        'assets/brand/mark.png',
        height: height,
        width: height * 914 / 792,
        color: color,
        colorBlendMode: BlendMode.srcIn,
        filterQuality: FilterQuality.medium,
        semanticLabel: t('مشوار مايو', 'Mishwar Mayo'),
      );
}

/// اللوجو وجنبه اسم التطبيق.
class BrandMark extends StatelessWidget {
  /// لون الاسم. اللوجو بيبقى ليموني على الغامق وكحلي على الفاتح.
  final Color color;
  final double size;
  final bool showName;
  const BrandMark({super.key, this.color = Colors.white, this.size = 26, this.showName = true});
  @override
  Widget build(BuildContext context) {
    final onDark = color.computeLuminance() > .5;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      BrandLogo(height: size * 1.35, color: onDark ? qafLime : qafMidnight),
      if (showName) ...[
        SizedBox(width: size * .4),
        Text(t('مشوار مايو', 'Mishwar Mayo'),
            style: TextStyle(
                fontFamily: 'PlexArabic', color: color, fontSize: size * .78, fontWeight: FontWeight.w700, height: 1)),
      ],
    ]);
  }
}

/// هيدر كحلي فيه رسمة الشوارع (نفس شاشة الدخول).
/// [overlap]: قد إيه من تحت المحتوى بيطلع بره الخلفية الكحلي (علشان كارت يركب على الحرف).
class BrandHeader extends StatelessWidget {
  final Widget child;
  final double overlap;
  final bool route;
  final EdgeInsetsGeometry padding;
  final bool rounded;
  const BrandHeader({
    super.key,
    required this.child,
    this.overlap = 0,
    this.route = false,
    this.rounded = true,
    this.padding = const EdgeInsets.fromLTRB(20, 12, 20, 22),
  });

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    final radius = rounded ? const BorderRadius.vertical(bottom: Radius.circular(28)) : BorderRadius.zero;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Stack(children: [
      Positioned(
        left: 0,
        right: 0,
        top: 0,
        bottom: overlap,
        child: ClipRRect(
          borderRadius: radius,
          child: ColoredBox(
            color: qafMidnight,
            child: CustomPaint(painter: CityPatternPainter(rtl: !isEnglish, route: route)),
          ),
        ),
      ),
      Padding(
        padding: EdgeInsets.only(top: top),
        child: Padding(padding: padding, child: SizedBox(width: double.infinity, child: child)),
      ),
    ]),
    );
  }
}

/// هيدر شاشة فرعية: زرار رجوع وعنوان على خلفية كحلي.
class BrandAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final PreferredSizeWidget? bottom;
  const BrandAppBar({super.key, required this.title, this.subtitle, this.actions = const [], this.bottom});

  @override
  Size get preferredSize => Size.fromHeight((subtitle == null ? 64 : 78) + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) => AppBar(
        backgroundColor: qafMidnight,
        foregroundColor: Colors.white,
        toolbarHeight: subtitle == null ? 64 : 78,
        flexibleSpace: CustomPaint(painter: CityPatternPainter(rtl: !isEnglish)),
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: const TextStyle(
                  fontFamily: 'PlexArabic', color: Colors.white, fontSize: 21, fontWeight: FontWeight.w700)),
          if (subtitle != null)
            Text(subtitle!,
                style: TextStyle(
                    fontFamily: 'PlexArabic',
                    color: Colors.white.withValues(alpha: .7),
                    fontSize: 13,
                    fontWeight: FontWeight.w500)),
        ]),
        actions: actions,
        bottom: bottom,
      );
}

/// شوارع خفيفة، ومع [route] طريق ليموني من نقطة لنقطة، بنفس شكل خريطة التطبيق.
class CityPatternPainter extends CustomPainter {
  final bool rtl;
  final bool route;
  const CityPatternPainter({required this.rtl, this.route = false});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final street = Paint()
      ..color = Colors.white.withValues(alpha: .05)
      ..strokeWidth = 1.2;
    final avenue = Paint()
      ..color = Colors.white.withValues(alpha: .08)
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;

    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(w / 2, h / 2);
    canvas.rotate(-0.22);
    final big = w > h ? w : h;
    canvas.translate(-big, -big);
    for (double x = 0; x < big * 2; x += 34) {
      canvas.drawLine(Offset(x, 0), Offset(x, big * 2), street);
    }
    for (double y = 0; y < big * 2; y += 34) {
      canvas.drawLine(Offset(0, y), Offset(big * 2, y), street);
    }
    canvas.drawLine(Offset(big * .35, 0), Offset(big * .35, big * 2), avenue);
    canvas.drawLine(Offset(0, big * 1.08), Offset(big * 2, big * 1.08), avenue);
    canvas.restore();

    // تدرّج غامق من تحت علشان الكلام يبقى مقروء.
    final fade = Paint()
      ..shader = LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: [qafMidnight, qafMidnight.withValues(alpha: .55), qafMidnight.withValues(alpha: .15)],
        stops: const [0, .45, 1],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, fade);

    if (!route) return;
    double x(double f) => rtl ? w * (1 - f) : w * f;
    final a = Offset(x(.88), h * .17);
    final b = Offset(x(.58), h * .34);
    final path = Path()
      ..moveTo(a.dx, a.dy)
      ..lineTo(x(.88), h * .26)
      ..lineTo(x(.72), h * .26)
      ..lineTo(x(.72), h * .34)
      ..lineTo(b.dx, b.dy);
    canvas.drawPath(
        path,
        Paint()
          ..color = qafLime.withValues(alpha: .22)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 12
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round);
    canvas.drawPath(
        path,
        Paint()
          ..color = qafLime
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round);
    canvas.drawCircle(a, 9, Paint()..color = Colors.white);
    canvas.drawCircle(a, 4.5, Paint()..color = qafMidnight);
    canvas.drawRect(Rect.fromCenter(center: b, width: 16, height: 16), Paint()..color = Colors.white);
    canvas.drawRect(Rect.fromCenter(center: b, width: 7, height: 7), Paint()..color = qafMidnight);
  }

  @override
  bool shouldRepaint(covariant CityPatternPainter old) => old.rtl != rtl || old.route != route;
}

/// كارت أبيض بحواف مدورة وظل ناعم.
class SurfaceCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  final double radius;
  const SurfaceCard(
      {super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap, this.color, this.radius = 20});
  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: r, boxShadow: softShadow(context)),
      child: Material(
        color: color ?? Theme.of(context).colorScheme.surface,
        borderRadius: r,
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
      ),
    );
  }
}

/// أيقونة جوه مربع مدور بلون خفيف.
class IconBadge extends StatelessWidget {
  final IconData icon;
  final Color? color;
  final Color? background;
  final double size;
  const IconBadge(this.icon, {super.key, this.color, this.background, this.size = 42});
  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final c = color ?? s.primary;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background ?? c.withValues(alpha: Theme.of(context).brightness == Brightness.dark ? .18 : .09),
        borderRadius: BorderRadius.circular(size * .32),
      ),
      child: Icon(icon, color: c, size: size * .5),
    );
  }
}

/// عنوان قسم، ومعاه لينك اختياري على الناحية التانية.
class SectionTitle extends StatelessWidget {
  final String text;
  final String? action;
  final VoidCallback? onAction;
  const SectionTitle(this.text, {super.key, this.action, this.onAction});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
        child: Row(children: [
          Expanded(
              child: Text(text,
                  style: TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.onSurface))),
          if (action != null)
            InkWell(
              onTap: onAction,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Text(action!,
                    style: TextStyle(fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.tertiary)),
              ),
            ),
        ]),
      );
}

/// مجموعة صفوف قايمة جوه كارت واحد بفواصل خفيفة.
class MenuGroup extends StatelessWidget {
  final List<Widget> children;
  final String? title;
  const MenuGroup({super.key, required this.children, this.title});
  @override
  Widget build(BuildContext context) {
    final items = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) items.add(const Divider(indent: 70, height: 1));
      items.add(children[i]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (title != null)
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(6, 0, 6, 8),
          child: Text(title!,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  letterSpacing: .2)),
        ),
      SurfaceCard(padding: EdgeInsets.zero, child: Column(children: items)),
    ]);
  }
}

/// صف في القايمة: أيقونة ملونة، عنوان، وصف، وسهم.
class MenuRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Color? color;
  final Widget? trailing;
  final VoidCallback? onTap;
  const MenuRow(
      {super.key, required this.icon, required this.title, this.subtitle, this.color, this.trailing, this.onTap});
  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(children: [
          IconBadge(icon, color: color ?? s.primary, size: 42),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5, color: color)),
              if (subtitle != null)
                Text(subtitle!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: s.onSurfaceVariant, fontSize: 13)),
            ]),
          ),
          trailing ??
              Icon(isEnglish ? Icons.chevron_right : Icons.chevron_left, color: s.onSurfaceVariant.withValues(alpha: .6)),
        ]),
      ),
    );
  }
}

/// رقم كبير وتحته وصفه (للإحصائيات).
class StatTile extends StatelessWidget {
  final String value;
  final String label;
  final IconData? icon;
  final bool highlight;
  final bool dark;
  final Color? accent;
  final VoidCallback? onTap;
  const StatTile(
      {super.key,
      required this.value,
      required this.label,
      this.icon,
      this.highlight = false,
      this.dark = false,
      this.accent,
      this.onTap});
  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final bg = dark ? Colors.white.withValues(alpha: .08) : (highlight ? qafLime : s.surface);
    final fg = dark ? Colors.white : (highlight ? qafMidnight : s.onSurface);
    final sub = dark ? Colors.white.withValues(alpha: .7) : (highlight ? qafMidnight.withValues(alpha: .75) : s.onSurfaceVariant);
    final r = BorderRadius.circular(18);
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: r, boxShadow: dark || highlight ? const [] : softShadow(context)),
      child: Material(
        color: bg,
        borderRadius: r,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) ...[
                Icon(icon, size: 20, color: dark ? qafLime : (highlight ? qafMidnight : (accent ?? s.primary))),
                const SizedBox(height: 8),
              ],
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: fg, height: 1.1)),
              ),
              const SizedBox(height: 2),
              Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: sub)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// شارة حالة صغيرة ملونة.
class StatusPill extends StatelessWidget {
  final String text;
  final Color color;
  const StatusPill(this.text, {super.key, required this.color});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(99)),
        child: Text(text, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700)),
      );
}

/// صورة رمزية بأول حرف من الاسم.
class InitialAvatar extends StatelessWidget {
  final String name;
  final double radius;
  final bool onDark;
  const InitialAvatar(this.name, {super.key, this.radius = 24, this.onDark = false});
  @override
  Widget build(BuildContext context) => CircleAvatar(
        radius: radius,
        backgroundColor: onDark ? qafLime : qafMidnight,
        child: Text(name.trim().isEmpty ? '؟' : name.trim().characters.first,
            style: TextStyle(
                color: onDark ? qafMidnight : qafLime, fontSize: radius * .85, fontWeight: FontWeight.w700)),
      );
}

/// شاشة فاضية: رسمة وعنوان ووصف.
class EmptyState extends StatelessWidget {
  final String title;
  final String body;
  final String art;
  final IconData? icon;
  const EmptyState({super.key, required this.title, required this.body, this.art = 'economy', this.icon});
  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 150,
            height: 150,
            decoration: BoxDecoration(color: s.surface, shape: BoxShape.circle, boxShadow: softShadow(context)),
            alignment: Alignment.center,
            child: icon != null ? Icon(icon, size: 56, color: s.primary) : vehicleArt(art, width: 116),
          ),
          const SizedBox(height: 18),
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(body, textAlign: TextAlign.center, style: TextStyle(color: s.onSurfaceVariant)),
        ]),
      ),
    );
  }
}
