import 'dart:async';
import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../core/i18n.dart';
import '../core/models.dart';
import '../core/pricing.dart';
import '../core/zones.dart';
import 'repo.dart';
import 'routing.dart';

/// وضع العرض التجريبي: كل البيانات جوه الجهاز، ومعاها سواق وركاب
/// وهميين بيتحركوا على طرق حقيقية. بيشتغل لما مفيش مشروع Firebase متوصّل.
class DemoRepo implements Repo {
  static const riderId = 'demo-rider';
  static const driverId = 'demo-driver';
  static const adminId = 'demo-admin';

  /// السواق الوهمي اللي بيقبل طلبات الراكب، وبيبدأ من ميدان النصر.
  static final _botDriver = AppUser(
    uid: 'demo-bot-driver',
    name: t('أحمد سمير', 'Ahmed Samir'),
    phone: '01012345678',
    role: Role.driver,
    driverStatus: DriverStatus.approved,
    vehicle: Vehicle.economy,
    carModel: t('هيونداي إلنترا', 'Hyundai Elantra'),
    carColor: t('فضي', 'Silver'),
    plate: 'ط ص ر ٤٨٢١',
    online: true,
    ratingSum: 492,
    ratingCount: 100,
  );
  static const _botStart = LatLng(29.83799, 31.37701);
  static const _botRiderId = 'demo-bot-rider';

  final _changes = StreamController<void>.broadcast();
  final _auth = StreamController<String?>.broadcast();
  String? _uid;
  PriceTable _prices = const PriceTable();
  final Map<String, AppUser> _users = {};
  final List<Ride> _rides = [];
  final List<Report> _reports = [];
  final List<Settlement> _settlements = [];
  final Map<String, Coupon> _coupons = {};
  final Set<String> _couponUses = {};
  final Map<String, Referral> _referrals = {};
  final List<AuditEntry> _audit = [];
  final Map<String, List<ChatMessage>> _messages = {};
  final List<Timer> _timers = [];
  int _seq = 0;
  final _rand = math.Random();

