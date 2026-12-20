import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../core/i18n.dart';
import '../core/models.dart';
import '../core/pricing.dart';

/// نتيجة البحث عن كوبون.
typedef CouponCheck = ({Coupon? coupon, bool usedByMe});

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

  /// [friendCode] كود دعوة صاحب (اختياري). بيرمي [StateError] لو الكود غلط.
  Future<void> createRider(String name, {String? friendCode});
  Future<void> createDriver({
    required String name,
    required Vehicle vehicle,
    required String carModel,
    required String color,
    required String plate,
    required DateTime licenseExpiry,
    String? friendCode,
  });
  Future<void> setOnline(bool online);
  Future<void> updateLicenseExpiry(DateTime d);

  /// كود الدعوة بتاع المستخدم (بيعمله لو مش موجود).
  Future<String> ensureInviteCode(AppUser me);

  Stream<PriceTable> watchPrices();
  Future<void> savePrices(PriceTable t);

  // ---------- الرحلات ----------
  /// طلب رحلة دلوقتي، أو حجز لميعاد لو [RideRequest.scheduledAt] موجود.
  Future<String> requestRide(AppUser me, RideRequest req, PriceTable prices);
  Stream<Ride?> watchRide(String id);
  Stream<Ride?> watchMyActiveRideAsRider();
  Stream<Ride?> watchMyActiveRideAsDriver();

  /// رحلات الراكب المحجوزة لمواعيد جاية.
  Stream<List<Ride>> watchMyUpcoming();

  /// الراكب: ميعاد الحجز قرّب ومحدش أكّد، نحوّلها لطلب عادي.
  Future<void> activateScheduled(Ride r);

  Stream<List<Ride>> watchOpenRequests(Vehicle vehicle);

  /// السواق: الحجوزات المفتوحة لفئته، والحجوزات اللي هو أكّدها.
  Stream<List<Ride>> watchScheduledRequests(Vehicle vehicle);
  Stream<List<Ride>> watchMyBookings();
  Future<bool> bookRide(String rideId, AppUser me);
  Future<void> unbookRide(Ride r);
  Future<void> startBooked(Ride r);

  Future<bool> acceptRide(String rideId, AppUser me);

  /// وصلت / بدأت الرحلة. [shareToken] علشان لينك المتابعة يتحدث كمان.
  Future<void> setRideStatus(String rideId, RideStatus s, {String? shareToken});

  /// إنهاء الرحلة بالسعر النهائي. [gpsMeters] المسافة اللي اتمشت فعلاً.
  Future<void> completeRide(Ride r, int gpsMeters);

  /// إلغاء من الراكب أو السواق. [fee] رسوم الإلغاء لو المهلة عدّت.
  Future<void> cancelRide(Ride r, {required Actor by, int fee = 0});

  Future<void> updateDriverLocation(String rideId, double lat, double lng, {String? shareToken});
  Future<void> rateDriver(Ride ride, int stars);
  Future<void> rateRider(Ride ride, int stars);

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

  // ---------- الخصومات ----------
  Future<CouponCheck> checkCoupon(String code);

  /// دعوات المستخدم (هو اللي اتدعى، أو هو اللي دعا).
  Stream<List<Referral>> watchMyReferrals();

  // ---------- حساب السواق ----------
  /// رحلات السواق اللي خلصت أو اتلغت (للأرباح والمديونية).
  Stream<List<Ride>> watchDriverRides(String driverUid);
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

  // ---------- الإدارة ----------
  Stream<List<AppUser>> watchDrivers();
  Stream<List<AppUser>> watchRiders();
  Future<void> setDriverStatus(AppUser driver, DriverStatus s);
  Future<void> setSuspended(AppUser u, bool suspended);
  Future<void> setStaff(AppUser u, bool staff);
  Stream<List<Ride>> watchRecentRides();
  Stream<List<Ride>> watchRidesBetween(DateTime from, DateTime to);
  Stream<List<Report>> watchReports();
  Future<void> closeReport(String id);
  Future<void> addSettlement(AppUser driver, int amount);
  Stream<List<Coupon>> watchCoupons();
  Future<void> createCoupon(Coupon c);
  Future<void> setCouponActive(Coupon c, bool active);
  Stream<List<AuditEntry>> watchAudit();
}

