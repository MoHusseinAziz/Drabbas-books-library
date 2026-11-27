// الملف ده مؤقت. لما تعملوا مشروع Firebase شغّلوا الأمر:
//   flutterfire configure
// وهو هيكتب مكانه الملف الحقيقي فيه بيانات مشروعكم.
// (التفاصيل في README.md)
import 'package:firebase_core/firebase_core.dart';

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform => throw UnsupportedError(
        'لسه مفيش مشروع Firebase متوصّل. شغّل flutterfire configure الأول.',
      );
}
