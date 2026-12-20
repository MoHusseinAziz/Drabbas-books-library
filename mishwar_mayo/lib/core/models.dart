import 'dart:math' as math;

import 'i18n.dart';
import 'pricing.dart';
import 'zones.dart' show Place;

enum RideStatus { scheduled, booked, searching, accepted, arrived, ongoing, completed, cancelled }

extension RideStatusX on RideStatus {
  static RideStatus parse(String? s) => RideStatus.values
      .firstWhere((e) => e.name == s, orElse: () => RideStatus.cancelled);

  /// رحلة شغالة دلوقتي (مش محجوزة لبعدين ومش خلصت).
  bool get isActive =>
      this == RideStatus.searching ||
      this == RideStatus.accepted ||
      this == RideStatus.arrived ||
      this == RideStatus.ongoing;

  /// رحلة محجوزة لميعاد جاي.
  bool get isUpcoming => this == RideStatus.scheduled || this == RideStatus.booked;

  String get riderLabel => switch (this) {
        RideStatus.scheduled => t('محجوزة، مستنية سواق يأكد', 'Booked, waiting for a driver'),
        RideStatus.booked => t('محجوزة، والسواق أكّد', 'Booked and confirmed'),
        RideStatus.searching => t('بندوّر على أقرب سواق', 'Finding a driver'),
        RideStatus.accepted => t('السواق في الطريق ليك', 'Driver is on the way'),
        RideStatus.arrived => t('السواق وصل، انزل له', 'Your driver has arrived'),
        RideStatus.ongoing => t('في الطريق', 'On the way'),
        RideStatus.completed => t('وصلت بالسلامة', 'Arrived safely'),
        RideStatus.cancelled => t('الرحلة اتلغت', 'Trip cancelled'),
      };
}

/// مين يقدر ينقل الرحلة لأنهي حالة. نفس القواعد دي متطبقة كمان في
/// firestore.rules علشان محدش يتلاعب بيها من بره التطبيق.
enum Actor { rider, driver, admin }

bool canTransition(RideStatus from, RideStatus to, Actor by) {
  if (by == Actor.admin) return (from.isActive || from.isUpcoming) && from != to;
  switch (by) {
    case Actor.rider:
      return (to == RideStatus.cancelled &&
              (from == RideStatus.scheduled ||
                  from == RideStatus.booked ||
                  from == RideStatus.searching ||
                  from == RideStatus.accepted ||
                  from == RideStatus.arrived)) ||
          // ميعاد الرحلة المحجوزة قرّب ومحدش أكّد: تتحول لطلب عادي
          (from == RideStatus.scheduled && to == RideStatus.searching);
    case Actor.driver:
      return (from == RideStatus.searching && to == RideStatus.accepted) ||
          (from == RideStatus.scheduled && to == RideStatus.booked) ||
          (from == RideStatus.booked && to == RideStatus.scheduled) ||
          (from == RideStatus.booked && to == RideStatus.accepted) ||
          (from == RideStatus.accepted && to == RideStatus.arrived) ||
          (from == RideStatus.arrived && to == RideStatus.ongoing) ||
          (from == RideStatus.ongoing && to == RideStatus.completed) ||
          (from == RideStatus.accepted && to == RideStatus.cancelled) ||
          (from == RideStatus.arrived && to == RideStatus.cancelled);
    case Actor.admin:
      return true;
  }
}

/// نقطة ركوب أو نزول.
class Spot {
  final String name;
  final double lat;
  final double lng;
  const Spot(this.name, this.lat, this.lng);

  factory Spot.fromPlace(Place p) => Spot(p.name, p.lat, p.lng);

  factory Spot.fromMap(Map<String, dynamic> m) => Spot(
        m['name'] as String? ?? '',
        (m['lat'] as num).toDouble(),
        (m['lng'] as num).toDouble(),
      );

  Map<String, dynamic> toMap() => {'name': name, 'lat': lat, 'lng': lng};
}

