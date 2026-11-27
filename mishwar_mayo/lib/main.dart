import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';

import 'core/models.dart';
import 'data/repo.dart';
import 'firebase_options.dart';
import 'ui/admin/admin_home.dart';
import 'ui/auth/phone_login.dart';
import 'ui/auth/profile_setup.dart';
import 'ui/common/theme.dart';
import 'ui/driver/driver_home.dart';
import 'ui/rider/rider_home.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  String? setupError;
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  } catch (e) {
    setupError = '$e';
  }
  runApp(MishwarApp(setupError: setupError));
}

class MishwarApp extends StatelessWidget {
  final String? setupError;
  const MishwarApp({super.key, this.setupError});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'مشوار مايو',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar', 'EG'),
      supportedLocales: const [Locale('ar', 'EG')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      home: setupError != null
          ? MessageScreen(
              icon: Icons.build,
              title: 'التطبيق لسه مش متوصّل',
              body: 'محتاجين نربط التطبيق بمشروع Firebase الأول (التفاصيل في README).\n\n$setupError',
            )
          : const AuthGate(),
    );
  }
}

/// بيحدد يفتح أنهي شاشة: تسجيل دخول، بيانات أول مرة، راكب، سواق، ولا إدارة.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, auth) {
        if (auth.connectionState == ConnectionState.waiting) return const LoadingScreen();
        if (auth.data == null) return const PhoneLoginScreen();
        return StreamBuilder<AppUser?>(
          key: ValueKey(auth.data!.uid),
          stream: Repo.instance.watchMe(),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) return const LoadingScreen();
            final me = snap.data;
            if (me == null) return const ProfileSetupScreen();
            return switch (me.role) {
              Role.rider => RiderHome(me: me),
              Role.driver => DriverHome(me: me),
              Role.admin => const AdminHome(),
            };
          },
        );
      },
    );
  }
}
