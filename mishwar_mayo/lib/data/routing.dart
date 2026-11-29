import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../core/zones.dart';

/// الطريق بين نقطتين: المسافة الحقيقية على الشوارع والوقت وشكل الطريق.
class RouteInfo {
  final int meters;
  final int seconds;
  final List<LatLng> points;

  /// true لو OSRM مردّش واتحسب تقريبي (خط مستقيم × 1.3).
  final bool estimated;

  const RouteInfo(this.meters, this.seconds, this.points, {this.estimated = false});

  int get minutes {
    // وقت OSRM متفائل شوية جوه المدن، فبنزوده 35%.
    final m = (seconds * 1.35 / 60).round();
    return m < 2 ? 2 : m;
  }

  String get km => (meters / 1000).toStringAsFixed(1);
}

/// حساب الطرق بخدمة OSRM المجانية (بيانات OpenStreetMap).
///
/// ملحوظة: السيرفر العام router.project-osrm.org للتجربة بس، ومسموح
/// طلب واحد في الثانية تقريباً. قبل الإطلاق الكبير يتشغّل OSRM على سيرفر
/// خاص بيكم (مجاني ومفتوح المصدر)، وتتغير قيمة [baseUrl].
class Routing {
  static String baseUrl = 'https://router.project-osrm.org';
  static final _cache = <String, RouteInfo>{};

  static Future<RouteInfo> route(LatLng a, LatLng b) async {
    final key = '${a.latitude.toStringAsFixed(5)},${a.longitude.toStringAsFixed(5)}'
        '|${b.latitude.toStringAsFixed(5)},${b.longitude.toStringAsFixed(5)}';
    final hit = _cache[key];
    if (hit != null) return hit;
    try {
      final url = Uri.parse('$baseUrl/route/v1/driving/'
          '${a.longitude},${a.latitude};${b.longitude},${b.latitude}'
          '?overview=full&geometries=geojson');
      final res = await http.get(url).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final r = parseOsrm(res.body);
        if (r != null) return _cache[key] = r;
      }
    } catch (_) {/* نرجع للتقدير */}
    return estimate(a, b);
  }

  /// قراءة رد OSRM. بترجع null لو الرد مش فيه طريق.
  static RouteInfo? parseOsrm(String body) {
    final j = jsonDecode(body);
    if (j is! Map || j['code'] != 'Ok') return null;
    final routes = j['routes'];
    if (routes is! List || routes.isEmpty) return null;
    final r = routes.first as Map;
    final coords = (r['geometry']['coordinates'] as List)
        .map((c) => LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()))
        .toList();
    return RouteInfo((r['distance'] as num).round(), (r['duration'] as num).round(), coords);
  }

  /// تقدير لو مفيش نت أو OSRM واقع: خط مستقيم × 1.3، بسرعة 25 كم/ساعة.
  static RouteInfo estimate(LatLng a, LatLng b) {
    final m = (distanceMeters(a.latitude, a.longitude, b.latitude, b.longitude) * 1.3).round();
    return RouteInfo(m, (m / (25000 / 3600)).round(), [a, b], estimated: true);
  }
}