/// مجموع وعدد نجوم (لتقييم سواق أو راكب).
class Score {
  final int sum;
  final int count;
  const Score([this.sum = 0, this.count = 0]);
  double? get avg => count == 0 ? null : sum / count;
  String get label => avg == null ? t('جديد', 'New') : avg!.toStringAsFixed(1);
  Map<String, dynamic> toMap() => {'sum': sum, 'count': count};
  static Score fromMap(dynamic m) => m is Map
      ? Score((m['sum'] as num?)?.toInt() ?? 0, (m['count'] as num?)?.toInt() ?? 0)
      : const Score();
}

/// خصم على الرحلة: كوبون، أو مكافأة دعوة صاحب.
class Promo {
  final String kind; // 'coupon' أو 'ref'
  final String code; // كود الكوبون، أو رقم مستند الدعوة
  final String side; // للدعوة: 'invitee' أو 'inviter'
  const Promo.coupon(this.code) : kind = 'coupon', side = '';
  const Promo.referral(this.code, this.side) : kind = 'ref';
  const Promo._(this.kind, this.code, this.side);

  bool get isCoupon => kind == 'coupon';

  Map<String, dynamic> toMap() =>
      isCoupon ? {'kind': kind, 'code': code} : {'kind': kind, 'id': code, 'side': side};

  static Promo? fromMap(dynamic m) {
    if (m is! Map) return null;
    if (m['kind'] == 'coupon') return Promo.coupon(m['code'] as String? ?? '');
    return Promo._('ref', m['id'] as String? ?? '', m['side'] as String? ?? '');
  }
}

class Ride {
  final String id;
  final String riderId;
  final String riderName;
  final String riderPhone;
  final Score riderScore; // تقييم الراكب وقت الطلب
  final String? driverId;
  final String? driverName;
  final String? driverPhone;
  final String? driverCar;
  final String? driverColor;
  final String? driverPlate;
  final Score? driverScore;
  final Vehicle vehicle;
  final Spot pickup;
  final Spot dropoff;
  final int price; // السعر المتوقع وقت الطلب
  final int distanceM;
  final int durationS;
  final int commission;
  final RideStatus status;
  final double? driverLat;
  final double? driverLng;
  final int? riderRating; // تقييم الراكب للسواق
  final int? ratedRider; // تقييم السواق للراكب
  final DateTime? createdAt;
  final DateTime? scheduledAt;
  final DateTime? acceptedAt;
  final DateTime? arrivedAt;
  final DateTime? ongoingAt;
  final DateTime? completedAt;

  /// تسعيرة الفئة وقت الطلب (تغيير الأسعار بيسري على الطلبات الجديدة بس).
  final Fare? fare;
  final int commissionPercent;

  /// السعر النهائي بالمسافة والوقت الفعليين.
  final int? finalPrice;
  final int? finalDistanceM;
  final int? finalDurationS;
  final int? finalCommission;

  final Promo? promo;
  final int discount;

  /// رسوم إلغاء قديمة على الراكب بتتحصّل في الرحلة دي.
  final int feeCarried;

  /// رسوم الإلغاء لو الرحلة دي اتلغت بعد المهلة.
  final int cancelFee;
  final String? cancelledBy; // 'rider' / 'driver' / 'admin'

  /// رمز لينك المتابعة لو الراكب شارك رحلته.
  final String? shareToken;

  const Ride({
    required this.id,
    required this.riderId,
    required this.riderName,
    required this.riderPhone,
    this.riderScore = const Score(),
    this.driverId,
    this.driverName,
    this.driverPhone,
    this.driverCar,
    this.driverColor,
    this.driverPlate,
    this.driverScore,
    required this.vehicle,
    required this.pickup,
    required this.dropoff,
    required this.price,
    this.distanceM = 0,
    this.durationS = 0,
    this.commission = 0,
    required this.status,
    this.driverLat,
    this.driverLng,
    this.riderRating,
    this.ratedRider,
    this.createdAt,
    this.scheduledAt,
    this.acceptedAt,
    this.arrivedAt,
    this.ongoingAt,
    this.completedAt,
    this.fare,
    this.commissionPercent = 10,
    this.finalPrice,
    this.finalDistanceM,
    this.finalDurationS,
    this.finalCommission,
    this.promo,
    this.discount = 0,
    this.feeCarried = 0,
    this.cancelFee = 0,
    this.cancelledBy,
    this.shareToken,
  });

