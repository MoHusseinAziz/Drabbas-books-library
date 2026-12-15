import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../core/models.dart';
import '../core/pricing.dart';

/// كل التعامل مع البيانات في مكان واحد. فيه نسختين:
/// [FirebaseRepo] للتشغيل الحقيقي، و DemoRepo للعرض من غير قاعدة بيانات.
abstract class Repo {
  static late Repo instance;

  /// true في وضع العرض التجريبي (بيانات جوه الجهاز بس).
  bool get isDemo;

  /// رقم المستخدم الحالي، أو null لو مش مسجّل دخول.
  Stream<String?> authState();
  Future<void> signOut();
  String get uid;

  Stream<AppUser?> watchMe();
  Future<void> createRider(String name);
  Future<void> createDriver({
    required String name,
    required Vehicle vehicle,
    required String carModel,
    required String plate,
  });
  Future<void> setOnline(bool online);

  Stream<PriceTable> watchPrices();
  Future<void> savePrices(PriceTable t);

  Future<String> requestRide({
    required AppUser me,
    required Vehicle vehicle,
    required Spot pickup,
    required Spot dropoff,
    required int price,
    required int distanceM,
    required int durationS,
    required int commission,
  });
  Stream<Ride?> watchRide(String id);
  Stream<Ride?> watchMyActiveRideAsRider();
  Stream<Ride?> watchMyActiveRideAsDriver();
  Stream<List<Ride>> watchOpenRequests(Vehicle vehicle);
  Future<bool> acceptRide(String rideId, AppUser me);
  /// [shareToken] لو الراكب شارك رحلته، علشان لينك المتابعة يتحدث كمان.
  Future<void> setRideStatus(String rideId, RideStatus s, {String? shareToken});
  Future<void> updateDriverLocation(String rideId, double lat, double lng, {String? shareToken});
  Future<void> rateDriver(Ride ride, int stars);

  /// الشات بين الراكب والسواق أثناء الرحلة.
  Stream<List<ChatMessage>> watchMessages(String rideId);
  Future<void> sendMessage(String rideId, String text);

  /// لينك متابعة الرحلة: بيرجع الرمز (بيعمله مرة واحدة للرحلة).
  Future<String> shareRide(Ride ride);

  /// بيانات لينك المتابعة، ومفتوحة لأي حد معاه الرمز.
  Stream<SharedTrip?> watchShare(String token);

  /// رحلات الراكب اللي خلصت أو اتلغت (السجل والإيصالات).
  Stream<List<Ride>> watchMyRides();

  /// الأماكن المحفوظة ('home' / 'work').
  Future<void> savePlace(String key, Spot spot);

  /// حذف الحساب وبياناته من جوه التطبيق (مطلوب في المتاجر).
  Future<void> deleteAccount();

  /// رحلات سواق خلصت، وتسوياته (لحساب أرباحه ومديونيته).
  Stream<List<Ride>> watchDriverCompleted(String driverUid);
  Stream<List<Settlement>> watchSettlements(String driverUid);

  /// استغاثة أو شكوى.
  Future<void> createReport({
    required AppUser me,
    required ReportType type,
    String? rideId,
    required String text,
    double? lat,
    double? lng,
  });

  // الإدارة
  Stream<List<AppUser>> watchDrivers();
  Future<void> setDriverStatus(String driverUid, DriverStatus s);
  Stream<List<Ride>> watchRecentRides();
  Stream<List<Report>> watchReports();
  Future<void> closeReport(String id);
  Future<void> addSettlement(String driverUid, int amount);
}

/// التشغيل الحقيقي على Firebase (Firestore + تسجيل برقم الموبايل).
class FirebaseRepo implements Repo {
  final _db = FirebaseFirestore.instance;
  final auth = FirebaseAuth.instance;

  @override
  bool get isDemo => false;

  @override
  Stream<String?> authState() => auth.authStateChanges().map((u) => u?.uid);

  @override
  Future<void> signOut() => auth.signOut();

  CollectionReference<Map<String, dynamic>> get _users =>
      _db.collection('users');
  CollectionReference<Map<String, dynamic>> get _rides =>
      _db.collection('rides');
  DocumentReference<Map<String, dynamic>> get _pricing =>
      _db.collection('settings').doc('pricing');

  @override
  String get uid => auth.currentUser!.uid;

  // ---------- المستخدمين ----------
  @override
  Stream<AppUser?> watchMe() => _users.doc(uid).snapshots().map(
      (s) => s.exists ? AppUser.fromMap(s.id, s.data()!) : null);

  @override
  Future<void> createRider(String name) => _users.doc(uid).set({
        'name': name,
        'phone': auth.currentUser?.phoneNumber ?? '',
        'role': 'rider',
        'createdAt': FieldValue.serverTimestamp(),
      });