  DemoRepo() {
    final now = DateTime.now();
    _users[riderId] = AppUser(
      uid: riderId,
      name: t('محمد علي', 'Mohamed Ali'),
      phone: '01000000001',
      role: Role.rider,
      inviteCode: 'MAYO7Q',
      riderStats: const Score(48, 10),
      saved: {'home': Spot.fromPlace(placeById('businessmen'))},
    );
    _users[driverId] = AppUser(
      uid: driverId,
      name: t('كريم حسن', 'Karim Hassan'),
      phone: '01000000002',
      role: Role.driver,
      driverStatus: DriverStatus.approved,
      vehicle: Vehicle.economy,
      carModel: t('تويوتا كورولا', 'Toyota Corolla'),
      carColor: t('أبيض', 'White'),
      plate: 'ق ن م ٣٧٢',
      licenseExpiry: now.add(const Duration(days: 20)),
      ratingSum: 470,
      ratingCount: 100,
      inviteCode: 'KRM42X',
    );
    _users[adminId] = AppUser(uid: adminId, name: t('الإدارة', 'Admin'), phone: '01000000000', role: Role.admin);
    _users[_botDriver.uid] = _botDriver;
    _users['demo-p1'] = AppUser(
      uid: 'demo-p1',
      name: t('يوسف محمد', 'Youssef Mohamed'),
      phone: '01000000011',
      role: Role.driver,
      driverStatus: DriverStatus.pending,
      vehicle: Vehicle.economy,
      carModel: t('تويوتا كورولا 2015', 'Toyota Corolla 2015'),
      carColor: t('أسود', 'Black'),
      plate: 'س ع د ٥١٢',
      licenseExpiry: now.add(const Duration(days: 400)),
    );
    _users['demo-p2'] = AppUser(
      uid: 'demo-p2',
      name: t('إسلام حسن', 'Islam Hassan'),
      phone: '01000000012',
      role: Role.driver,
      driverStatus: DriverStatus.pending,
      vehicle: Vehicle.moto,
      carModel: t('موتوسيكل بينيلي', 'Benelli motorbike'),
      carColor: t('أحمر', 'Red'),
      plate: 'م و ت ١٩',
      licenseExpiry: now.subtract(const Duration(days: 3)),
    );
    _users[_botRiderId] = AppUser(
      uid: _botRiderId,
      name: t('سارة أحمد', 'Sara Ahmed'),
      phone: '01000000033',
      role: Role.rider,
      riderStats: const Score(95, 20),
      createdAt: now.subtract(const Duration(days: 40)),
    );
    _users['demo-r3'] = AppUser(
      uid: 'demo-r3',
      name: t('مصطفى إبراهيم', 'Mostafa Ibrahim'),
      phone: '01000000034',
      role: Role.rider,
      riderStats: const Score(14, 5),
      owedFee: 10,
      createdAt: now.subtract(const Duration(days: 12)),
    );
    _users['demo-staff'] = AppUser(
      uid: 'demo-staff',
      name: t('نهى سعيد', 'Noha Saeed'),
      phone: '01000000040',
      role: Role.staff,
    );
    _coupons['MAYO10'] = Coupon(
        code: 'MAYO10', percent: true, value: 10, maxDiscount: 15, maxUses: 500, used: 37,
        expiresAt: now.add(const Duration(days: 30)));
    _coupons['WELCOME20'] = Coupon(
        code: 'WELCOME20', percent: false, value: 20, maxUses: 100, used: 12,
        expiresAt: now.add(const Duration(days: 60)));
    // الراكب التجريبي اتسجل بكود صاحبته، فعنده خصم دعوة متاح.
    _referrals[riderId] = const Referral(inviteeUid: riderId, inviter: _botRiderId);
    // رحلات قديمة علشان النشاط ولوحة الإدارة والتقارير مايبقوش فاضيين.
    _rides.addAll([
      _pastRide('hospital', 'sadat', 25, now.subtract(const Duration(hours: 3)), driverId),
      _pastRide('othaim', 'h1', 22, now.subtract(const Duration(hours: 2)), driverId, discount: 2),
      _pastRide('souq12', 'nasr', 35, now.subtract(const Duration(days: 1)), _botDriver.uid),
      _pastRide('z9', 'authority', 28, now.subtract(const Duration(days: 2)), _botDriver.uid, vehicle: Vehicle.comfort),
      _pastRide('m18', 'e4', 41, now.subtract(const Duration(days: 4)), driverId, vehicle: Vehicle.family),
      _pastRide('tawhid', 'omar', 12, now.subtract(const Duration(days: 9)), _botDriver.uid, vehicle: Vehicle.moto),
      _pastRide('sadat', 'souq12', 24, now.subtract(const Duration(days: 1, hours: 4)), driverId,
          status: RideStatus.cancelled, cancelFee: 10),
    ]);
    // حجزين مفتوحين للسواقين: واحد بكرة الصبح، وواحد كمان 40 دقيقة.
    final tomorrow9 = DateTime(now.year, now.month, now.day + 1, 9);
    _rides.add(_botBooking('j10', 'hospital', tomorrow9));
    _rides.add(_botBooking('e4', 'othaim', now.add(const Duration(minutes: 40))));
    _audit.addAll([
      AuditEntry(id: 'a1', byName: t('الإدارة', 'Admin'), action: 'قبول سواق', target: '${_users[driverId]!.name} 01000000002',
          at: now.subtract(const Duration(days: 3))),
      AuditEntry(id: 'a2', byName: t('نهى سعيد', 'Noha Saeed'), action: 'قفل بلاغ', target: 'rep-0',
          at: now.subtract(const Duration(days: 1))),
    ]);
  }

  Ride _pastRide(String from, String to, int price, DateTime at, String drv,
      {Vehicle vehicle = Vehicle.economy, RideStatus status = RideStatus.completed, int cancelFee = 0, int discount = 0}) {
    final d = _users[drv]!;
    final fin = price + (_rand.nextInt(5) - 2);
    return Ride(
      id: 'past-${_seq++}',
      riderId: riderId,
      riderName: _users[riderId]!.name,
      riderPhone: '01000000001',
      driverId: drv,
      driverName: d.name,
      driverPhone: d.phone,
      driverCar: d.carModel,
      driverColor: d.carColor,
      driverPlate: d.plate,
      vehicle: vehicle,
      pickup: Spot.fromPlace(placeById(from)),
      dropoff: Spot.fromPlace(placeById(to)),
      price: price,
      distanceM: price * 100,
      durationS: price * 20,
      commission: _prices.commission(price),
      fare: _prices.fare(vehicle),
      commissionPercent: _prices.commissionPercent,
      finalPrice: status == RideStatus.completed ? fin : null,
      finalCommission: status == RideStatus.completed ? _prices.commission(fin) : null,
      discount: discount,
      promo: discount > 0 ? const Promo.coupon('MAYO10') : null,
      status: status,
      cancelFee: cancelFee,
      cancelledBy: status == RideStatus.cancelled ? 'rider' : null,
      riderRating: status == RideStatus.completed ? 5 : null,
      ratedRider: status == RideStatus.completed ? 5 : null,
      createdAt: at,
      completedAt: status == RideStatus.completed ? at.add(const Duration(minutes: 12)) : null,
    );
  }