  /// أجرة المشوار نفسه (النهائية لو خلص).
  int get charged => finalPrice ?? price;

  /// اللي الراكب بيدفعه كاش: الأجرة ناقص الخصم، وزايد رسوم قديمة لو فيه.
  int get toPay => charged - discountUsed + feeCarried;

  /// الخصم الفعلي (مايزيدش عن الأجرة).
  int get discountUsed => math.min(discount, charged);

  int get commissionDue => finalCommission ?? commission;

  factory Ride.fromMap(String id, Map<String, dynamic> m) => Ride(
        id: id,
        riderId: m['riderId'] as String,
        riderName: m['riderName'] as String? ?? '',
        riderPhone: m['riderPhone'] as String? ?? '',
        riderScore: Score.fromMap(m['riderScore']),
        driverId: m['driverId'] as String?,
        driverName: m['driverName'] as String?,
        driverPhone: m['driverPhone'] as String?,
        driverCar: m['driverCar'] as String?,
        driverColor: m['driverColor'] as String?,
        driverPlate: m['driverPlate'] as String?,
        driverScore: m['driverScore'] == null ? null : Score.fromMap(m['driverScore']),
        vehicle: VehicleX.parse(m['vehicle'] as String? ?? 'economy'),
        pickup: Spot.fromMap(Map<String, dynamic>.from(m['pickup'] as Map)),
        dropoff: Spot.fromMap(Map<String, dynamic>.from(m['dropoff'] as Map)),
        price: (m['price'] as num).toInt(),
        distanceM: (m['distanceM'] as num?)?.toInt() ?? 0,
        durationS: (m['durationS'] as num?)?.toInt() ?? 0,
        commission: (m['commission'] as num?)?.toInt() ?? 0,
        status: RideStatusX.parse(m['status'] as String?),
        driverLat: (m['driverLat'] as num?)?.toDouble(),
        driverLng: (m['driverLng'] as num?)?.toDouble(),
        riderRating: (m['riderRating'] as num?)?.toInt(),
        ratedRider: (m['ratedRider'] as num?)?.toInt(),
        createdAt: toDate(m['createdAt']),
        scheduledAt: toDate(m['scheduledAt']),
        acceptedAt: toDate(m['acceptedAt']),
        arrivedAt: toDate(m['arrivedAt']),
        ongoingAt: toDate(m['ongoingAt']),
        completedAt: toDate(m['completedAt']),
        fare: m['fare'] is Map ? Fare.fromMap(m['fare'], PriceTable.defaults[Vehicle.economy]!) : null,
        commissionPercent: (m['commissionPercent'] as num?)?.toInt() ?? 10,
        finalPrice: (m['finalPrice'] as num?)?.toInt(),
        finalDistanceM: (m['finalDistanceM'] as num?)?.toInt(),
        finalDurationS: (m['finalDurationS'] as num?)?.toInt(),
        finalCommission: (m['finalCommission'] as num?)?.toInt(),
        promo: Promo.fromMap(m['promo']),
        discount: (m['discount'] as num?)?.toInt() ?? 0,
        feeCarried: (m['feeCarried'] as num?)?.toInt() ?? 0,
        cancelFee: (m['cancelFee'] as num?)?.toInt() ?? 0,
        cancelledBy: m['cancelledBy'] as String?,
        shareToken: m['shareToken'] as String?,
      );