  @override
  Future<void> createDriver({
    required String name,
    required Vehicle vehicle,
    required String carModel,
    required String plate,
  }) =>
      _users.doc(uid).set({
        'name': name,
        'phone': auth.currentUser?.phoneNumber ?? '',
        'role': 'driver',
        'createdAt': FieldValue.serverTimestamp(),
        'driver': {
          'status': 'pending',
          'vehicle': vehicle.key,
          'carModel': carModel,
          'plate': plate,
          'online': false,
          'ratingSum': 0,
          'ratingCount': 0,
        },
      });

  @override
  Future<void> setOnline(bool online) =>
      _users.doc(uid).update({'driver.online': online});

  // ---------- الأسعار ----------
  @override
  Stream<PriceTable> watchPrices() =>
      _pricing.snapshots().map((s) => PriceTable.fromMap(s.data()));

  @override
  Future<void> savePrices(PriceTable t) => _pricing.set(t.toMap());

  // ---------- الرحلات ----------
  @override
  Future<String> requestRide({
    required AppUser me,
    required Vehicle vehicle,
    required Spot pickup,
    required Spot dropoff,
    required int price,
    required int distanceM,
    required int durationS,
    required int commission,
  }) async {
    final doc = await _rides.add({
      'riderId': uid,
      'riderName': me.name,
      'riderPhone': me.phone,
      'vehicle': vehicle.key,
      'pickup': pickup.toMap(),
      'dropoff': dropoff.toMap(),
      'price': price,
      'distanceM': distanceM,
      'durationS': durationS,
      'commission': commission,
      'status': RideStatus.searching.name,
      'createdAt': FieldValue.serverTimestamp(),
    });
    return doc.id;
  }

  @override
  Stream<Ride?> watchRide(String id) => _rides
      .doc(id)
      .snapshots()
      .map((s) => s.exists ? Ride.fromMap(s.id, s.data()!) : null);

  /// أحدث رحلة شغالة للراكب (لو قفل التطبيق وفتحه تاني يرجع لها).
  @override
  Stream<Ride?> watchMyActiveRideAsRider() => _rides
      .where('riderId', isEqualTo: uid)
      .where('status', whereIn: _activeStatuses)
      .limit(1)
      .snapshots()
      .map((q) =>
          q.docs.isEmpty ? null : Ride.fromMap(q.docs.first.id, q.docs.first.data()));

  @override
  Stream<Ride?> watchMyActiveRideAsDriver() => _rides
      .where('driverId', isEqualTo: uid)
      .where('status', whereIn: [
        RideStatus.accepted.name,
        RideStatus.arrived.name,
        RideStatus.ongoing.name,
      ])
      .limit(1)
      .snapshots()
      .map((q) =>
          q.docs.isEmpty ? null : Ride.fromMap(q.docs.first.id, q.docs.first.data()));

  /// الطلبات المفتوحة اللي تناسب نوع مركبة السواق.
  @override
  Stream<List<Ride>> watchOpenRequests(Vehicle vehicle) => _rides
      .where('status', isEqualTo: RideStatus.searching.name)
      .where('vehicle', isEqualTo: vehicle.key)
      .limit(20)
      .snapshots()
      .map((q) => q.docs.map((d) => Ride.fromMap(d.id, d.data())).toList());

  /// قبول الطلب. بيتم جوه "transaction" علشان لو سواقين داسوا قبول في نفس
  /// اللحظة، واحد بس ياخد الرحلة.
  @override
  Future<bool> acceptRide(String rideId, AppUser me) =>
      _db.runTransaction((tx) async {
        final ref = _rides.doc(rideId);
        final snap = await tx.get(ref);
        if (!snap.exists || snap.data()!['status'] != RideStatus.searching.name) {
          return false;
        }
        tx.update(ref, {
          'status': RideStatus.accepted.name,
          'driverId': me.uid,
          'driverName': me.name,
          'driverPhone': me.phone,
          'driverCar': me.carModel ?? '',
          'driverPlate': me.plate ?? '',
          'acceptedAt': FieldValue.serverTimestamp(),
        });
        final token = snap.data()!['shareToken'];
        if (token is String) {
          tx.update(_shares.doc(token), {
            'status': RideStatus.accepted.name,
            'driverName': SharedTrip.firstName(me.name),
            'car': me.carModel ?? '',
            'plate': me.plate ?? '',
          });
        }
        return true;
      });

  CollectionReference<Map<String, dynamic>> get _shares => _db.collection('shares');

  @override
  Future<void> setRideStatus(String rideId, RideStatus s, {String? shareToken}) async {
    final batch = _db.batch();
    batch.update(_rides.doc(rideId), {
      'status': s.name,
      '${s.name}At': FieldValue.serverTimestamp(),
    });
    if (shareToken != null) batch.update(_shares.doc(shareToken), {'status': s.name});
    await batch.commit();
  }

  @override
  Future<void> updateDriverLocation(String rideId, double lat, double lng, {String? shareToken}) async {
    final batch = _db.batch();
    batch.update(_rides.doc(rideId), {'driverLat': lat, 'driverLng': lng});
    if (shareToken != null) batch.update(_shares.doc(shareToken), {'driverLat': lat, 'driverLng': lng});
    await batch.commit();
  }

