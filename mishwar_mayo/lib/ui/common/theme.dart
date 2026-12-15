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
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: dark ? const Color(0xFF07061F) : qafIvory,
    fontFamily: 'sans-serif',
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    ),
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