  Ride copyWith({
    RideStatus? status,
    AppUser? driver,
    bool clearDriver = false,
    double? lat,
    double? lng,
    int? riderRating,
    int? ratedRider,
    String? shareToken,
    DateTime? acceptedAt,
    DateTime? arrivedAt,
    DateTime? ongoingAt,
    DateTime? completedAt,
    int? finalPrice,
    int? finalDistanceM,
    int? finalDurationS,
    int? finalCommission,
    int? cancelFee,
    String? cancelledBy,
  }) =>
      Ride(
        id: id,
        riderId: riderId,
        riderName: riderName,
        riderPhone: riderPhone,
        riderScore: riderScore,
        driverId: clearDriver ? null : (driver?.uid ?? driverId),
        driverName: clearDriver ? null : (driver?.name ?? driverName),
        driverPhone: clearDriver ? null : (driver?.phone ?? driverPhone),
        driverCar: clearDriver ? null : (driver?.carModel ?? driverCar),
        driverColor: clearDriver ? null : (driver?.carColor ?? driverColor),
        driverPlate: clearDriver ? null : (driver?.plate ?? driverPlate),
        driverScore: clearDriver ? null : (driver != null ? Score(driver.ratingSum, driver.ratingCount) : driverScore),
        vehicle: vehicle,
        pickup: pickup,
        dropoff: dropoff,
        price: price,
        distanceM: distanceM,
        durationS: durationS,
        commission: commission,
        status: status ?? this.status,
        driverLat: lat ?? driverLat,
        driverLng: lng ?? driverLng,
        riderRating: riderRating ?? this.riderRating,
        ratedRider: ratedRider ?? this.ratedRider,
        createdAt: createdAt,
        scheduledAt: scheduledAt,
        acceptedAt: acceptedAt ?? this.acceptedAt,
        arrivedAt: arrivedAt ?? this.arrivedAt,
        ongoingAt: ongoingAt ?? this.ongoingAt,
        completedAt: completedAt ?? this.completedAt,
        fare: fare,
        commissionPercent: commissionPercent,
        finalPrice: finalPrice ?? this.finalPrice,
        finalDistanceM: finalDistanceM ?? this.finalDistanceM,
        finalDurationS: finalDurationS ?? this.finalDurationS,
        finalCommission: finalCommission ?? this.finalCommission,
        promo: promo,
        discount: discount,
        feeCarried: feeCarried,
        cancelFee: cancelFee ?? this.cancelFee,
        cancelledBy: cancelledBy ?? this.cancelledBy,
        shareToken: shareToken ?? this.shareToken,
      );
}

/// بيانات الرحلة الجديدة اللي الراكب بيطلبها.
class RideRequest {
  final Vehicle vehicle;
  final Spot pickup;
  final Spot dropoff;
  final int distanceM;
  final int durationS;
  final DateTime? scheduledAt;
  final Promo? promo;
  final int discount;
  const RideRequest({
    required this.vehicle,
    required this.pickup,
    required this.dropoff,
    required this.distanceM,
    required this.durationS,
    this.scheduledAt,
    this.promo,
    this.discount = 0,
  });
}

/// السعر النهائي لما السواق يخلّص الرحلة. [gpsMeters] المسافة اللي العربية
/// مشيتها فعلاً؛ لو الـ GPS ماكانش شغال كويس بنعتمد المسافة المتوقعة.
({int price, int meters, int seconds, int commission}) settleFare(Ride r, int gpsMeters, DateTime now) {
  final f = r.fare ?? PriceTable.defaults[r.vehicle]!;
  final meters = gpsMeters >= r.distanceM * 0.7 ? gpsMeters : r.distanceM;
  final start = r.ongoingAt ?? r.acceptedAt ?? now;
  final seconds = math.max(0, now.difference(start).inSeconds);
  final p = PriceTable.finalPrice(f, r.price, meters, seconds);
  return (price: p, meters: meters, seconds: seconds, commission: PriceTable.commissionFor(p, r.commissionPercent));
}

