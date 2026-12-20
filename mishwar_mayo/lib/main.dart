import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';

import 'core/i18n.dart';
import 'core/models.dart';
import 'data/demo_repo.dart';
import 'data/repo.dart';
import 'firebase_options.dart';
import 'ui/admin/admin_home.dart';
import 'ui/auth/demo_login.dart';
import 'ui/auth/phone_login.dart';
import 'ui/auth/profile_setup.dart';
import 'ui/common/theme.dart';
import 'ui/driver/driver_home.dart';
import 'ui/rider/rider_home.dart';
import 'ui/track/track_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // ?demo=1 في اللينك بيفتح نسخة العرض حتى بعد ربط Firebase.
  final demo = Uri.base.queryParameters['demo'] == '1';
  await loadAppLang();
  try {
    if (demo) throw StateError('demo');
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    Repo.instance = FirebaseRepo();
  } catch (_) {
    // لسه مفيش مشروع Firebase متوصّل: نشتغل في وضع العرض التجريبي.
    Repo.instance = DemoRepo();
  }
  runApp(const MishwarApp());
}

class MishwarApp extends StatelessWidget {
  const MishwarApp({super.key});

  @override
  Widget build(BuildContext context) {
    // تغيير اللغة بيعيد بناء التطبيق كله (والإنجليزي من الشمال لليمين).
    return ValueListenableBuilder<String>(
      valueListenable: appLang,
      builder: (context, lang, _) => MaterialApp(
        key: ValueKey(lang),
        title: t('مشوار مايو', 'Mishwar Mayo'),
        debugShowCheckedModeBanner: false,
        locale: lang == 'en' ? const Locale('en') : const Locale('ar', 'EG'),
        supportedLocales: const [Locale('ar', 'EG'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        // لينك متابعة رحلة (?track=...) بيفتح شاشة المتابعة من غير تسجيل دخول.
        home: _trackToken() != null ? TrackScreen(token: _trackToken()!) : const AuthGate(),
      ),
    );
  }
}

String? _trackToken() {
  final t = Uri.base.queryParameters['track'];
  return (t != null && RegExp(r'^[A-Za-z0-9]{20,40}$').hasMatch(t)) ? t : null;
}

/// بيحدد يفتح أنهي شاشة: تسجيل دخول، بيانات أول مرة، راكب، سواق، ولا إدارة.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<String?>(
      stream: Repo.instance.authState(),
      builder: (context, auth) {
        if (auth.connectionState == ConnectionState.waiting) return const LoadingScreen();
        if (auth.data == null) {
          return Repo.instance.isDemo ? const DemoLoginScreen() : const PhoneLoginScreen();
        }
        return StreamBuilder<AppUser?>(
          key: ValueKey(auth.data!),
          stream: Repo.instance.watchMe(),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) return const LoadingScreen();
            final me = snap.data;
            if (me == null) return const ProfileSetupScreen();
            if (me.suspended && !me.role.isStaff) {
              return MessageScreen(
                icon: Icons.block,
                title: t('حسابك موقوف', 'Your account is suspended'),
                body: t('الإدارة وقفت الحساب ده. لو شايف إن ده غلط، كلّم خدمة العملاء.',
                    'This account was suspended by the admin team. If you think this is a mistake, contact support.'),
                action: OutlinedButton(onPressed: Repo.instance.signOut, child: Text(t('خروج', 'Sign out'))),
              );
            }
            return switch (me.role) {
              Role.rider => RiderHome(me: me),
              Role.driver => DriverHome(me: me),
              Role.admin || Role.staff => AdminHome(me: me),
            };
          },
        );
      },
    );
  }
}
