import 'i18n.dart';

/// فئات المشاوير. المفتاح القديم 'car' بيتقري كـ "اقتصادي".
enum Vehicle { economy, comfort, family, moto }

extension VehicleX on Vehicle {
  String get label => switch (this) {
        Vehicle.economy => t('اقتصادي', 'Economy'),
        Vehicle.comfort => t('مريح', 'Comfort'),
        Vehicle.family => t('عائلي', 'Family'),
        Vehicle.moto => t('موتو', 'Moto'),
      };

  String get hint => switch (this) {
        Vehicle.economy => t('عربية ملاكي عادية', 'Everyday car'),
        Vehicle.comfort => t('عربية أحدث وتكييف', 'Newer car with A/C'),
        Vehicle.family => t('ميني فان لحد 7 أفراد', 'Minivan, up to 7 people'),
        Vehicle.moto => t('فرد واحد، أسرع في الزحمة', 'One rider, faster in traffic'),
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

/// نطاق التشغيل: دايرة حوالين نقطة، والإدارة بتحددها من الخريطة.
class ServiceArea {
  final double lat;
  final double lng;
  final int radiusM;
  const ServiceArea(this.lat, this.lng, this.radiusM);

  static const city = ServiceArea(29.8319, 31.3600, 6000);

  /// نفس الحسبة المستخدمة في قواعد الحماية (تقريب مسطّح كفاية لمدينة).
  bool contains(double la, double lo) {
    final dx = (lo - lng) * 96500;
    final dy = (la - lat) * 111000;
    return dx * dx + dy * dy <= radiusM * radiusM;
  }

  Map<String, dynamic> toMap() => {'lat': lat, 'lng': lng, 'radiusM': radiusM};

  static ServiceArea fromMap(dynamic m) {
    if (m is! Map) return city;
    final a = m['lat'], b = m['lng'], r = m['radiusM'];
    if (a is! num || b is! num || r is! num) return city;
    return ServiceArea(a.toDouble(), b.toDouble(), r.toInt());
  }
}

/// جدول الأسعار والعمولة والإعدادات اللي الإدارة بتعدّلها.
class PriceTable {
  final Map<Vehicle, Fare> fares;
  final int commissionPercent;

  /// أقصى مديونية عمولة على السواق قبل ما يتوقف عن استقبال الطلبات.
  final int debtLimit;

  /// رسوم الإلغاء: على الراكب لو لغى بعد [freeCancelMinutes] من قبول
  /// السواق، أو لو السواق استناه [noShowMinutes] ومانزلش. بتتحصّل في
  /// الرحلة الجاية وبتروح للسواق اللي اتلغت عليه.
  final int cancelFee;
  static const freeCancelMinutes = 2;
  static const noShowMinutes = 5;

  /// خصم الدعوة لكل طرف (اللي دعا واللي اتدعى).
  final int referralDiscount;

  final ServiceArea area;

  static const defaults = {
    Vehicle.economy: Fare(10, 4, 0.5, 20),
    Vehicle.comfort: Fare(15, 5.5, 0.75, 30),
    Vehicle.family: Fare(20, 7, 1, 40),
    Vehicle.moto: Fare(5, 2, 0.25, 10),
  };

  /// أعلى سعر مسموح لرحلة جوه المدينة (حماية من أي رقم غلط).
  static const int maxFare = 500;

  const PriceTable({
    this.fares = defaults,
    this.commissionPercent = 10,
    this.debtLimit = 300,
    this.cancelFee = 10,
    this.referralDiscount = 15,
    this.area = ServiceArea.city,
  });

  factory PriceTable.fromMap(Map<String, dynamic>? m) {
    if (m == null) return const PriceTable();
    return PriceTable(
      fares: {for (final v in Vehicle.values) v: Fare.fromMap(m[v.key], defaults[v]!)},
      commissionPercent: (m['commissionPercent'] as num?)?.toInt() ?? 10,
      debtLimit: (m['debtLimit'] as num?)?.toInt() ?? 300,
      cancelFee: (m['cancelFee'] as num?)?.toInt() ?? 10,
      referralDiscount: (m['referralDiscount'] as num?)?.toInt() ?? 15,
      area: ServiceArea.fromMap(m['area']),
    );
  }

  Map<String, dynamic> toMap() => {
        for (final v in Vehicle.values) v.key: fare(v).toMap(),
        'commissionPercent': commissionPercent,
        'debtLimit': debtLimit,
        'cancelFee': cancelFee,
        'referralDiscount': referralDiscount,
        'area': area.toMap(),
      };

  PriceTable copyWith({
    Map<Vehicle, Fare>? fares,
    int? commissionPercent,
    int? debtLimit,
    int? cancelFee,
    int? referralDiscount,
    ServiceArea? area,
  }) =>
      PriceTable(
        fares: fares ?? this.fares,
        commissionPercent: commissionPercent ?? this.commissionPercent,
        debtLimit: debtLimit ?? this.debtLimit,
        cancelFee: cancelFee ?? this.cancelFee,
        referralDiscount: referralDiscount ?? this.referralDiscount,
        area: area ?? this.area,
      );

  Fare fare(Vehicle v) => fares[v] ?? defaults[v]!;

  /// السعر التقديري حسب المسافة الحقيقية على الطريق (متر) والوقت (ثانية).
  int price(Vehicle v, int meters, int seconds) {
    final p = fare(v).priceFor(meters, seconds);
    return p > maxFare ? maxFare : p;
  }

  int commission(int fare) => commissionFor(fare, commissionPercent);

  static int commissionFor(int fare, int percent) => (fare * percent / 100).round();

  /// السعر النهائي بالمسافة والوقت الفعليين، بتسعيرة وقت الطلب [f]. مايزيدش
  /// عن مرة ونص السعر المتوقع (حماية للراكب) ولا عن [maxFare].
  static int finalPrice(Fare f, int estimate, int meters, int seconds) {
    final p = f.priceFor(meters, seconds);
    var cap = (estimate * 1.5).floor();
    if (cap > maxFare) cap = maxFare;
    return p > cap ? cap : p;
  }
}

/// كوبون خصم بتعمله الإدارة.
class Coupon {
  final String code;
  final bool percent; // true: نسبة، false: مبلغ ثابت
  final int value;
  final int maxDiscount; // أقصى خصم للنسبة
  final int maxUses;
  final int used;
  final bool active;
  final DateTime expiresAt;
  const Coupon({
    required this.code,
    required this.percent,
    required this.value,
    this.maxDiscount = 0,
    required this.maxUses,
    this.used = 0,
    this.active = true,
    required this.expiresAt,
  });

  bool get usable => active && used < maxUses && DateTime.now().isBefore(expiresAt);

  /// قيمة الخصم على سعر [price]، ونفس الحسبة في قواعد الحماية.
  int discountFor(int price) {
    var d = percent ? (price * value / 100).round() : value;
    if (percent && d > maxDiscount) d = maxDiscount;
    return d > price ? price : d;
  }

  String get label => percent ? '$value%' : egp(value);

  static final codePattern = RegExp(r'^[A-Z0-9]{4,12}$');
}

/// حساب السواق مع الإدارة من الرحلات الكاش.
class DriverLedger {
  final int trips;
  final int collected; // اللي استلمه كاش من الركاب
  final int commission; // عمولة التطبيق على الرحلات دي
  final int settled; // اللي سدده للإدارة
  final int discounts; // خصومات الكوبونات، التطبيق بيتحملها للسواق
  final int feesCollected; // رسوم إلغاء قديمة حصّلها لحساب سواق تاني
  final int feeCredits; // رسوم إلغاء من حقه (راكب لغى عليه)
  const DriverLedger({
    this.trips = 0,
    this.collected = 0,
    this.commission = 0,
    this.settled = 0,
    this.discounts = 0,
    this.feesCollected = 0,
    this.feeCredits = 0,
  });

  /// اللي عليه للإدارة (بالسالب يعني الإدارة عليها له).
  int get owed => commission + feesCollected - discounts - feeCredits - settled;

  /// صافي كسبه من الرحلات.
  int get net => collected - commission - feesCollected + discounts + feeCredits;

  /// السواق يتوقف عن استقبال طلبات لو مديونيته عدّت الحد.
  bool blocked(int limit) => owed > limit;
}
