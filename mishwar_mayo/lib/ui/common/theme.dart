import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

// ألوان ثيم قاف (qafed.com)
const qafMidnight = Color(0xFF040345); // الأساسي: كحلي غامق
const qafLime = Color(0xFFB9FA3C); // المميز: أخضر ليموني
const qafIvory = Color(0xFFF4F4F4); // الخلفية
const qafInk = Color(0xFF1A1A1A); // الكتابة
const qafRoyal = Color(0xFF0202B9); // اللينكات
const qafGreen = Color(0xFF1E7B4E); // الكاش والنجاح

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final scheme = ColorScheme.fromSeed(seedColor: qafMidnight, brightness: b).copyWith(
    primary: dark ? qafLime : qafMidnight,
    onPrimary: dark ? qafMidnight : const Color(0xFFF7FDEB),
    secondary: qafLime,
    onSecondary: qafMidnight,
    tertiary: qafRoyal,
    surface: dark ? const Color(0xFF100F33) : Colors.white,
    onSurface: dark ? qafIvory : qafInk,
    surfaceContainerHighest: dark ? const Color(0xFF1A1946) : const Color(0xFFEDEDF2),
  );
  final surface2 = dark ? const Color(0xFF1A1946) : const Color(0xFFEDEDF2);
  final r14 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: dark ? const Color(0xFF07061F) : qafIvory,
    fontFamily: 'PlexArabic',
    splashFactory: InkSparkle.splashFactory,
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? const Color(0xFF07061F) : qafIvory,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
          fontFamily: 'PlexArabic', fontSize: 22, fontWeight: FontWeight.w700, color: scheme.onSurface),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(54),
        textStyle: const TextStyle(fontFamily: 'PlexArabic', fontSize: 17, fontWeight: FontWeight.w700),
        shape: r14,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        side: BorderSide(color: surface2, width: 1.5),
        textStyle: const TextStyle(fontFamily: 'PlexArabic', fontWeight: FontWeight.w600),
        shape: r14,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
          textStyle: const TextStyle(fontFamily: 'PlexArabic', fontWeight: FontWeight.w600)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface2,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: scheme.primary, width: 2)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: surface2,
      side: BorderSide.none,
      shape: const StadiumBorder(),
      labelStyle: TextStyle(fontFamily: 'PlexArabic', fontWeight: FontWeight.w600, color: scheme.onSurface),
    ),
    cardTheme: CardThemeData(
      color: scheme.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: qafLime.withValues(alpha: dark ? .25 : .55),
      labelTextStyle: WidgetStatePropertyAll(
          TextStyle(fontFamily: 'PlexArabic', fontSize: 12, fontWeight: FontWeight.w600, color: scheme.onSurface)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: qafMidnight,
      contentTextStyle: const TextStyle(fontFamily: 'PlexArabic', color: qafIvory),
      shape: r14,
    ),
    dividerTheme: DividerThemeData(color: surface2, space: 1),
  );
}

/// ستايل عنوان كبير للشاشات (زي "رايح فين؟").
TextStyle displayStyle(BuildContext c, {double size = 28}) => TextStyle(
    fontFamily: 'PlexArabic', fontSize: size, fontWeight: FontWeight.w700, height: 1.2,
    color: Theme.of(c).colorScheme.onSurface);

/// صورة الفئة (اقتصادي/مريح/عائلي/موتو).
Widget vehicleArt(String key, {double width = 76}) =>
    Image.asset('assets/vehicles/$key.png', width: width, fit: BoxFit.contain);

/// زرار دايري عائم فوق الخريطة.
class MapButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  const MapButton({super.key, required this.icon, required this.tooltip, required this.onTap});
  @override
  Widget build(BuildContext context) => Material(
        color: Theme.of(context).colorScheme.surface,
        shape: const CircleBorder(),
        elevation: 3,
        shadowColor: Colors.black38,
        child: IconButton(tooltip: tooltip, icon: Icon(icon), onPressed: onTap),
      );
}

/// شريط صغير فوق الدرج.
class SheetHandle extends StatelessWidget {
  const SheetHandle({super.key});
  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          width: 40,
          height: 4,
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(2)),
        ),
      );
}

/// لوحة عربية مصرية (أزرق "مصر" فوق والأرقام تحت).
class EgyptPlate extends StatelessWidget {
  final String text;
  const EgyptPlate(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          border: Border.all(color: Theme.of(context).colorScheme.onSurface, width: 2),
          borderRadius: BorderRadius.circular(6),
          color: Colors.white,
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 104,
            color: const Color(0xFF2B6CB0),
            padding: const EdgeInsets.symmetric(vertical: 1),
            child: const Text('مصر  EGYPT',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w700)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            child: Text(text,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.black, letterSpacing: 1)),
          ),
        ]),
      );
}

void showMsg(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg), duration: Duration(seconds: msg.length > 60 ? 10 : 4)));
}

Future<void> callNumber(BuildContext context, String phone) async {
  final ok = await launchUrl(Uri(scheme: 'tel', path: phone));
  if (!ok && context.mounted) showMsg(context, 'الرقم: $phone');
}

/// فتح جوجل ماب على نقطة معينة (للسواق).
Future<void> openNavigation(double lat, double lng) => launchUrl(
      Uri.parse(
          'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng'),
      mode: LaunchMode.externalApplication,
    );

class LoadingScreen extends StatelessWidget {
  const LoadingScreen({super.key});
  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}

class MessageScreen extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  final Widget? action;
  const MessageScreen(
      {super.key,
      required this.icon,
      required this.title,
      required this.body,
      this.action});

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 64, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(height: 16),
                  Text(title,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 8),
                  Text(body, textAlign: TextAlign.center),
                  if (action != null) ...[const SizedBox(height: 24), action!],
                ],
              ),
            ),
          ),
        ),
      );
}