  @override
  Stream<List<ChatMessage>> watchMessages(String rideId) => _rides
      .doc(rideId)
      .collection('messages')
      .orderBy('at')
      .snapshots()
      .map((q) => q.docs.map((d) => ChatMessage.fromMap(d.id, d.data())).toList());

  @override
  Future<void> sendMessage(String rideId, String text) =>
      _rides.doc(rideId).collection('messages').add({
        'from': uid,
        'text': text,
        'at': FieldValue.serverTimestamp(),
      });

  @override
  Future<String> shareRide(Ride ride) async {
    if (ride.shareToken != null) return ride.shareToken!;
    final token = newShareToken();
    final batch = _db.batch();
    batch.set(_shares.doc(token), SharedTrip.fromRide(token, ride).toMap());
    batch.update(_rides.doc(ride.id), {'shareToken': token});
    await batch.commit();
    return token;
  }

  @override
  Stream<SharedTrip?> watchShare(String token) => _shares
      .doc(token)
      .snapshots()
      .map((s) => s.exists ? SharedTrip.fromMap(s.id, s.data()!) : null);

  /// تقييم الراكب للسواق بعد الرحلة.
  @override
  Future<void> rateDriver(Ride ride, int stars) async {
    final batch = _db.batch();
    batch.update(_rides.doc(ride.id), {'riderRating': stars});
    batch.update(_users.doc(ride.driverId), {
      'driver.ratingSum': FieldValue.increment(stars),
      'driver.ratingCount': FieldValue.increment(1),
    });
    await batch.commit();
  }

  CollectionReference<Map<String, dynamic>> get _reports => _db.collection('reports');
  CollectionReference<Map<String, dynamic>> get _settlements => _db.collection('settlements');

  List<Ride> _ridesOf(QuerySnapshot<Map<String, dynamic>> q) =>
      q.docs.map((d) => Ride.fromMap(d.id, d.data())).toList();

  @override
  Stream<List<Ride>> watchMyRides() => _rides
      .where('riderId', isEqualTo: uid)
      .where('status', whereIn: [RideStatus.completed.name, RideStatus.cancelled.name])
      .snapshots()
      // الترتيب على الموبايل، علشان منحتاجش فهرس مركّب في Firestore.
      .map((q) => _ridesOf(q)
        ..sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0))));

  @override
  Future<void> savePlace(String key, Spot spot) =>
      _users.doc(uid).update({'saved.$key': spot.toMap()});

  @override
  Future<void> deleteAccount() async {
    await _users.doc(uid).delete();
    await auth.currentUser?.delete();
  }

  @override
  Stream<List<Ride>> watchDriverCompleted(String driverUid) => _rides
      .where('driverId', isEqualTo: driverUid)
      .where('status', isEqualTo: RideStatus.completed.name)
      .snapshots()
      .map(_ridesOf);

  @override
  Stream<List<Settlement>> watchSettlements(String driverUid) => _settlements
      .where('driverId', isEqualTo: driverUid)
      .snapshots()
      .map((q) => q.docs.map((d) => Settlement.fromMap(d.id, d.data())).toList());

  @override
  Future<void> createReport({
    required AppUser me,
    required ReportType type,
    String? rideId,
    required String text,
    double? lat,
    double? lng,
  }) =>
      _reports.add({
        'type': type.name,
        'byUid': uid,
        'byName': me.name,
        'byPhone': me.phone,
        'rideId': ?rideId,
        'text': text,
        'lat': ?lat,
        'lng': ?lng,
        'open': true,
        'createdAt': FieldValue.serverTimestamp(),
      });

  // ---------- الإدارة ----------
  @override
  Stream<List<AppUser>> watchDrivers() => _users
      .where('role', isEqualTo: 'driver')
      .snapshots()
      .map((q) => q.docs.map((d) => AppUser.fromMap(d.id, d.data())).toList());

  @override
  Future<void> setDriverStatus(String driverUid, DriverStatus s) =>
      _users.doc(driverUid).update({
        'driver.status': s.name,
        if (s != DriverStatus.approved) 'driver.online': false,
      });

  @override
  Stream<List<Ride>> watchRecentRides() => _rides
      .orderBy('createdAt', descending: true)
      .limit(50)
      .snapshots()
      .map((q) => q.docs.map((d) => Ride.fromMap(d.id, d.data())).toList());

  @override
  Stream<List<Report>> watchReports() => _reports
      .orderBy('createdAt', descending: true)
      .limit(100)
      .snapshots()
      .map((q) => q.docs.map((d) => Report.fromMap(d.id, d.data())).toList());

  @override
  Future<void> closeReport(String id) => _reports.doc(id).update({'open': false});

  @override
  Future<void> addSettlement(String driverUid, int amount) => _settlements.add({
        'driverId': driverUid,
        'amount': amount,
        'by': uid,
        'createdAt': FieldValue.serverTimestamp(),
      });

  static final _activeStatuses = [
    RideStatus.searching.name,
    RideStatus.accepted.name,
    RideStatus.arrived.name,
    RideStatus.ongoing.name,
  ];
}