  Ride _botBooking(String from, String to, DateTime at) {
    final a = placeById(from), b = placeById(to);
    final est = Routing.estimate(LatLng(a.lat, a.lng), LatLng(b.lat, b.lng));
    final price = _prices.price(Vehicle.economy, est.meters, est.seconds);
    return Ride(
      id: 'book-${_seq++}',
      riderId: _botRiderId,
      riderName: _users[_botRiderId]!.name,
      riderPhone: '01000000033',
      riderScore: _users[_botRiderId]!.riderStats,
      vehicle: Vehicle.economy,
      pickup: Spot.fromPlace(a),
      dropoff: Spot.fromPlace(b),
      price: price,
      distanceM: est.meters,
      durationS: est.seconds,
      commission: _prices.commission(price),
      fare: _prices.fare(Vehicle.economy),
      commissionPercent: _prices.commissionPercent,
      status: RideStatus.scheduled,
      scheduledAt: at,
      createdAt: DateTime.now(),
    );
  }

  void _emit() => _changes.add(null);

  Stream<T> _watch<T>(T Function() read) async* {
    yield read();
    await for (final _ in _changes.stream) {
      yield read();
    }
  }

  Ride? _byId(String id) {
    for (final r in _rides) {
      if (r.id == id) return r;
    }
    return null;
  }

  void _put(Ride r) {
    final i = _rides.indexWhere((x) => x.id == r.id);
    if (i >= 0) {
      _rides[i] = r;
    } else {
      _rides.add(r);
    }
    _emit();
  }

  void _setUser(String id, AppUser Function(AppUser u) f) {
    final u = _users[id];
    if (u == null) return;
    _users[id] = f(u);
    _emit();
  }

  void _later(Duration d, void Function() f) => _timers.add(Timer(d, f));

  void _log(String action, String target) {
    _audit.insert(0, AuditEntry(id: 'a-${_seq++}', byName: _users[_uid]?.name ?? '', action: action, target: target, at: DateTime.now()));
  }

  // ---------- الدخول ----------
  @override
  bool get isDemo => true;

  @override
  Stream<String?> authState() async* {
    yield _uid;
    yield* _auth.stream;
  }

  /// الدخول في وضع العرض: بيختار يدخل راكب ولا سواق ولا إدارة.
  void signInAs(Role role) {
    _uid = switch (role) {
      Role.rider => riderId,
      Role.driver => driverId,
      Role.admin || Role.staff => adminId,
    };
    _auth.add(_uid);
    if (role == Role.driver) _scheduleBotRider();
  }

  @override
  Future<void> signOut() async {
    if (_uid == driverId) _setUser(driverId, (u) => u.copyWith(online: false));
    _uid = null;
    _auth.add(null);
  }

  @override
  String get uid => _uid ?? riderId;

  @override
  Stream<AppUser?> watchMe() => _watch(() => _users[_uid]);

  @override
  Future<void> createRider(String name, {String? friendCode}) async {}

  @override
  Future<void> createDriver({
    required String name,
    required Vehicle vehicle,
    required String carModel,
    required String color,
    required String plate,
    required DateTime licenseExpiry,
    String? friendCode,
  }) async {}

  @override
  Future<void> setOnline(bool online) async {
    _setUser(uid, (u) => u.copyWith(online: online));
    if (online) _scheduleBotRider();
  }

  @override
  Future<void> updateLicenseExpiry(DateTime d) async => _setUser(uid, (u) => u.copyWith(licenseExpiry: d));

  @override
  Future<String> ensureInviteCode(AppUser me) async {
    if (me.inviteCode != null) return me.inviteCode!;
    final c = newInviteCode(_rand);
    _setUser(me.uid, (u) => u.copyWith(inviteCode: c));
    return c;
  }

