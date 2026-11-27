import 'package:geolocator/geolocator.dart';

/// الحصول على موقع الموبايل، مع طلب الإذن من المستخدم.
class LocationService {
  static Future<bool> _ensurePermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) return false;
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) {
      p = await Geolocator.requestPermission();
    }
    return p == LocationPermission.always || p == LocationPermission.whileInUse;
  }

  /// الموقع الحالي، أو null لو المستخدم رفض أو الـ GPS مقفول.
  static Future<Position?> current() async {
    try {
      if (!await _ensurePermission()) return null;
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
    } catch (_) {
      return null;
    }
  }

  /// متابعة موقع السواق أثناء الرحلة (كل ما يتحرك 25 متر).
  static Stream<Position> track() async* {
    if (!await _ensurePermission()) return;
    yield* Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 25,
      ),
    );
  }
}
