import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:mishwar_mayo/core/models.dart';
import 'package:mishwar_mayo/core/pricing.dart';
import 'package:mishwar_mayo/core/zones.dart';
import 'package:mishwar_mayo/data/routing.dart';
import 'package:mishwar_mayo/ui/auth/phone_login.dart';

void main() {
  group('الأسعار بالكيلو', () {
    const t = PriceTable();
    test('فتح العداد + الكيلو', () {
      expect(t.price(Vehicle.car, 2700), 24); // 10 + 5×2.7 = 23.5 ← 24
      expect(t.price(Vehicle.moto, 2700), 12); // 5 + 2.5×2.7 = 11.75 ← 12
    });
    test('أقل سعر', () {
      expect(t.price(Vehicle.car, 300), 20);
      expect(t.price(Vehicle.moto, 0), 10);
    });
    test('أقصى سعر', () {
      expect(t.price(Vehicle.car, 500000), PriceTable.maxFare);
    });
    test('العمولة', () {
      expect(t.commission(45), 5);
      expect(const PriceTable(commissionPercent: 0).commission(30), 0);
    });
    test('قراءة جدول ناقص أو قديم ترجع للأسعار الافتراضية', () {
      final old = PriceTable.fromMap({'car': [20, 30, 45], 'commissionPercent': 15});
      expect(old.car.perKm, PriceTable.defaultCar.perKm);
      expect(old.commissionPercent, 15);
      final p = PriceTable.fromMap(const PriceTable(car: Fare(12, 6, 25)).toMap());
      expect(p.car.minimum, 25);
      expect(p.car.perKm, 6);
    });
  });

  group('الأماكن', () {
    test('كل الأماكن جوه حدود الخدمة وأساميها مش متكررة', () {
      for (final p in places) {
        expect(insideServiceArea(p.lat, p.lng), isTrue, reason: p.name);
      }
      expect(places.map((p) => p.name).toSet().length, places.length);
    });
    test('أقرب مكان', () {
      final h = placeById('hospital');
      expect(nearestPlace(h.lat + 0.0001, h.lng).id, 'hospital');
    });
    test('بره المدينة', () {
      expect(insideServiceArea(30.0444, 31.2357), isFalse); // وسط القاهرة
    });
  });

  group('الطرق', () {
    test('قراءة رد OSRM', () {
      const body = '{"code":"Ok","routes":[{"distance":587.4,"duration":102.2,'
          '"geometry":{"type":"LineString","coordinates":[[31.36169,29.83325],[31.36285,29.82896]]}}]}';
      final r = Routing.parseOsrm(body)!;
      expect(r.meters, 587);
      expect(r.seconds, 102);
      expect(r.points.first, const LatLng(29.83325, 31.36169));
      expect(r.minutes, 2);
      expect(r.estimated, isFalse);
    });
    test('رد من غير طريق', () {
      expect(Routing.parseOsrm('{"code":"NoRoute","routes":[]}'), isNull);
    });
    test('التقدير لما OSRM مايردش', () {
      final a = placeById('businessmen'), b = placeById('m18');
      final r = Routing.estimate(LatLng(a.lat, a.lng), LatLng(b.lat, b.lng));
      expect(r.estimated, isTrue);
      expect(r.meters, greaterThan(distanceMeters(a.lat, a.lng, b.lat, b.lng)));
    });
  });

  group('خطوات الرحلة', () {
    test('السواق يمشي الرحلة بالترتيب بس', () {
      expect(canTransition(RideStatus.searching, RideStatus.accepted, Actor.driver), isTrue);
      expect(canTransition(RideStatus.accepted, RideStatus.arrived, Actor.driver), isTrue);
      expect(canTransition(RideStatus.arrived, RideStatus.ongoing, Actor.driver), isTrue);
      expect(canTransition(RideStatus.ongoing, RideStatus.completed, Actor.driver), isTrue);
      expect(canTransition(RideStatus.searching, RideStatus.completed, Actor.driver), isFalse);
      expect(canTransition(RideStatus.ongoing, RideStatus.cancelled, Actor.driver), isFalse);
    });
    test('الراكب يلغي قبل الركوب بس', () {
      expect(canTransition(RideStatus.searching, RideStatus.cancelled, Actor.rider), isTrue);
      expect(canTransition(RideStatus.accepted, RideStatus.cancelled, Actor.rider), isTrue);
      expect(canTransition(RideStatus.ongoing, RideStatus.cancelled, Actor.rider), isFalse);
    });
  });

  group('رقم الموبايل', () {
    test('صيغ مختلفة لنفس الرقم', () {
      for (final s in ['01012345678', '+201012345678', '00201012345678', '010 1234 5678', '٠١٠١٢٣٤٥٦٧٨']) {
        expect(normalizeEgyptPhone(s), '+201012345678', reason: s);
      }
    });
    test('أرقام غلط', () {
      for (final s in ['0101234567', '01312345678', '12345', '']) {
        expect(normalizeEgyptPhone(s), isNull, reason: s);
      }
    });
  });
}