/// مكافأة الدعوة المتاحة للمستخدم [uid] من قايمة دعواته، لو فيه.
Promo? referralRewardFor(String uid, List<Referral> refs) {
  for (final r in refs) {
    final p = r.rewardFor(uid);
    if (p != null && p.side == 'invitee') return p;
  }
  for (final r in refs) {
    final p = r.rewardFor(uid);
    if (p != null) return p;
  }
  return null;
}

/// كود دعوة عشوائي من 6 حروف وأرقام سهلة القراية.
String newInviteCode([math.Random? rnd]) {
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final r = rnd ?? math.Random.secure();
  return List.generate(6, (_) => chars[r.nextInt(chars.length)]).join();
}

/// رسوم الإلغاء المستحقة دلوقتي حسب حالة الرحلة ومين بيلغي.
int cancelFeeFor(Ride r, Actor by, PriceTable p, DateTime now) {
  if (p.cancelFee <= 0) return 0;
  if (by == Actor.rider) {
    if (r.status == RideStatus.arrived) return p.cancelFee;
    if (r.status == RideStatus.accepted && r.acceptedAt != null &&
        now.difference(r.acceptedAt!) > const Duration(minutes: PriceTable.freeCancelMinutes)) {
      return p.cancelFee;
    }
    return 0;
  }
  if (by == Actor.driver && r.status == RideStatus.arrived) return p.cancelFee;
  return 0;
}

/// السواق يقدر يلغي بعد ما وصل بس لو استنى [PriceTable.noShowMinutes] دقايق.
bool driverMayCancelNoShow(Ride r, DateTime now) =>
    r.arrivedAt != null &&
    now.difference(r.arrivedAt!) > const Duration(minutes: PriceTable.noShowMinutes);

/// السواق يقدر يبدأ التحرك لحجز قبل ميعاده بـ 45 دقيقة.
bool bookingStartable(Ride r, DateTime now) =>
    r.scheduledAt != null && now.isAfter(r.scheduledAt!.subtract(const Duration(minutes: 45)));

/// الحجز اللي محدش أكّده يتحول لطلب عادي قبل ميعاده بـ 15 دقيقة.
bool scheduledDue(Ride r, DateTime now) =>
    r.status == RideStatus.scheduled &&
    r.scheduledAt != null &&
    now.isAfter(r.scheduledAt!.subtract(const Duration(minutes: 15)));

/// حساب السواق من رحلاته وتسوياته.
DriverLedger ledgerFrom(String driverUid, List<Ride> rides, List<Settlement> settlements) {
  var trips = 0, collected = 0, commission = 0, discounts = 0, fees = 0, credits = 0;
  for (final r in rides) {
    if (r.driverId != driverUid) continue;
    if (r.status == RideStatus.completed) {
      trips++;
      collected += r.toPay;
      commission += r.commissionDue;
      discounts += r.discountUsed;
      fees += r.feeCarried;
    } else if (r.status == RideStatus.cancelled && r.cancelFee > 0) {
      credits += r.cancelFee;
    }
  }
  return DriverLedger(
    trips: trips,
    collected: collected,
    commission: commission,
    discounts: discounts,
    feesCollected: fees,
    feeCredits: credits,
    settled: settlements.fold(0, (a, s) => a + s.amount),
  );
}

/// التشغيل الحقيقي على Firebase (Firestore + تسجيل برقم الموبايل).
class FirebaseRepo implements Repo {
  final _db = FirebaseFirestore.instance;
  final auth = FirebaseAuth.instance;

  /// اسم المستخدم الحالي (لسجل إجراءات الإدارة).
  String _myName = '';

  @override
  bool get isDemo => false;

  @override
  Stream<String?> authState() => auth.authStateChanges().map((u) => u?.uid);

  @override
  Future<void> signOut() => auth.signOut();

  CollectionReference<Map<String, dynamic>> col(String name) => _db.collection(name);
  CollectionReference<Map<String, dynamic>> get _users => col('users');
  CollectionReference<Map<String, dynamic>> get _rides => col('rides');
  CollectionReference<Map<String, dynamic>> get _shares => col('shares');
  CollectionReference<Map<String, dynamic>> get _reports => col('reports');
  CollectionReference<Map<String, dynamic>> get _settlements => col('settlements');
  CollectionReference<Map<String, dynamic>> get _coupons => col('coupons');
  CollectionReference<Map<String, dynamic>> get _referrals => col('referrals');
  DocumentReference<Map<String, dynamic>> get _pricing => col('settings').doc('pricing');

