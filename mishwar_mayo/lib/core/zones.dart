import 'dart:math' as math;

import 'i18n.dart';
import 'pricing.dart' show ServiceArea;

/// مكان معروف في المدينة يقدر الراكب يختاره بسرعة.
class Place {
  final String id;
  final String nameAr;
  final String kindAr;
  final double lat;
  final double lng;
  final String nameEn;
  final String kindEn;
  const Place(this.id, this.nameAr, this.kindAr, this.lat, this.lng, this.nameEn, this.kindEn);

  String get name => t(nameAr, nameEn);
  String get kind => t(kindAr, kindEn);
}

/// مركز مدينة 15 مايو (حسب ويكيبيديا: 29.831871 شمال، 31.360050 شرق).
const double cityLat = 29.8319;
const double cityLng = 31.3600;

/// أماكن حقيقية في 15 مايو، بإحداثياتها من خريطة OpenStreetMap
/// (اتجمعت من بيانات OpenFreeMap في نوفمبر 2026).
const List<Place> places = [
  Place('businessmen', 'حي رجال الأعمال', 'حي', 29.83325, 31.36169, 'Businessmen District', 'District'),
  Place('hospital', 'مستشفى 15 مايو النموذجي', 'مستشفى', 29.82896, 31.36285, '15th of May Model Hospital', 'Hospital'),
  Place('authority', 'جهاز مدينة 15 مايو', 'مصالح حكومية', 29.82646, 31.36437, '15th of May City Authority', 'Government'),
  Place('othaim', 'العثيم مايو', 'سوبر ماركت', 29.82767, 31.36997, 'Othaim Mayo', 'Supermarket'),
  Place('souq12', 'سوق مجاورة 12', 'سوق', 29.81912, 31.36134, 'Neighborhood 12 Market', 'Market'),
  Place('omar', 'ميدان عمر بن الخطاب', 'ميدان', 29.84125, 31.36478, 'Omar Ibn El-Khattab Square', 'Square'),
  Place('sadat', 'ميدان السادات', 'ميدان', 29.84210, 31.37531, 'El-Sadat Square', 'Square'),
  Place('tawhid', 'ميدان التوحيد والنور', 'ميدان', 29.82866, 31.37030, 'El-Tawhid wel Nour Square', 'Square'),
  Place('shaarawy', 'ميدان الشيخ الشعراوي', 'ميدان', 29.83062, 31.37567, 'Sheikh El-Shaarawy Square', 'Square'),
  Place('nasr', 'ميدان النصر', 'ميدان', 29.83799, 31.37701, 'El-Nasr Square', 'Square'),
  Place('m18', 'ميدان مجاورة 18', 'ميدان', 29.83291, 31.38203, 'Neighborhood 18 Square', 'Square'),
  Place('h1', 'حي ح - مجاورة 1', 'حي ح', 29.83763, 31.36340, 'District H - Neighborhood 1', 'District H'),
  Place('j10', 'حي ج - مجاورة 10', 'حي ج', 29.82158, 31.36721, 'District J - Neighborhood 10', 'District J'),
  Place('z9', 'حي زين - مجاورة 9', 'حي زين', 29.82434, 31.35591, 'District Z - Neighborhood 9', 'District Z'),
  Place('e4', 'حي هـ - مجاورة 4', 'حي هـ', 29.83902, 31.35978, 'District E - Neighborhood 4', 'District E'),
  Place('w7', 'حي و - مجاورة 7', 'حي و', 29.82646, 31.35815, 'District W - Neighborhood 7', 'District W'),
];

Place placeById(String id) => places.firstWhere((p) => p.id == id);

/// أقرب مكان معروف لنقطة على الخريطة (علشان نسمّي النقطة اللي دوس عليها).
Place nearestPlace(double lat, double lng) {
  Place best = places.first;
  double bestD = double.infinity;
  for (final p in places) {
    final d = distanceMeters(lat, lng, p.lat, p.lng);
    if (d < bestD) {
      bestD = d;
      best = p;
    }
  }
  return best;
}

/// نطاق الخدمة الحالي، بيتحدث من إعدادات الإدارة أول ما الأسعار توصل.
ServiceArea serviceArea = ServiceArea.city;

/// هل النقطة جوه حدود الخدمة اللي الإدارة محدداها؟
bool insideServiceArea(double lat, double lng) => serviceArea.contains(lat, lng);

/// المسافة بالمتر بين نقطتين في خط مستقيم (معادلة هافرساين).
double distanceMeters(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371000.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(lat2 - lat1);
  final dLng = rad(lng2 - lng1);
  final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(rad(lat1)) *
          math.cos(rad(lat2)) *
          math.sin(dLng / 2) *
          math.sin(dLng / 2);
  return 2 * r * math.asin(math.sqrt(a));
}
