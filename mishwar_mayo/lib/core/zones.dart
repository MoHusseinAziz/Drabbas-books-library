import 'dart:math' as math;

/// منطقة في المدينة. gx/gy موقعها في شبكة المناطق، وبيتحسب منها بعد المشوار
/// (نفس المنطقة / منطقة جنبها / منطقة بعيدة).
class Zone {
  final String id;
  final String name;
  final int gx;
  final int gy;
  final double lat;
  final double lng;
  const Zone(this.id, this.name, this.gx, this.gy, this.lat, this.lng);
}

/// مكان معروف يقدر الراكب يختاره بسرعة.
class Place {
  final String id;
  final String name;
  final String zoneId;
  final double lat;
  final double lng;
  const Place(this.id, this.name, this.zoneId, this.lat, this.lng);
}

/// مركز مدينة 15 مايو (حسب ويكيبيديا: 29.831871 شمال، 31.360050 شرق).
const double cityLat = 29.8319;
const double cityLng = 31.3600;

// تقسيم المدينة حسب المصادر المنشورة (عقار مصر، عقار فيد، بروبرتي فايندر):
// المرحلة الأولى = مجاورات 1-12، الثانية = 13-24، الثالثة = 25-36،
// والامتداد = حي الياسمين وحي النرجس.
//
// TODO(أصحاب المشروع): الإحداثيات وترتيب المراحل جنب بعض (gx/gy) تقريبية،
// لأن المصادر مش بتقول كل مرحلة فين بالظبط. راجعوها على الطبيعة.
// الترتيب ده بيأثر على السعر (منطقة جنبها ولا بعيدة).
const List<Zone> zones = [
  Zone('P1', 'المرحلة الأولى (مجاورات 1-12)', 0, 0, 29.8420, 31.3500),
  Zone('P2', 'المرحلة الثانية (مجاورات 13-24)', 1, 0, 29.8380, 31.3630),
  Zone('P3', 'المرحلة الثالثة (مجاورات 25-36)', 1, 1, 29.8250, 31.3600),
  Zone('YAS', 'حي الياسمين (الامتداد)', 2, 1, 29.8200, 31.3760),
  Zone('NAR', 'حي النرجس (الامتداد)', 2, 2, 29.8100, 31.3700),
];

/// المجاورة رقم n تبع أنهي مرحلة.
String zoneForMugawra(int n) => n <= 12 ? 'P1' : n <= 24 ? 'P2' : 'P3';

Zone _z(String id) => zones.firstWhere((z) => z.id == id);

/// الأماكن: كل المجاورات من 1 لـ 36، والأحياء والمعالم المعروفة.
/// مكان المجاورة على الخريطة = مركز مرحلتها (لحد ما نعرف إحداثياتها الحقيقية).
final List<Place> places = [
  Place('mug3', 'مجاورة 3 (حي رجال الأعمال)', 'P1', _z('P1').lat, _z('P1').lng),
  Place('hospital', 'مستشفى 15 مايو العام', 'P2', _z('P2').lat, _z('P2').lng),
  Place('authority', 'جهاز مدينة 15 مايو', 'P2', _z('P2').lat, _z('P2').lng),
  for (var n = 1; n <= 36; n++)
    if (n != 3)
      Place('mug$n', 'مجاورة $n', zoneForMugawra(n),
          _z(zoneForMugawra(n)).lat, _z(zoneForMugawra(n)).lng),
];

Zone zoneById(String id) => zones.firstWhere((z) => z.id == id);

/// أقرب منطقة لنقطة على الخريطة.
Zone nearestZone(double lat, double lng) {
  Zone best = zones.first;
  double bestD = double.infinity;
  for (final z in zones) {
    final d = distanceMeters(lat, lng, z.lat, z.lng);
    if (d < bestD) {
      bestD = d;
      best = z;
    }
  }
  return best;
}

/// هل النقطة جوه حدود الخدمة (حوالي 6 كم من مركز المدينة)؟
bool insideServiceArea(double lat, double lng) =>
    distanceMeters(lat, lng, cityLat, cityLng) <= 6000;

/// المسافة بالمتر بين نقطتين (معادلة هافرساين).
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
