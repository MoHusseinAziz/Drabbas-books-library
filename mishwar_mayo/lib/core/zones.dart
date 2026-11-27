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

/// مركز مدينة 15 مايو تقريباً.
const double cityLat = 29.8560;
const double cityLng = 31.3820;

// TODO(أصحاب المشروع): بدّلوا الأسماء والإحداثيات دي بأحياء ومجاورات 15 مايو
// الحقيقية. الإحداثيات دي تقريبية للتجربة بس.
const List<Zone> zones = [
  Zone('A', 'الحي الأول', 0, 0, 29.8640, 31.3720),
  Zone('B', 'الحي الثاني', 1, 0, 29.8640, 31.3820),
  Zone('C', 'الحي الثالث', 2, 0, 29.8640, 31.3920),
  Zone('D', 'الحي الرابع', 0, 1, 29.8480, 31.3720),
  Zone('E', 'الحي الخامس', 1, 1, 29.8480, 31.3820),
  Zone('F', 'الحي السادس', 2, 1, 29.8480, 31.3920),
];

const List<Place> places = [
  Place('mawqaf', 'موقف الميكروباص', 'B', 29.8600, 31.3800),
  Place('souq', 'السوق التجاري', 'C', 29.8620, 31.3890),
  Place('hospital', 'المستشفى', 'E', 29.8510, 31.3840),
  Place('schools', 'المدارس', 'D', 29.8510, 31.3750),
  Place('gate', 'مدخل المدينة', 'F', 29.8440, 31.3960),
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

/// هل النقطة جوه حدود الخدمة (حوالي 4 كم من مركز المدينة)؟
bool insideServiceArea(double lat, double lng) =>
    distanceMeters(lat, lng, cityLat, cityLng) <= 4000;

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
