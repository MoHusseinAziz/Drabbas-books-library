// إعدادات مشروع Firebase (mishwar-mayo).
// الإعدادات دي مش سرية: بتتحط في أي تطبيق ويب، والحماية في firestore.rules.
// نسخة الآيفون هتتضاف لما نسجّلها في Firebase.
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    if (defaultTargetPlatform == TargetPlatform.android) return android;
    throw UnsupportedError('نسخة الآيفون لسه متسجلتش في Firebase.');
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyD47WGa-LbibrqehnpJD8TI09XdH2VGSpA',
    appId: '1:1073783766428:web:96193e87eb6ca6eba3dc59',
    messagingSenderId: '1073783766428',
    projectId: 'mishwar-mayo',
    authDomain: 'mishwar-mayo.firebaseapp.com',
    storageBucket: 'mishwar-mayo.firebasestorage.app',
  );

  /// من google-services.json (تطبيق mishwar-android).
  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyD3KnSvnPSuxS5sEzv8jPvdHLWexfp_4lc',
    appId: '1:1073783766428:android:e783a0d751222e7ca3dc59',
    messagingSenderId: '1073783766428',
    projectId: 'mishwar-mayo',
    storageBucket: 'mishwar-mayo.firebasestorage.app',
  );
}