  @override
  String get uid => auth.currentUser!.uid;

  String get _phone => auth.currentUser?.phoneNumber ?? '';

  List<Ride> _ridesOf(QuerySnapshot<Map<String, dynamic>> q) =>
      q.docs.map((d) => Ride.fromMap(d.id, d.data())).toList();

  Ride? _firstRide(QuerySnapshot<Map<String, dynamic>> q) =>
      q.docs.isEmpty ? null : Ride.fromMap(q.docs.first.id, q.docs.first.data());

  List<Ride> _sortedNewest(List<Ride> l) =>
      l..sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));

  // ---------- المستخدمين ----------
  @override
  Stream<AppUser?> watchMe() => _users.doc(uid).snapshots().map((s) {
        if (!s.exists) return null;
        final u = AppUser.fromMap(s.id, s.data()!);
        _myName = u.name;
        return u;
      });

  /// بيعمل المستخدم وكود دعوته، ولو معاه كود صاحب بيسجّل الدعوة.
  Future<void> _createUser(Map<String, dynamic> data, String? friendCode) async {
    String? inviter;
    final fc = friendCode?.trim().toUpperCase() ?? '';
    if (fc.isNotEmpty) {
      final inv = await col('invites').doc(fc).get();
      inviter = inv.data()?['uid'] as String?;
      if (inviter == null || inviter == uid) {
        throw StateError(t('كود الدعوة مش صحيح', 'That invite code is not valid'));
      }
    }
    for (var attempt = 0;; attempt++) {
      final code = newInviteCode();
      final batch = _db.batch();
      batch.set(_users.doc(uid), {
        ...data,
        'phone': _phone,
        'inviteCode': code,
        'createdAt': FieldValue.serverTimestamp(),
      });
      batch.set(col('invites').doc(code), {'uid': uid});
      if (inviter != null) {
        batch.set(_referrals.doc(uid), {
          'inviter': inviter,
          'code': fc,
          'inviteeUsed': false,
          'inviterUsed': false,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
      try {
        await batch.commit();
        return;
      } on FirebaseException catch (e) {
        // كود الدعوة اتاخد قبل كده (نادر جداً): نجرب كود تاني
        if (e.code != 'permission-denied' || attempt >= 2) rethrow;
      }
    }
  }

  @override
  Future<void> createRider(String name, {String? friendCode}) =>
      _createUser({'name': name, 'role': 'rider'}, friendCode);

  @override
  Future<void> createDriver({
    required String name,
    required Vehicle vehicle,
    required String carModel,
    required String color,
    required String plate,
    required DateTime licenseExpiry,
    String? friendCode,
  }) =>
      _createUser({
        'name': name,
        'role': 'driver',
        'driver': {
          'status': 'pending',
          'vehicle': vehicle.key,
          'carModel': carModel,
          'color': color,
          'plate': plate,
          'licenseExpiry': Timestamp.fromDate(licenseExpiry),
          'online': false,
          'ratingSum': 0,
          'ratingCount': 0,
        },
      }, friendCode);

  @override
  Future<void> setOnline(bool online) =>
      _users.doc(uid).update({'driver.online': online});

  @override
  Future<void> updateLicenseExpiry(DateTime d) =>
      _users.doc(uid).update({'driver.licenseExpiry': Timestamp.fromDate(d)});

  @override
  Future<String> ensureInviteCode(AppUser me) async {
    if (me.inviteCode != null) return me.inviteCode!;
    for (var attempt = 0;; attempt++) {
      final code = newInviteCode();
      final batch = _db.batch();
      batch.set(col('invites').doc(code), {'uid': uid});
      batch.update(_users.doc(uid), {'inviteCode': code});
      try {
        await batch.commit();
        return code;
      } on FirebaseException {
        if (attempt >= 2) rethrow;
      }
    }
  }

  // ---------- الأسعار ----------
  @override
  Stream<PriceTable> watchPrices() =>
      _pricing.snapshots().map((s) => PriceTable.fromMap(s.data()));

  @override
  Future<void> savePrices(PriceTable t) async {
    final batch = _db.batch();
    batch.set(_pricing, t.toMap());
    _audit(batch, 'تعديل الأسعار والإعدادات', '');
    await batch.commit();
  }

  // ---------- الرحلات ----------
  @override
  Future<String> requestRide(AppUser me, RideRequest req, PriceTable prices) async {
    final ref = _rides.doc();
    final price = prices.price(req.vehicle, req.distanceM, req.durationS);
    final batch = _db.batch();
    batch.set(ref, {
      'riderId': uid,
      'riderName': me.name,
      'riderPhone': me.phone,
      'riderScore': {'sum': me.riderStats.sum, 'count': me.riderStats.count},
      'vehicle': req.vehicle.key,
      'pickup': req.pickup.toMap(),
      'dropoff': req.dropoff.toMap(),
      'price': price,
      'distanceM': req.distanceM,
      'durationS': req.durationS,
      'fare': prices.fare(req.vehicle).toMap(),
      'commissionPercent': prices.commissionPercent,
      'commission': prices.commission(price),
      'feeCarried': me.owedFee,
      'status': (req.scheduledAt == null ? RideStatus.searching : RideStatus.scheduled).name,
      if (req.scheduledAt != null) 'scheduledAt': Timestamp.fromDate(req.scheduledAt!),
      if (req.promo != null) 'promo': req.promo!.toMap(),
      if (req.promo != null) 'discount': req.discount,
      'createdAt': FieldValue.serverTimestamp(),
    });
    final promo = req.promo;
    if (promo != null && promo.isCoupon) {
      batch.set(col('couponUses').doc('${promo.code}_$uid'), {'uid': uid, 'code': promo.code, 'rideId': ref.id});
      batch.update(_coupons.doc(promo.code), {'used': FieldValue.increment(1)});
    } else if (promo != null) {
      final side = promo.side; // invitee / inviter
      batch.update(_referrals.doc(promo.code), {'${side}Used': true, '${side}Ride': ref.id});
    }
    await batch.commit();
    return ref.id;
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
      .map(_firstRide);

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
      .map(_firstRide);

  @override
  Stream<List<Ride>> watchMyUpcoming() => _rides
      .where('riderId', isEqualTo: uid)
      .where('status', whereIn: [RideStatus.scheduled.name, RideStatus.booked.name])
      .snapshots()
      .map((q) => _ridesOf(q)..sort((a, b) => (a.scheduledAt ?? DateTime(0)).compareTo(b.scheduledAt ?? DateTime(0))));

  @override
  Future<void> activateScheduled(Ride r) =>
      _rides.doc(r.id).update({'status': RideStatus.searching.name});

  /// الطلبات المفتوحة اللي تناسب نوع مركبة السواق.
  @override
  Stream<List<Ride>> watchOpenRequests(Vehicle vehicle) => _rides
      .where('status', isEqualTo: RideStatus.searching.name)
      .where('vehicle', isEqualTo: vehicle.key)
      .limit(20)
      .snapshots()
      .map(_ridesOf);

  @override
  Stream<List<Ride>> watchScheduledRequests(Vehicle vehicle) => _rides
      .where('status', isEqualTo: RideStatus.scheduled.name)
      .where('vehicle', isEqualTo: vehicle.key)
      .limit(30)
      .snapshots()
      .map((q) => _ridesOf(q)..sort((a, b) => (a.scheduledAt ?? DateTime(0)).compareTo(b.scheduledAt ?? DateTime(0))));

  @override
  Stream<List<Ride>> watchMyBookings() => _rides
      .where('driverId', isEqualTo: uid)
      .where('status', isEqualTo: RideStatus.booked.name)
      .snapshots()
      .map((q) => _ridesOf(q)..sort((a, b) => (a.scheduledAt ?? DateTime(0)).compareTo(b.scheduledAt ?? DateTime(0))));

  Map<String, dynamic> _driverFields(AppUser me) => {
        'driverId': me.uid,
        'driverName': me.name,
        'driverPhone': me.phone,
        'driverCar': me.carModel ?? '',
        'driverColor': me.carColor ?? '',
        'driverPlate': me.plate ?? '',
        'driverScore': {'sum': me.ratingSum, 'count': me.ratingCount},
      };

  /// قبول الطلب أو الحجز جوه "transaction" علشان لو سواقين داسوا في نفس
  /// اللحظة، واحد بس ياخده.
  Future<bool> _take(String rideId, AppUser me, RideStatus from, RideStatus to) =>
      _db.runTransaction((tx) async {
        final ref = _rides.doc(rideId);
        final snap = await tx.get(ref);
        if (!snap.exists || snap.data()!['status'] != from.name) return false;
        tx.update(ref, {
          'status': to.name,
          ..._driverFields(me),
          '${to.name}At': FieldValue.serverTimestamp(),
        });
        final token = snap.data()!['shareToken'];
        if (token is String) {
          tx.update(_shares.doc(token), {
            'status': to.name,
            'driverName': SharedTrip.firstName(me.name),
            'car': me.carModel ?? '',
            'plate': me.plate ?? '',
          });
        }
        return true;
      });

  @override
  Future<bool> acceptRide(String rideId, AppUser me) =>
      _take(rideId, me, RideStatus.searching, RideStatus.accepted);

  @override
  Future<bool> bookRide(String rideId, AppUser me) =>
      _take(rideId, me, RideStatus.scheduled, RideStatus.booked);

  @override
  Future<void> unbookRide(Ride r) => _rides.doc(r.id).update({
        'status': RideStatus.scheduled.name,
        for (final k in [..._driverFields(_blankDriver).keys, 'bookedAt']) k: FieldValue.delete(),
      });

  static const _blankDriver = AppUser(uid: '', name: '', phone: '', role: Role.driver);

  @override
  Future<void> startBooked(Ride r) => _rides.doc(r.id).update({
        'status': RideStatus.accepted.name,
        'acceptedAt': FieldValue.serverTimestamp(),
      });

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
  Future<void> completeRide(Ride r, int gpsMeters) async {
    Future<void> attempt(bool withTime) {
      final batch = _db.batch();
      final data = <String, dynamic>{
        'status': RideStatus.completed.name,
        'completedAt': FieldValue.serverTimestamp(),
      };
      if (r.fare != null) {
        final now = DateTime.now();
        final f = settleFare(r, gpsMeters, withTime ? now : (r.ongoingAt ?? now));
        data.addAll({
          'finalPrice': f.price,
          'finalDistanceM': f.meters,
          'finalDurationS': f.seconds,
          'finalCommission': f.commission,
        });
      }
      batch.update(_rides.doc(r.id), data);
      if (r.shareToken != null) batch.update(_shares.doc(r.shareToken), {'status': RideStatus.completed.name});
      if (r.feeCarried > 0) {
        batch.update(_users.doc(r.riderId), {'owedFee': FieldValue.increment(-r.feeCarried), 'feeRide': r.id});
      }
      return batch.commit();
    }

    try {
      await attempt(true);
    } on FirebaseException catch (e) {
      // لو ساعة الموبايل مش مظبوطة والوقت اترفض، نحسب بالمسافة بس.
      if (e.code != 'permission-denied' || r.fare == null) rethrow;
      await attempt(false);
    }
  }

  @override
  Future<void> cancelRide(Ride r, {required Actor by, int fee = 0}) async {
    Future<void> attempt(int f) {
      final batch = _db.batch();
      batch.update(_rides.doc(r.id), {
        'status': RideStatus.cancelled.name,
        'cancelledAt': FieldValue.serverTimestamp(),
        'cancelledBy': by.name,
        if (f > 0) 'cancelFee': f,
      });
      if (r.shareToken != null) batch.update(_shares.doc(r.shareToken), {'status': RideStatus.cancelled.name});
      if (f > 0) {
        batch.update(_users.doc(r.riderId), {'owedFee': FieldValue.increment(f), 'feeRide': r.id});
      }
      return batch.commit();
    }

    try {
      await attempt(fee);
    } on FirebaseException catch (e) {
      // فرق بسيط في الساعة حوالين مهلة الإلغاء المجاني: نجرب العكس.
      final other = fee > 0 ? 0 : (await watchPrices().first).cancelFee;
      if (e.code != 'permission-denied' || r.status != RideStatus.accepted || by != Actor.rider || other == fee) {
        rethrow;
      }
      await attempt(other);
    }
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
      'driver.lastRatedRide': ride.id,
    });
    await batch.commit();
  }

  /// تقييم السواق للراكب بعد الرحلة.
  @override
  Future<void> rateRider(Ride ride, int stars) async {
    final batch = _db.batch();
    batch.update(_rides.doc(ride.id), {'ratedRider': stars});
    batch.update(_users.doc(ride.riderId), {
      'riderStats.sum': FieldValue.increment(stars),
      'riderStats.count': FieldValue.increment(1),
      'riderStats.lastRide': ride.id,
    });
    await batch.commit();
  }

  @override
  Stream<List<Ride>> watchMyRides() => _rides
      .where('riderId', isEqualTo: uid)
      .where('status', whereIn: [RideStatus.completed.name, RideStatus.cancelled.name])
      .snapshots()
      // الترتيب على الموبايل، علشان منحتاجش فهرس مركّب في Firestore.
      .map((q) => _sortedNewest(_ridesOf(q)));

  @override
  Future<void> savePlace(String key, Spot spot) =>
      _users.doc(uid).update({'saved.$key': spot.toMap()});

  @override
  Future<void> deleteAccount() async {
    await _users.doc(uid).delete();
    await auth.currentUser?.delete();
  }

  // ---------- الخصومات ----------
  @override
  Future<CouponCheck> checkCoupon(String code) async {
    final c = code.trim().toUpperCase();
    if (!Coupon.codePattern.hasMatch(c)) return (coupon: null, usedByMe: false);
    final snap = await _coupons.doc(c).get();
    if (!snap.exists) return (coupon: null, usedByMe: false);
    final use = await col('couponUses').doc('${c}_$uid').get();
    return (coupon: _couponOf(snap.id, snap.data()!), usedByMe: use.exists);
  }

  Coupon _couponOf(String code, Map<String, dynamic> m) => Coupon(
        code: code,
        percent: m['type'] == 'percent',
        value: (m['value'] as num?)?.toInt() ?? 0,
        maxDiscount: (m['maxDiscount'] as num?)?.toInt() ?? 0,
        maxUses: (m['maxUses'] as num?)?.toInt() ?? 0,
        used: (m['used'] as num?)?.toInt() ?? 0,
        active: m['active'] as bool? ?? false,
        expiresAt: toDate(m['expiresAt']) ?? DateTime(2000),
      );

  @override
  Stream<List<Referral>> watchMyReferrals() {
    final mine = _referrals.doc(uid).snapshots().map(
        (s) => s.exists ? [Referral.fromMap(s.id, s.data()!)] : <Referral>[]);
    final invited = _referrals
        .where('inviter', isEqualTo: uid)
        .snapshots()
        .map((q) => q.docs.map((d) => Referral.fromMap(d.id, d.data())).toList());
    return combineLatest2(mine, invited, (a, b) => [...a, ...b]);
  }

  // ---------- حساب السواق ----------
  @override
  Stream<List<Ride>> watchDriverRides(String driverUid) => _rides
      .where('driverId', isEqualTo: driverUid)
      .where('status', whereIn: [RideStatus.completed.name, RideStatus.cancelled.name])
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
  /// كل إجراء من فريق الإدارة بيتسجل في نفس العملية.
  void _audit(WriteBatch batch, String action, String target) {
    batch.set(col('audit').doc(), {
      'by': uid,
      'byName': _myName,
      'action': action,
      'target': target,
      'at': FieldValue.serverTimestamp(),
    });
  }

  List<AppUser> _usersOf(QuerySnapshot<Map<String, dynamic>> q) =>
      q.docs.map((d) => AppUser.fromMap(d.id, d.data())).toList();

  @override
  Stream<List<AppUser>> watchDrivers() =>
      _users.where('role', isEqualTo: 'driver').snapshots().map(_usersOf);

  @override
  Stream<List<AppUser>> watchRiders() =>
      _users.where('role', whereIn: ['rider', 'staff']).snapshots().map(_usersOf);

  @override
  Future<void> setDriverStatus(AppUser driver, DriverStatus s) async {
    final batch = _db.batch();
    batch.update(_users.doc(driver.uid), {
      'driver.status': s.name,
      if (s != DriverStatus.approved) 'driver.online': false,
    });
    _audit(batch, switch (s) {
      DriverStatus.approved => 'قبول سواق',
      DriverStatus.blocked => 'إيقاف سواق',
      DriverStatus.pending => 'إرجاع سواق للمراجعة',
    }, '${driver.name} ${driver.phone}');
    await batch.commit();
  }

  @override
  Future<void> setSuspended(AppUser u, bool suspended) async {
    final batch = _db.batch();
    batch.update(_users.doc(u.uid), {'suspended': suspended});
    final ban = col('bans').doc(u.phone.isEmpty ? u.uid : u.phone);
    if (suspended) {
      batch.set(ban, {'uid': u.uid, 'at': FieldValue.serverTimestamp()});
    } else {
      batch.delete(ban);
    }
    _audit(batch, suspended ? 'إيقاف راكب' : 'رفع الإيقاف عن راكب', '${u.name} ${u.phone}');
    await batch.commit();
  }

  @override
  Future<void> setStaff(AppUser u, bool staff) async {
    final batch = _db.batch();
    batch.update(_users.doc(u.uid), {'role': staff ? 'staff' : 'rider'});
    _audit(batch, staff ? 'إضافة موظف' : 'إلغاء صلاحية موظف', '${u.name} ${u.phone}');
    await batch.commit();
  }

  @override
  Stream<List<Ride>> watchRecentRides() => _rides
      .orderBy('createdAt', descending: true)
      .limit(50)
      .snapshots()
      .map(_ridesOf);

  @override
  Stream<List<Ride>> watchRidesBetween(DateTime from, DateTime to) => _rides
      .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(from))
      .where('createdAt', isLessThan: Timestamp.fromDate(to))
      .orderBy('createdAt', descending: true)
      .limit(2000)
      .snapshots()
      .map(_ridesOf);

  @override
  Stream<List<Report>> watchReports() => _reports
      .orderBy('createdAt', descending: true)
      .limit(100)
      .snapshots()
      .map((q) => q.docs.map((d) => Report.fromMap(d.id, d.data())).toList());

  @override
  Future<void> closeReport(String id) async {
    final batch = _db.batch();
    batch.update(_reports.doc(id), {'open': false});
    _audit(batch, 'قفل بلاغ', id);
    await batch.commit();
  }

  @override
  Future<void> addSettlement(AppUser driver, int amount) async {
    final batch = _db.batch();
    batch.set(_settlements.doc(), {
      'driverId': driver.uid,
      'amount': amount,
      'by': uid,
      'createdAt': FieldValue.serverTimestamp(),
    });
    _audit(batch, 'تسجيل تحصيل $amount ج', '${driver.name} ${driver.phone}');
    await batch.commit();
  }

  @override
  Stream<List<Coupon>> watchCoupons() => _coupons.snapshots().map((q) =>
      q.docs.map((d) => _couponOf(d.id, d.data())).toList()
        ..sort((a, b) => b.expiresAt.compareTo(a.expiresAt)));

  @override
  Future<void> createCoupon(Coupon c) async {
    final batch = _db.batch();
    batch.set(_coupons.doc(c.code), {
      'type': c.percent ? 'percent' : 'fixed',
      'value': c.value,
      'maxDiscount': c.maxDiscount,
      'maxUses': c.maxUses,
      'used': 0,
      'active': true,
      'expiresAt': Timestamp.fromDate(c.expiresAt),
    });
    _audit(batch, 'إضافة كوبون ${c.label}', c.code);
    await batch.commit();
  }

  @override
  Future<void> setCouponActive(Coupon c, bool active) async {
    final batch = _db.batch();
    batch.update(_coupons.doc(c.code), {'active': active});
    _audit(batch, active ? 'تشغيل كوبون' : 'إيقاف كوبون', c.code);
    await batch.commit();
  }

  @override
  Stream<List<AuditEntry>> watchAudit() => col('audit')
      .orderBy('at', descending: true)
      .limit(200)
      .snapshots()
      .map((q) => q.docs.map((d) => AuditEntry.fromMap(d.id, d.data())).toList());

  static final _activeStatuses = [
    RideStatus.searching.name,
    RideStatus.accepted.name,
    RideStatus.arrived.name,
    RideStatus.ongoing.name,
  ];
}

/// بيجمع آخر قيمة من stream-ين في stream واحد.
Stream<R> combineLatest2<A, B, R>(Stream<A> a, Stream<B> b, R Function(A, B) f) {
  late StreamController<R> c;
  StreamSubscription<A>? sa;
  StreamSubscription<B>? sb;
  A? va;
  B? vb;
  var hasA = false, hasB = false;
  void emit() {
    if (hasA && hasB) c.add(f(va as A, vb as B));
  }

  c = StreamController<R>(
    onListen: () {
      sa = a.listen((v) {
        va = v;
        hasA = true;
        emit();
      }, onError: c.addError);
      sb = b.listen((v) {
        vb = v;
        hasB = true;
        emit();
      }, onError: c.addError);
    },
    onCancel: () async {
      await sa?.cancel();
      await sb?.cancel();
    },
  );
  return c.stream;
}