enum Role { rider, driver, admin, staff }

extension RoleX on Role {
  bool get isStaff => this == Role.admin || this == Role.staff;
}

enum DriverStatus { pending, approved, blocked }

class AppUser {
  final String uid;
  final String name;
  final String phone;
  final Role role;
  final DriverStatus? driverStatus;
  final Vehicle? vehicle;
  final String? carModel;
  final String? carColor;
  final String? plate;
  final DateTime? licenseExpiry;
  final bool online;
  final int ratingSum;
  final int ratingCount;

  /// تقييم السواقين للراكب ده.
  final Score riderStats;

  /// موقوف من الإدارة (راكب).
  final bool suspended;

  /// رسوم إلغاء لسه ماتدفعتش.
  final int owedFee;

  /// كود الدعوة بتاعه.
  final String? inviteCode;

  /// أماكن الراكب المحفوظة: 'home' و 'work'.
  final Map<String, Spot> saved;

  final DateTime? createdAt;

  const AppUser({
    required this.uid,
    required this.name,
    required this.phone,
    required this.role,
    this.driverStatus,
    this.vehicle,
    this.carModel,
    this.carColor,
    this.plate,
    this.licenseExpiry,
    this.online = false,
    this.ratingSum = 0,
    this.ratingCount = 0,
    this.riderStats = const Score(),
    this.suspended = false,
    this.owedFee = 0,
    this.inviteCode,
    this.saved = const {},
    this.createdAt,
  });

  double? get rating => ratingCount == 0 ? null : ratingSum / ratingCount;

  /// الرخصة خلصت.
  bool get licenseExpired => licenseExpiry != null && licenseExpiry!.isBefore(DateTime.now());

  /// الرخصة هتخلص خلال 30 يوم.
  bool get licenseExpiringSoon =>
      licenseExpiry != null &&
      !licenseExpired &&
      licenseExpiry!.isBefore(DateTime.now().add(const Duration(days: 30)));

  factory AppUser.fromMap(String uid, Map<String, dynamic> m) {
    final d = m['driver'] is Map
        ? Map<String, dynamic>.from(m['driver'] as Map)
        : null;
    return AppUser(
      uid: uid,
      name: m['name'] as String? ?? '',
      phone: m['phone'] as String? ?? '',
      role: Role.values.firstWhere((r) => r.name == m['role'],
          orElse: () => Role.rider),
      driverStatus: d == null
          ? null
          : DriverStatus.values.firstWhere((s) => s.name == d['status'],
              orElse: () => DriverStatus.pending),
      vehicle: d == null ? null : VehicleX.parse(d['vehicle'] as String? ?? ''),
      carModel: d?['carModel'] as String?,
      carColor: d?['color'] as String?,
      plate: d?['plate'] as String?,
      licenseExpiry: toDate(d?['licenseExpiry']),
      online: d?['online'] as bool? ?? false,
      ratingSum: (d?['ratingSum'] as num?)?.toInt() ?? 0,
      ratingCount: (d?['ratingCount'] as num?)?.toInt() ?? 0,
      riderStats: Score.fromMap(m['riderStats']),
      suspended: m['suspended'] as bool? ?? false,
      owedFee: (m['owedFee'] as num?)?.toInt() ?? 0,
      inviteCode: m['inviteCode'] as String?,
      saved: {
        if (m['saved'] is Map)
          for (final e in (m['saved'] as Map).entries)
            if (e.value is Map) '${e.key}': Spot.fromMap(Map<String, dynamic>.from(e.value as Map)),
      },
      createdAt: toDate(m['createdAt']),
    );
  }

