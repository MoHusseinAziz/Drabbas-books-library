import 'pricing.dart';
import 'zones.dart';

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
  final String zoneId;
  const Spot(this.name, this.lat, this.lng, this.zoneId);

  Zone get zone => zoneById(zoneId);

  factory Spot.fromPlace(Place p) => Spot(p.name, p.lat, p.lng, p.zoneId);
  factory Spot.fromZone(Zone z) => Spot(z.name, z.lat, z.lng, z.id);

  factory Spot.fromMap(Map<String, dynamic> m) => Spot(
        m['name'] as String? ?? '',
        (m['lat'] as num).toDouble(),
        (m['lng'] as num).toDouble(),
        m['zone'] as String? ?? 'A',
      );

  Map<String, dynamic> toMap() => {
        'name': name,
        'lat': lat,
        'lng': lng,
        'zone': zoneId,
        'gx': zone.gx,
        'gy': zone.gy,
      };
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
  final RideStatus status;
  final double? driverLat;
  final double? driverLng;
  final int? riderRating; // تقييم الراكب للسواق
  final DateTime? createdAt;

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
    required this.status,
    this.driverLat,
    this.driverLng,
    this.riderRating,
    this.createdAt,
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
        vehicle: VehicleX.parse(m['vehicle'] as String? ?? 'car'),
        pickup: Spot.fromMap(Map<String, dynamic>.from(m['pickup'] as Map)),
        dropoff: Spot.fromMap(Map<String, dynamic>.from(m['dropoff'] as Map)),
        price: (m['price'] as num).toInt(),
        status: RideStatusX.parse(m['status'] as String?),
        driverLat: (m['driverLat'] as num?)?.toDouble(),
        driverLng: (m['driverLng'] as num?)?.toDouble(),
        riderRating: (m['riderRating'] as num?)?.toInt(),
        createdAt: _toDate(m['createdAt']),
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
    );
  }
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
