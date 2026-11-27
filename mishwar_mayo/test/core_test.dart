import 'package:flutter_test/flutter_test.dart';
import 'package:mishwar_mayo/core/models.dart';
import 'package:mishwar_mayo/core/pricing.dart';
import 'package:mishwar_mayo/core/zones.dart';
import 'package:mishwar_mayo/ui/auth/phone_login.dart';

void main() {
  group('الأسعار', () {
    const t = PriceTable();
    test('نفس الحي / حي جنبه / حي بعيد', () {
      expect(t.price(Vehicle.car, zoneById('P1'), zoneById('P1')), 20);
      expect(t.price(Vehicle.car, zoneById('P1'), zoneById('P2')), 30);
      expect(t.price(Vehicle.car, zoneById('P1'), zoneById('P3')), 30); // قطري = جنبه
      expect(t.price(Vehicle.car, zoneById('P1'), zoneById('YAS')), 45);
      expect(t.price(Vehicle.moto, zoneById('P1'), zoneById('NAR')), 25);
    });
    test('السعر نفسه في الاتجاهين', () {
      for (final a in zones) {
        for (final b in zones) {
          expect(t.price(Vehicle.car, a, b), t.price(Vehicle.car, b, a));
        }
      }
    });
    test('العمولة', () {
      expect(t.commission(45), 5); // 4.5 تتقرب لـ 5
      expect(const PriceTable(commissionPercent: 0).commission(30), 0);
    });
    test('قراءة جدول ناقص ترجع للأسعار الافتراضية', () {
      final p = PriceTable.fromMap({'car': [1, 2]});
      expect(p.car, [20, 30, 45]);
      expect(PriceTable.fromMap(null).moto, [10, 15, 25]);
    });
  });

  group('المناطق', () {
    test('كل مجاورة تبع مرحلتها', () {
      expect(zoneForMugawra(1), 'P1');
      expect(zoneForMugawra(12), 'P1');
      expect(zoneForMugawra(13), 'P2');
      expect(zoneForMugawra(36), 'P3');
      expect(places.where((p) => p.id.startsWith('mug')).length, 36);
    });
    test('أقرب منطقة لمركز كل منطقة هي نفسها', () {
      for (final z in zones) {
        expect(nearestZone(z.lat, z.lng).id, z.id);
      }
    });
    test('حدود الخدمة', () {
      expect(insideServiceArea(cityLat, cityLng), isTrue);
      expect(insideServiceArea(30.0444, 31.2357), isFalse); // وسط القاهرة
    });
    test('كل الأماكن جوه حدود الخدمة', () {
      for (final p in places) {
        expect(insideServiceArea(p.lat, p.lng), isTrue, reason: p.name);
      }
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
      expect(canTransition(RideStatus.searching, RideStatus.accepted, Actor.rider), isFalse);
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