  AppUser copyWith({
    Role? role,
    bool? online,
    DriverStatus? status,
    Map<String, Spot>? saved,
    int? ratingSum,
    int? ratingCount,
    Score? riderStats,
    bool? suspended,
    int? owedFee,
    String? inviteCode,
    DateTime? licenseExpiry,
  }) =>
      AppUser(
        uid: uid,
        name: name,
        phone: phone,
        role: role ?? this.role,
        driverStatus: status ?? driverStatus,
        vehicle: vehicle,
        carModel: carModel,
        carColor: carColor,
        plate: plate,
        licenseExpiry: licenseExpiry ?? this.licenseExpiry,
        online: online ?? this.online,
        ratingSum: ratingSum ?? this.ratingSum,
        ratingCount: ratingCount ?? this.ratingCount,
        riderStats: riderStats ?? this.riderStats,
        suspended: suspended ?? this.suspended,
        owedFee: owedFee ?? this.owedFee,
        inviteCode: inviteCode ?? this.inviteCode,
        saved: saved ?? this.saved,
        createdAt: createdAt,
      );
}

/// دعوة صاحب: [inviteeUid] اتسجل بكود [inviter]، وكل واحد ليه خصم مرة.
/// اللي دعا يقدر يستخدم خصمه بعد ما صاحبه يستخدم خصمه.
class Referral {
  final String inviteeUid;
  final String inviter;
  final bool inviteeUsed;
  final bool inviterUsed;
  const Referral({
    required this.inviteeUid,
    required this.inviter,
    this.inviteeUsed = false,
    this.inviterUsed = false,
  });

  factory Referral.fromMap(String id, Map<String, dynamic> m) => Referral(
        inviteeUid: id,
        inviter: m['inviter'] as String? ?? '',
        inviteeUsed: m['inviteeUsed'] as bool? ?? false,
        inviterUsed: m['inviterUsed'] as bool? ?? false,
      );

  /// المكافأة المتاحة للمستخدم [uid] من الدعوة دي، لو فيه.
  Promo? rewardFor(String uid) {
    if (uid == inviteeUid && !inviteeUsed) return Promo.referral(inviteeUid, 'invitee');
    if (uid == inviter && inviteeUsed && !inviterUsed) return Promo.referral(inviteeUid, 'inviter');
    return null;
  }
}

/// إجراء عمله حد من فريق الإدارة.
class AuditEntry {
  final String id;
  final String byName;
  final String action;
  final String target;
  final DateTime? at;
  const AuditEntry({required this.id, required this.byName, required this.action, required this.target, this.at});

  factory AuditEntry.fromMap(String id, Map<String, dynamic> m) => AuditEntry(
        id: id,
        byName: m['byName'] as String? ?? '',
        action: m['action'] as String? ?? '',
        target: m['target'] as String? ?? '',
        at: toDate(m['at']),
      );
}

/// بلاغ: استغاثة أثناء رحلة، أو شكوى بعدها.
enum ReportType { sos, complaint }

class Report {
  final String id;
  final ReportType type;
  final String byUid;
  final String byName;
  final String byPhone;
  final String? rideId;
  final String text;
  final double? lat;
  final double? lng;
  final bool open;
  final DateTime? createdAt;
  const Report({
    required this.id,
    required this.type,
    required this.byUid,
    required this.byName,
    required this.byPhone,
    this.rideId,
    required this.text,
    this.lat,
    this.lng,
    this.open = true,
    this.createdAt,
  });

  factory Report.fromMap(String id, Map<String, dynamic> m) => Report(
        id: id,
        type: m['type'] == 'sos' ? ReportType.sos : ReportType.complaint,
        byUid: m['byUid'] as String? ?? '',
        byName: m['byName'] as String? ?? '',
        byPhone: m['byPhone'] as String? ?? '',
        rideId: m['rideId'] as String?,
        text: m['text'] as String? ?? '',
        lat: (m['lat'] as num?)?.toDouble(),
        lng: (m['lng'] as num?)?.toDouble(),
        open: m['open'] as bool? ?? true,
        createdAt: toDate(m['createdAt']),
      );
}

