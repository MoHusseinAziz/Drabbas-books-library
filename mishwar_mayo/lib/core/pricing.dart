enum Vehicle { car, moto }

extension VehicleX on Vehicle {
  String get label => this == Vehicle.car ? 'عربية' : 'موتو';
  String get key => name;
  static Vehicle parse(String s) => s == 'moto' ? Vehicle.moto : Vehicle.car;
}

/// تسعيرة نوع مركبة: فتح عداد + سعر الكيلو، وما يقلش عن أقل سعر.
class Fare {
  final double base;
  final double perKm;
  final int minimum;
  const Fare(this.base, this.perKm, this.minimum);

  int priceFor(int meters) {
    final p = (base + perKm * meters / 1000).round();
    return p < minimum ? minimum : p;
  }

  Map<String, dynamic> toMap() => {'base': base, 'perKm': perKm, 'min': minimum};

  static Fare fromMap(dynamic m, Fare fallback) {
    if (m is! Map) return fallback;
    final b = m['base'], k = m['perKm'], n = m['min'];
    if (b is! num || k is! num || n is! num) return fallback;
    return Fare(b.toDouble(), k.toDouble(), n.toInt());
  }
}

/// جدول الأسعار اللي الإدارة بتعدّله.
class PriceTable {
  final Fare car;
  final Fare moto;
  final int commissionPercent;

  static const defaultCar = Fare(10, 5, 20);
  static const defaultMoto = Fare(5, 2.5, 10);

  /// أعلى سعر مسموح لرحلة جوه المدينة (حماية من أي رقم غلط).
  static const int maxFare = 500;

  const PriceTable({
    this.car = defaultCar,
    this.moto = defaultMoto,
    this.commissionPercent = 10,
  });

  factory PriceTable.fromMap(Map<String, dynamic>? m) {
    if (m == null) return const PriceTable();
    return PriceTable(
      car: Fare.fromMap(m['car'], defaultCar),
      moto: Fare.fromMap(m['moto'], defaultMoto),
      commissionPercent: (m['commissionPercent'] as num?)?.toInt() ?? 10,
    );
  }

  Map<String, dynamic> toMap() => {
        'car': car.toMap(),
        'moto': moto.toMap(),
        'commissionPercent': commissionPercent,
      };

  Fare fare(Vehicle v) => v == Vehicle.car ? car : moto;

  /// السعر حسب المسافة الحقيقية على الطريق بالمتر.
  int price(Vehicle v, int meters) {
    final p = fare(v).priceFor(meters);
    return p > maxFare ? maxFare : p;
  }

  int commission(int fare) => (fare * commissionPercent / 100).round();
}