  // ---------- الأسعار ----------
  @override
  Stream<PriceTable> watchPrices() => _watch(() => _prices);

  @override
  Future<void> savePrices(PriceTable t) async {
    _prices = t;
    _log('تعديل الأسعار والإعدادات', '');
    _emit();
  }

  // ---------- الرحلات ----------
  @override
  Future<String> requestRide(AppUser me, RideRequest req, PriceTable prices) async {
    final id = 'ride-${_seq++}';
    final price = prices.price(req.vehicle, req.distanceM, req.durationS);
    _put(Ride(
      id: id,
      riderId: me.uid,
      riderName: me.name,
      riderPhone: me.phone,
      riderScore: me.riderStats,
      vehicle: req.vehicle,
      pickup: req.pickup,
      dropoff: req.dropoff,
      price: price,
      distanceM: req.distanceM,
      durationS: req.durationS,
      commission: prices.commission(price),
      fare: prices.fare(req.vehicle),
      commissionPercent: prices.commissionPercent,
      feeCarried: me.owedFee,
      promo: req.promo,
      discount: req.promo == null ? 0 : req.discount,
      status: req.scheduledAt == null ? RideStatus.searching : RideStatus.scheduled,
      scheduledAt: req.scheduledAt,
      createdAt: DateTime.now(),
    ));
    final promo = req.promo;
    if (promo != null && promo.isCoupon) {
      _couponUses.add('${promo.code}_${me.uid}');
      final c = _coupons[promo.code];
      if (c != null) {
        _coupons[promo.code] = Coupon(
            code: c.code, percent: c.percent, value: c.value, maxDiscount: c.maxDiscount,
            maxUses: c.maxUses, used: c.used + 1, active: c.active, expiresAt: c.expiresAt);
      }
    } else if (promo != null) {
      final r = _referrals[promo.code];
      if (r != null) {
        _referrals[promo.code] = Referral(
          inviteeUid: r.inviteeUid,
          inviter: r.inviter,
          inviteeUsed: r.inviteeUsed || promo.side == 'invitee',
          inviterUsed: r.inviterUsed || promo.side == 'inviter',
        );
      }
    }
    _emit();
    if (me.uid == riderId) {
      if (req.scheduledAt == null) {
        // السواق الوهمي بيقبل بعد 5 ثواني، وبيمشي الرحلة كلها لوحده.
        _later(const Duration(seconds: 5), () => _botAccept(id));
      } else {
        // وبيأكد الحجز بعد 6 ثواني.
        _later(const Duration(seconds: 6), () {
          final r = _byId(id);
          if (r != null && r.status == RideStatus.scheduled) _put(r.copyWith(status: RideStatus.booked, driver: _botDriver));
        });
      }
    }
    return id;
  }

  Future<void> _botAccept(String id) async {
    final r = _byId(id);
    if (r == null || r.status != RideStatus.searching) return;
    _put(r.copyWith(
        status: RideStatus.accepted,
        driver: _botDriver,
        acceptedAt: DateTime.now(),
        lat: _botStart.latitude,
        lng: _botStart.longitude));
    await _drive(id, _botStart, LatLng(r.pickup.lat, r.pickup.lng), RideStatus.accepted);
    final a = _byId(id);
    if (a == null || a.status != RideStatus.accepted) return;
    _put(a.copyWith(status: RideStatus.arrived, arrivedAt: DateTime.now()));
    _later(const Duration(seconds: 4), () async {
      final b = _byId(id);
      if (b == null || b.status != RideStatus.arrived) return;
      _put(b.copyWith(status: RideStatus.ongoing, ongoingAt: DateTime.now()));
      await _drive(id, LatLng(b.pickup.lat, b.pickup.lng), LatLng(b.dropoff.lat, b.dropoff.lng),
          RideStatus.ongoing);
      final c = _byId(id);
      if (c != null && c.status == RideStatus.ongoing) _finish(c, c.distanceM + _rand.nextInt(400));
    });
  }

