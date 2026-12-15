// إعدادات مشروع Firebase (mishwar-mayo).
// الإعدادات دي مش سرية: بتتحط في أي تطبيق ويب، والحماية في firestore.rules.
// نسخ أندرويد وآيفون هتتضاف لما نسجّلهم في Firebase (flutterfire configure).
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    throw UnsupportedError('نسخة الموبايل لسه متسجلتش في Firebase. شغّل flutterfire configure.');
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyD47WGa-LbibrqehnpJD8TI09XdH2VGSpA',
    appId: '1:1073783766428:web:96193e87eb6ca6eba3dc59',
    messagingSenderId: '1073783766428',
    projectId: 'mishwar-mayo',
    authDomain: 'mishwar-mayo.firebaseapp.com',
    storageBucket: 'mishwar-mayo.firebasestorage.app',
  );
}
