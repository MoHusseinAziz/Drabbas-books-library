import 'dart:math' as math;

import 'pricing.dart';
import 'zones.dart' show Place;

enum RideStatus { searching, accepted, arrived, ongoing, completed, cancelled }

extension RideStatusX on RideStatus {
  static RideStatus parse(String? s) => RideStatus.values
      .firstWhere((e) => e.name == s, orElse: () => RideStatus.cancelled);

  bool get isActive =>
      this != RideStatus.completed && this != RideStatus.cancelled;

  String get riderLabel => switch (this) {
        RideStatus.searching => 'بندوّر على أقرب سواق',
        RideStatus.accepted => 'السواق في الطريق ليك',
        RideStatus.arrived => 'السواق وصل، انزل له',
        RideStatus.ongoing => 'في الطريق',
        RideStatus.completed => 'وصلت بالسلامة',
        RideStatus.cancelled => 'الرحلة اتلغت',
      };
}

/// مين يقدر ينقل الرحلة لأنهي حالة. نفس القواعد دي متطبقة كمان في
/// firestore.rules علشان محدش يتلاعب بيها من بره التطبيق.
enum Actor { rider, driver, admin }

bool canTransition(RideStatus from, RideStatus to, Actor by) {
  if (by == Actor.admin) return from.isActive && from != to;
  switch (by) {
    case Actor.rider:
      return to == RideStatus.cancelled &&
          (from == RideStatus.searching || from == RideStatus.accepted);
    case Actor.driver:
      return (from == RideStatus.searching && to == RideStatus.accepted) ||
          (from == RideStatus.accepted && to == RideStatus.arrived) ||
          (from == RideStatus.arrived && to == RideStatus.ongoing) ||
          (from == RideStatus.ongoing && to == RideStatus.completed) ||
          (from == RideStatus.accepted && to == RideStatus.cancelled);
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

class Ride {
  final String id;
  final String riderId;
  final String riderName;
  final String riderPhone;
  final String? driverId;
  final String? driverName;
  final String? driverPhone;
  final String? driverCar;
  final String? driverPlate;
  final Vehicle vehicle;
  final Spot pickup;
  final Spot dropoff;
  final int price;
  final int distanceM;
  final int durationS;
  final int commission;
  final RideStatus status;
  final double? driverLat;
  final double? driverLng;
  final int? riderRating; // تقييم الراكب للسواق
  final DateTime? createdAt;

  /// رمز لينك المتابعة لو الراكب شارك رحلته.
  final String? shareToken;

  const Ride({
    required this.id,
    required this.riderId,
    required this.riderName,
    required this.riderPhone,
    this.driverId,
    this.driverName,
    this.driverPhone,
    this.driverCar,
    this.driverPlate,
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
    this.createdAt,
    this.shareToken,
  });

  factory Ride.fromMap(String id, Map<String, dynamic> m) => Ride(
        id: id,
        riderId: m['riderId'] as String,
        riderName: m['riderName'] as String? ?? '',
        riderPhone: m['riderPhone'] as String? ?? '',
        driverId: m['driverId'] as String?,
        driverName: m['driverName'] as String?,
        driverPhone: m['driverPhone'] as String?,
        driverCar: m['driverCar'] as String?,
        driverPlate: m['driverPlate'] as String?,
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
        createdAt: _toDate(m['createdAt']),
        shareToken: m['shareToken'] as String?,
      );
}

enum Role { rider, driver, admin }

enum DriverStatus { pending, approved, blocked }

class AppUser {
  final String uid;
  final String name;
  final String phone;
  final Role role;
  final DriverStatus? driverStatus;
  final Vehicle? vehicle;
  final String? carModel;
  final String? plate;
  final bool online;
  final int ratingSum;
  final int ratingCount;

  /// أماكن الراكب المحفوظة: 'home' و 'work'.
  final Map<String, Spot> saved;

  const AppUser({
    required this.uid,
    required this.name,
    required this.phone,
    required this.role,
    this.driverStatus,
    this.vehicle,
    this.carModel,
    this.plate,
    this.online = false,
    this.ratingSum = 0,
    this.ratingCount = 0,
    this.saved = const {},
  });

  double? get rating => ratingCount == 0 ? null : ratingSum / ratingCount;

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
      plate: d?['plate'] as String?,
      online: d?['online'] as bool? ?? false,
      ratingSum: (d?['ratingSum'] as num?)?.toInt() ?? 0,
      ratingCount: (d?['ratingCount'] as num?)?.toInt() ?? 0,
      saved: {
        if (m['saved'] is Map)
          for (final e in (m['saved'] as Map).entries)
            if (e.value is Map) '${e.key}': Spot.fromMap(Map<String, dynamic>.from(e.value as Map)),
      },
    );
  }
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
        createdAt: _toDate(m['createdAt']),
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
        createdAt: _toDate(m['createdAt']),
      );
}

DateTime? _toDate(dynamic v) {
  if (v == null) return null;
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
        at: _toDate(m['at']),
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