/// مبلغ سدده سواق للإدارة من العمولة.
class Settlement {
  final String id;
  final String driverId;
  final int amount;
  final DateTime? createdAt;
  const Settlement({required this.id, required this.driverId, required this.amount, this.createdAt});

  factory Settlement.fromMap(String id, Map<String, dynamic> m) => Settlement(
        id: id,
        driverId: m['driverId'] as String? ?? '',
        amount: (m['amount'] as num?)?.toInt() ?? 0,
        createdAt: toDate(m['createdAt']),
      );
}

DateTime? toDate(dynamic v) {
  if (v == null) return null;
  if (v is DateTime) return v;
  try {
    // Timestamp من Firestore
    return (v as dynamic).toDate() as DateTime;
  } catch (_) {
    return null;
  }
}


/// رسالة في الشات بين الراكب والسواق أثناء الرحلة.
class ChatMessage {
  final String id;
  final String from;
  final String text;
  final DateTime? at;
  const ChatMessage({required this.id, required this.from, required this.text, this.at});

  factory ChatMessage.fromMap(String id, Map<String, dynamic> m) => ChatMessage(
        id: id,
        from: m['from'] as String? ?? '',
        text: m['text'] as String? ?? '',
        at: toDate(m['at']),
      );
}

/// اللي بيظهر في لينك متابعة الرحلة: بيانات قليلة بس، من غير أرقام تليفونات.
class SharedTrip {
  final String token;
  final String rideId;
  final String riderName;
  final String driverName;
  final String car;
  final String plate;
  final RideStatus status;
  final Spot pickup;
  final Spot dropoff;
  final double? driverLat;
  final double? driverLng;
  const SharedTrip({
    required this.token,
    required this.rideId,
    required this.riderName,
    required this.driverName,
    required this.car,
    required this.plate,
    required this.status,
    required this.pickup,
    required this.dropoff,
    this.driverLat,
    this.driverLng,
  });

  /// الاسم الأول بس، علشان الخصوصية.
  static String firstName(String? n) => (n ?? '').trim().split(' ').first;

  factory SharedTrip.fromRide(String token, Ride r) => SharedTrip(
        token: token,
        rideId: r.id,
        riderName: firstName(r.riderName),
        driverName: firstName(r.driverName),
        car: r.driverCar ?? '',
        plate: r.driverPlate ?? '',
        status: r.status,
        pickup: r.pickup,
        dropoff: r.dropoff,
        driverLat: r.driverLat,
        driverLng: r.driverLng,
      );

  Map<String, dynamic> toMap() => {
        'rideId': rideId,
        'riderName': riderName,
        'driverName': driverName,
        'car': car,
        'plate': plate,
        'status': status.name,
        'pickup': pickup.toMap(),
        'dropoff': dropoff.toMap(),
        if (driverLat != null) 'driverLat': driverLat,
        if (driverLng != null) 'driverLng': driverLng,
      };

  factory SharedTrip.fromMap(String token, Map<String, dynamic> m) => SharedTrip(
        token: token,
        rideId: m['rideId'] as String? ?? '',
        riderName: m['riderName'] as String? ?? '',
        driverName: m['driverName'] as String? ?? '',
        car: m['car'] as String? ?? '',
        plate: m['plate'] as String? ?? '',
        status: RideStatusX.parse(m['status'] as String?),
        pickup: Spot.fromMap(Map<String, dynamic>.from(m['pickup'] as Map)),
        dropoff: Spot.fromMap(Map<String, dynamic>.from(m['dropoff'] as Map)),
        driverLat: (m['driverLat'] as num?)?.toDouble(),
        driverLng: (m['driverLng'] as num?)?.toDouble(),
      );
}

/// رمز عشوائي طويل للينك المتابعة، مستحيل يتخمّن.
String newShareToken([math.Random? rnd]) {
  const chars = 'abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final r = rnd ?? math.Random.secure();
  return List.generate(24, (_) => chars[r.nextInt(chars.length)]).join();
}
