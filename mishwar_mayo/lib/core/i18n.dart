import 'package:flutter/foundation.dart';

/// لغة التطبيق: 'ar' (الأساسية) أو 'en'.
final appLang = ValueNotifier<String>('ar');

bool get isEnglish => appLang.value == 'en';

/// النص بلغة التطبيق الحالية: العربي الأول وبعده الإنجليزي.
String t(String ar, String en) => isEnglish ? en : ar;

/// "جنيه" بلغة التطبيق.
String egp(num v) => isEnglish ? 'EGP $v' : '$v ج';
