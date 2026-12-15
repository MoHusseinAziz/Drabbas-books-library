import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:mishwar_mayo/core/models.dart';
import 'package:mishwar_mayo/core/pricing.dart';
import 'package:mishwar_mayo/core/zones.dart';
import 'package:mishwar_mayo/data/routing.dart';
import 'package:mishwar_mayo/ui/auth/phone_login.dart';

void main() {
  group('الأسعار', () {
    const t = PriceTable();
    test('فتح العداد + الكيلو + الدقيقة', () {
      // اقتصادي: 10 + 4×2.7 + 0.5×6.67 = 24.13 ← 24
      expect(t.price(Vehicle.economy, 2700, 400), 24);
      // موتو: 5 + 2×2.7 + 0.25×6.67 = 12.07 ← 12
      expect(t.price(Vehicle.moto, 2700, 400), 12);
      // عائلي أغلى من مريح أغلى من اقتصادي
      expect(t.price(Vehicle.family, 5000, 600), greaterThan(t.price(Vehicle.comfort, 5000, 600)));
      expect(t.price(Vehicle.comfort, 5000, 600), greaterThan(t.price(Vehicle.economy, 5000, 600)));
    });
    test('أقل سعر', () {
      expect(t.price(Vehicle.economy, 300, 60), 20);
      expect(t.price(Vehicle.moto, 0, 0), 10);
    });
    test('أقصى سعر', () {
      expect(t.price(Vehicle.family, 500000, 30000), PriceTable.maxFare);
    });
    test('العمولة', () {
      expect(t.commission(45), 5);
      expect(const PriceTable(commissionPercent: 0).commission(30), 0);
    });
    test('قراءة جدول ناقص أو قديم ترجع للأسعار الافتراضية', () {
      final old = PriceTable.fromMap({'car': [20, 30, 45], 'commissionPercent': 15});
      expect(old.fare(Vehicle.economy).perKm, PriceTable.defaults[Vehicle.economy]!.perKm);
      expect(old.commissionPercent, 15);
      expect(old.debtLimit, 300);
      final p = PriceTable.fromMap(const PriceTable(fares: {
        Vehicle.economy: Fare(12, 6, 1, 25),
      }).toMap());
      expect(p.fare(Vehicle.economy).minimum, 25);
      expect(p.fare(Vehicle.economy).perMin, 1);
      expect(p.fare(Vehicle.moto).minimum, PriceTable.defaults[Vehicle.moto]!.minimum);
    });
    test('المفتاح القديم car بيتقري اقتصادي', () {
      expect(VehicleX.parse('car'), Vehicle.economy);
      expect(VehicleX.parse('family'), Vehicle.family);
    });
  });

  group('حساب السواق', () {
    test('المديونية والإيقاف', () {
      const l = DriverLedger(trips: 10, collected: 300, commission: 30, settled: 10);
      expect(l.owed, 20);
      expect(l.net, 270);
      expect(l.blocked(19), isTrue);
      expect(l.blocked(20), isFalse);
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

  group('لينك المتابعة', () {
    test('الرمز طويل وعشوائي', () {
      final a = newShareToken(), b = newShareToken();
      expect(a.length, 24);
      expect(a, isNot(b));
      expect(RegExp(r'^[A-Za-z0-9]+$').hasMatch(a), isTrue);
    });
    test('اللينك بيعرض الاسم الأول بس ومن غير أرقام', () {
      final r = Ride(
        id: 'r1',
        riderId: 'u1',
        riderName: 'محمد علي حسن',
        riderPhone: '01000000001',
        driverName: 'أحمد سمير',
        driverPhone: '01000000002',
        driverPlate: 'ط ص ر ٤٨٢١',
        vehicle: Vehicle.economy,
        pickup: const Spot('أ', 29.83, 31.36),
        dropoff: const Spot('ب', 29.82, 31.37),
        price: 24,
        status: RideStatus.ongoing,
      );
      final t = SharedTrip.fromRide('tok', r);
      expect(t.riderName, 'محمد');
      expect(t.driverName, 'أحمد');
      expect(t.toMap().toString(), isNot(contains('0100000000')));
      final back = SharedTrip.fromMap('tok', t.toMap());
      expect(back.status, RideStatus.ongoing);
      expect(back.plate, 'ط ص ر ٤٨٢١');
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