  /// في العرض الرحلة بتخلص في ثواني، فبنحسب الوقت كأنه الوقت المتوقع.
  void _finish(Ride r, int meters) {
    final f = settleFare(r, meters, (r.ongoingAt ?? DateTime.now()).add(Duration(seconds: r.durationS)));
    _put(r.copyWith(
      status: RideStatus.completed,
      completedAt: DateTime.now(),
      finalPrice: f.price,
      finalDistanceM: f.meters,
      finalDurationS: f.seconds,
      finalCommission: f.commission,
    ));
    if (r.feeCarried > 0) _setUser(r.riderId, (u) => u.copyWith(owedFee: math.max(0, u.owedFee - r.feeCarried)));
  }

  /// يحرّك العربية على الطريق الحقيقي من [from] لـ [to] في حوالي 12 ثانية.
  Future<void> _drive(String id, LatLng from, LatLng to, RideStatus during) async {
    final route = await Routing.route(from, to);
    final pts = _densify(route.points, 40);
    for (final p in pts) {
      final r = _byId(id);
      if (r == null || r.status != during) return;
      _put(r.copyWith(lat: p.latitude, lng: p.longitude));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
  }

  /// يقسّم الطريق لعدد ثابت من النقط علشان الحركة تبقى ناعمة.
  List<LatLng> _densify(List<LatLng> pts, int n) {
    if (pts.length < 2) return pts;
    final segs = <double>[];
    var total = 0.0;
    for (var i = 1; i < pts.length; i++) {
      final d = distanceMeters(pts[i - 1].latitude, pts[i - 1].longitude, pts[i].latitude, pts[i].longitude);
      segs.add(d);
      total += d;
    }
    if (total == 0) return [pts.last];
    final out = <LatLng>[];
    for (var k = 1; k <= n; k++) {
      var w = total * k / n;
      var i = 0;
      while (i < segs.length - 1 && w > segs[i]) {
        w -= segs[i];
        i++;
      }
      final f = segs[i] == 0 ? 1.0 : (w / segs[i]).clamp(0.0, 1.0);
      final a = pts[i], b = pts[i + 1];
      out.add(LatLng(a.latitude + (b.latitude - a.latitude) * f, a.longitude + (b.longitude - a.longitude) * f));
    }
    return out;
  }

  /// لما المستخدم يكون سواق ومتاح: راكب وهمي يطلب مشوار بعد شوية.
  void _scheduleBotRider() {
    _later(const Duration(seconds: 4), () async {
      final me = _users[driverId];
      if (_uid != driverId || me == null || !me.online) return;
      final busy = _rides.any((r) =>
          r.status == RideStatus.searching ||
          (r.driverId == driverId && r.status.isActive));
      if (busy) return;
      final a = places[_rand.nextInt(places.length)];
      var b = places[_rand.nextInt(places.length)];
      if (b.id == a.id) b = places[(places.indexOf(a) + 5) % places.length];
      final route = await Routing.route(LatLng(a.lat, a.lng), LatLng(b.lat, b.lng));
      final v = me.vehicle ?? Vehicle.economy;
      final price = _prices.price(v, route.meters, route.seconds);
      final bot = _users[_botRiderId]!;
      _put(Ride(
        id: 'ride-${_seq++}',
        riderId: _botRiderId,
        riderName: bot.name,
        riderPhone: bot.phone,
        riderScore: bot.riderStats,
        vehicle: v,
        pickup: Spot.fromPlace(a),
        dropoff: Spot.fromPlace(b),
        price: price,
        distanceM: route.meters,
        durationS: route.seconds,
        commission: _prices.commission(price),
        fare: _prices.fare(v),
        commissionPercent: _prices.commissionPercent,
        status: RideStatus.searching,
        createdAt: DateTime.now(),
      ));
    });
  }

  @override
  Stream<Ride?> watchRide(String id) => _watch(() => _byId(id));

  @override
  Stream<Ride?> watchMyActiveRideAsRider() => _watch(() {
        for (final r in _rides.reversed) {
          if (r.riderId == uid && r.status.isActive) return r;
        }
        return null;
      });

  @override
  Stream<Ride?> watchMyActiveRideAsDriver() => _watch(() {
        for (final r in _rides.reversed) {
          if (r.driverId == uid &&
              (r.status == RideStatus.accepted ||
                  r.status == RideStatus.arrived ||
                  r.status == RideStatus.ongoing)) {
            return r;
          }
        }
        return null;
      });

  List<Ride> _byTime(Iterable<Ride> l) =>
      l.toList()..sort((a, b) => (a.scheduledAt ?? DateTime(0)).compareTo(b.scheduledAt ?? DateTime(0)));

  @override
  Stream<List<Ride>> watchMyUpcoming() =>
      _watch(() => _byTime(_rides.where((r) => r.riderId == uid && r.status.isUpcoming)));

  @override
  Future<void> activateScheduled(Ride r) async {
    final x = _byId(r.id);
    if (x == null || x.status != RideStatus.scheduled) return;
    _put(x.copyWith(status: RideStatus.searching));
    if (x.riderId == riderId) _later(const Duration(seconds: 5), () => _botAccept(x.id));
  }

  @override
  Stream<List<Ride>> watchOpenRequests(Vehicle vehicle) => _watch(() => _rides
      .where((r) => r.status == RideStatus.searching && r.vehicle == vehicle && r.riderId != uid)
      .toList());

  @override
  Stream<List<Ride>> watchScheduledRequests(Vehicle vehicle) => _watch(() => _byTime(
      _rides.where((r) => r.status == RideStatus.scheduled && r.vehicle == vehicle && r.riderId != uid)));

  @override
  Stream<List<Ride>> watchMyBookings() =>
      _watch(() => _byTime(_rides.where((r) => r.driverId == uid && r.status == RideStatus.booked)));

  @override
  Future<bool> bookRide(String rideId, AppUser me) async {
    final r = _byId(rideId);
    if (r == null || r.status != RideStatus.scheduled) return false;
    _put(r.copyWith(status: RideStatus.booked, driver: me));
    return true;
  }

  @override
  Future<void> unbookRide(Ride r) async {
    final x = _byId(r.id);
    if (x != null) _put(x.copyWith(status: RideStatus.scheduled, clearDriver: true));
  }

  @override
  Future<void> startBooked(Ride r) async {
    final x = _byId(r.id);
    if (x == null) return;
    const start = LatLng(29.84210, 31.37531);
    _put(x.copyWith(status: RideStatus.accepted, acceptedAt: DateTime.now(), lat: start.latitude, lng: start.longitude));
    unawaited(_drive(r.id, start, LatLng(x.pickup.lat, x.pickup.lng), RideStatus.accepted));
  }

  @override
  Future<bool> acceptRide(String rideId, AppUser me) async {
    final r = _byId(rideId);
    if (r == null || r.status != RideStatus.searching) return false;
    // السواق (المستخدم) بيبدأ من ميدان السادات، والعربية بتتحرك لوحدها.
    const start = LatLng(29.84210, 31.37531);
    _put(r.copyWith(
        status: RideStatus.accepted, driver: me, acceptedAt: DateTime.now(), lat: start.latitude, lng: start.longitude));
    unawaited(_drive(rideId, start, LatLng(r.pickup.lat, r.pickup.lng), RideStatus.accepted));
    return true;
  }

  @override
  Future<void> setRideStatus(String rideId, RideStatus s, {String? shareToken}) async {
    final r = _byId(rideId);
    if (r == null) return;
    final now = DateTime.now();
    _put(r.copyWith(
      status: s,
      arrivedAt: s == RideStatus.arrived ? now : null,
      ongoingAt: s == RideStatus.ongoing ? now : null,
    ));
    if (s == RideStatus.ongoing && r.driverId == driverId) {
      unawaited(_drive(rideId, LatLng(r.pickup.lat, r.pickup.lng),
          LatLng(r.dropoff.lat, r.dropoff.lng), RideStatus.ongoing));
    }
  }

  @override
  Future<void> completeRide(Ride r, int gpsMeters) async {
    final x = _byId(r.id);
    if (x == null) return;
    _finish(x, gpsMeters > 0 ? gpsMeters : x.distanceM + _rand.nextInt(300));
    if (x.driverId == driverId) _scheduleBotRider();
  }

  @override
  Future<void> cancelRide(Ride r, {required Actor by, int fee = 0}) async {
    final x = _byId(r.id);
    if (x == null) return;
    _put(x.copyWith(status: RideStatus.cancelled, cancelFee: fee, cancelledBy: by.name));
    if (fee > 0) _setUser(x.riderId, (u) => u.copyWith(owedFee: u.owedFee + fee));
    if (x.driverId == driverId) _scheduleBotRider();
  }

  @override
  Future<void> updateDriverLocation(String rideId, double lat, double lng, {String? shareToken}) async {}

  @override
  Stream<List<ChatMessage>> watchMessages(String rideId) =>
      _watch(() => [...?_messages[rideId]]);

  @override
  Future<void> sendMessage(String rideId, String text) async {
    _addMessage(rideId, uid, text);
    // الطرف الوهمي بيرد بعد ثانيتين.
    final r = _byId(rideId);
    if (r == null) return;
    final botIsDriver = r.driverId == _botDriver.uid && uid == r.riderId;
    final botIsRider = r.riderId == _botRiderId && uid == r.driverId;
    if (!botIsDriver && !botIsRider) return;
    _later(const Duration(seconds: 2), () {
      final now = _byId(rideId);
      if (now == null || !now.status.isActive) return;
      _addMessage(rideId, botIsDriver ? _botDriver.uid : _botRiderId,
          botIsDriver ? _driverReply(text, now) : _riderReply(text));
    });
  }

  void _addMessage(String rideId, String from, String text) {
    (_messages[rideId] ??= []).add(
        ChatMessage(id: 'm-${_seq++}', from: from, text: text, at: DateTime.now()));
    _emit();
  }

  String _driverReply(String text, Ride r) {
    if (text.contains('فين') || text.contains('قدامك')) {
      return r.status == RideStatus.arrived ? 'أنا وصلت ومستنيك تحت' : 'قدامي دقيقتين وأكون عندك';
    }
    if (text.contains('مستني')) return 'تمام، جاي حالاً';
    if (text.contains('اتصل')) return 'حاضر، هتصل بيك أول ما أوصل';
    return 'تمام 👍';
  }

  String _riderReply(String text) {
    if (text.contains('وصلت')) return 'نازلة حالاً';
    if (text.contains('فين')) return 'أنا واقفة قدام البوابة';
    return 'تمام، شكراً';
  }

  @override
  Future<String> shareRide(Ride ride) async {
    final r = _byId(ride.id);
    if (r?.shareToken != null) return r!.shareToken!;
    final token = newShareToken();
    if (r != null) _put(r.copyWith(shareToken: token));
    return token;
  }

  @override
  Stream<SharedTrip?> watchShare(String token) => _watch(() {
        for (final r in _rides) {
          if (r.shareToken == token) return SharedTrip.fromRide(token, r);
        }
        return null;
      });

  @override
  Future<void> rateDriver(Ride ride, int stars) async {
    final r = _byId(ride.id);
    if (r != null) _put(r.copyWith(riderRating: stars));
    if (ride.driverId != null) {
      _setUser(ride.driverId!, (u) => u.copyWith(ratingSum: u.ratingSum + stars, ratingCount: u.ratingCount + 1));
    }
  }

  @override
  Future<void> rateRider(Ride ride, int stars) async {
    final r = _byId(ride.id);
    if (r != null) _put(r.copyWith(ratedRider: stars));
    _setUser(ride.riderId,
        (u) => u.copyWith(riderStats: Score(u.riderStats.sum + stars, u.riderStats.count + 1)));
  }

  @override
  Stream<List<Ride>> watchMyRides() => _watch(() => _rides.reversed
      .where((r) => r.riderId == uid && (r.status == RideStatus.completed || r.status == RideStatus.cancelled))
      .toList());

  @override
  Future<void> savePlace(String key, Spot spot) async {
    _setUser(uid, (u) => u.copyWith(saved: {...u.saved, key: spot}));
  }

  @override
  Future<void> deleteAccount() async {
    // في العرض بنرجع لشاشة الدخول بس، علشان التجربة تفضل شغالة.
    await signOut();
  }

  // ---------- الخصومات ----------
  @override
  Future<CouponCheck> checkCoupon(String code) async {
    final c = code.trim().toUpperCase();
    return (coupon: _coupons[c], usedByMe: _couponUses.contains('${c}_$uid'));
  }

  @override
  Stream<List<Referral>> watchMyReferrals() => _watch(() =>
      _referrals.values.where((r) => r.inviteeUid == uid || r.inviter == uid).toList());

  // ---------- حساب السواق ----------
  @override
  Stream<List<Ride>> watchDriverRides(String driverUid) => _watch(() => _rides
      .where((r) =>
          r.driverId == driverUid && (r.status == RideStatus.completed || r.status == RideStatus.cancelled))
      .toList());

  @override
  Stream<List<Settlement>> watchSettlements(String driverUid) =>
      _watch(() => _settlements.where((x) => x.driverId == driverUid).toList());

  @override
  Future<void> createReport({
    required AppUser me,
    required ReportType type,
    String? rideId,
    required String text,
    double? lat,
    double? lng,
  }) async {
    _reports.insert(
        0,
        Report(
          id: 'rep-${_seq++}',
          type: type,
          byUid: me.uid,
          byName: me.name,
          byPhone: me.phone,
          rideId: rideId,
          text: text,
          lat: lat,
          lng: lng,
          createdAt: DateTime.now(),
        ));
    _emit();
  }

  // ---------- الإدارة ----------
  @override
  Stream<List<AppUser>> watchDrivers() =>
      _watch(() => _users.values.where((u) => u.role == Role.driver).toList());

  @override
  Stream<List<AppUser>> watchRiders() =>
      _watch(() => _users.values.where((u) => u.role == Role.rider || u.role == Role.staff).toList());

  @override
  Future<void> setDriverStatus(AppUser driver, DriverStatus s) async {
    _setUser(driver.uid, (u) => u.copyWith(status: s, online: s == DriverStatus.approved ? null : false));
    _log(switch (s) {
      DriverStatus.approved => 'قبول سواق',
      DriverStatus.blocked => 'إيقاف سواق',
      DriverStatus.pending => 'إرجاع سواق للمراجعة',
    }, '${driver.name} ${driver.phone}');
    _emit();
  }

  @override
  Future<void> setSuspended(AppUser u, bool suspended) async {
    _setUser(u.uid, (x) => x.copyWith(suspended: suspended));
    _log(suspended ? 'إيقاف راكب' : 'رفع الإيقاف عن راكب', '${u.name} ${u.phone}');
    _emit();
  }

  @override
  Future<void> setStaff(AppUser u, bool staff) async {
    _setUser(u.uid, (x) => x.copyWith(role: staff ? Role.staff : Role.rider));
    _log(staff ? 'إضافة موظف' : 'إلغاء صلاحية موظف', '${u.name} ${u.phone}');
    _emit();
  }

  List<Ride> _newest(Iterable<Ride> l) =>
      l.toList()..sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));

  @override
  Stream<List<Ride>> watchRecentRides() => _watch(() => _newest(_rides));

  @override
  Stream<List<Ride>> watchRidesBetween(DateTime from, DateTime to) => _watch(() => _newest(_rides.where((r) {
        final c = r.createdAt;
        return c != null && !c.isBefore(from) && c.isBefore(to);
      })));

  @override
  Stream<List<Report>> watchReports() => _watch(() => [..._reports]);

  @override
  Future<void> closeReport(String id) async {
    final i = _reports.indexWhere((r) => r.id == id);
    if (i < 0) return;
    final r = _reports[i];
    _reports[i] = Report(
      id: r.id,
      type: r.type,
      byUid: r.byUid,
      byName: r.byName,
      byPhone: r.byPhone,
      rideId: r.rideId,
      text: r.text,
      lat: r.lat,
      lng: r.lng,
      open: false,
      createdAt: r.createdAt,
    );
    _log('قفل بلاغ', id);
    _emit();
  }

  @override
  Future<void> addSettlement(AppUser driver, int amount) async {
    _settlements.add(Settlement(
        id: 'set-${_seq++}', driverId: driver.uid, amount: amount, createdAt: DateTime.now()));
    _log('تسجيل تحصيل $amount ج', '${driver.name} ${driver.phone}');
    _emit();
  }

  @override
  Stream<List<Coupon>> watchCoupons() => _watch(() => _coupons.values.toList());

  @override
  Future<void> createCoupon(Coupon c) async {
    _coupons[c.code] = c;
    _log('إضافة كوبون ${c.label}', c.code);
    _emit();
  }

  @override
  Future<void> setCouponActive(Coupon c, bool active) async {
    _coupons[c.code] = Coupon(
        code: c.code, percent: c.percent, value: c.value, maxDiscount: c.maxDiscount,
        maxUses: c.maxUses, used: c.used, active: active, expiresAt: c.expiresAt);
    _log(active ? 'تشغيل كوبون' : 'إيقاف كوبون', c.code);
    _emit();
  }

  @override
  Stream<List<AuditEntry>> watchAudit() => _watch(() => [..._audit]);
}
