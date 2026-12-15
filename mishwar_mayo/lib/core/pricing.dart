/// فئات المشاوير. المفتاح القديم 'car' بيتقري كـ "اقتصادي".
enum Vehicle { economy, comfort, family, moto }

extension VehicleX on Vehicle {
  String get label => switch (this) {
        Vehicle.economy => 'اقتصادي',
        Vehicle.comfort => 'مريح',
        Vehicle.family => 'عائلي',
        Vehicle.moto => 'موتو',
      };

  String get hint => switch (this) {
        Vehicle.economy => 'عربية ملاكي عادية',
        Vehicle.comfort => 'عربية أحدث وتكييف',
        Vehicle.family => 'ميني فان لحد 7 أفراد',
        Vehicle.moto => 'فرد واحد، أسرع في الزحمة',
      };

  int get seats => switch (this) {
        Vehicle.economy || Vehicle.comfort => 4,
        Vehicle.family => 7,
        Vehicle.moto => 1,
      };

  bool get isCar => this != Vehicle.moto;

  String get key => name;

  static Vehicle parse(String s) => switch (s) {
        'moto' => Vehicle.moto,
        'comfort' => Vehicle.comfort,
        'family' => Vehicle.family,
        _ => Vehicle.economy, // 'economy' أو 'car' القديم
      };
}

/// تسعيرة فئة: فتح العداد + (كيلو × سعر الكيلو) + (دقيقة × سعر الدقيقة)،
/// وما يقلش عن أقل سعر.
class Fare {
  final double base;
  final double perKm;
  final double perMin;
  final int minimum;
  const Fare(this.base, this.perKm, this.perMin, this.minimum);

  int priceFor(int meters, int seconds) {
    final p = (base + perKm * meters / 1000 + perMin * seconds / 60).round();
    return p < minimum ? minimum : p;
  }

  Map<String, dynamic> toMap() => {'base': base, 'perKm': perKm, 'perMin': perMin, 'min': minimum};

  static Fare fromMap(dynamic m, Fare fallback) {
    if (m is! Map) return fallback;
    final b = m['base'], k = m['perKm'], t = m['perMin'] ?? 0, n = m['min'];
    if (b is! num || k is! num || t is! num || n is! num) return fallback;
    return Fare(b.toDouble(), k.toDouble(), t.toDouble(), n.toInt());
  }
}

/// جدول الأسعار والعمولة اللي الإدارة بتعدّله.
class PriceTable {
  final Map<Vehicle, Fare> fares;
  final int commissionPercent;

  /// أقصى مديونية عمولة على السواق قبل ما يتوقف عن استقبال الطلبات.
  final int debtLimit;

  static const defaults = {
    Vehicle.economy: Fare(10, 4, 0.5, 20),
    Vehicle.comfort: Fare(15, 5.5, 0.75, 30),
    Vehicle.family: Fare(20, 7, 1, 40),
    Vehicle.moto: Fare(5, 2, 0.25, 10),
  };

  /// أعلى سعر مسموح لرحلة جوه المدينة (حماية من أي رقم غلط).
  static const int maxFare = 500;

  const PriceTable({this.fares = defaults, this.commissionPercent = 10, this.debtLimit = 300});

  factory PriceTable.fromMap(Map<String, dynamic>? m) {
    if (m == null) return const PriceTable();
    return PriceTable(
      fares: {for (final v in Vehicle.values) v: Fare.fromMap(m[v.key], defaults[v]!)},
      commissionPercent: (m['commissionPercent'] as num?)?.toInt() ?? 10,
      debtLimit: (m['debtLimit'] as num?)?.toInt() ?? 300,
    );
  }

  Map<String, dynamic> toMap() => {
        for (final v in Vehicle.values) v.key: fare(v).toMap(),
        'commissionPercent': commissionPercent,
        'debtLimit': debtLimit,
      };

  Fare fare(Vehicle v) => fares[v] ?? defaults[v]!;

  /// السعر التقديري حسب المسافة الحقيقية على الطريق (متر) والوقت (ثانية).
  int price(Vehicle v, int meters, int seconds) {
    final p = fare(v).priceFor(meters, seconds);
    return p > maxFare ? maxFare : p;
  }

  int commission(int fare) => (fare * commissionPercent / 100).round();
}

/// حساب السواق: العمولة اللي عليه من الرحلات الكاش ناقص اللي سدده.
class DriverLedger {
  final int trips;
  final int collected; // اللي استلمه كاش من الركاب
  final int commission; // عمولة التطبيق على الرحلات دي
  final int settled; // اللي سدده للإدارة
  const DriverLedger({this.trips = 0, this.collected = 0, this.commission = 0, this.settled = 0});

  int get owed => commission - settled;
  int get net => collected - commission;

  /// السواق يتوقف عن استقبال طلبات لو مديونيته عدّت الحد.
  bool blocked(int limit) => owed > limit;
}
