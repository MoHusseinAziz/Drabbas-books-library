import 'dart:async';
import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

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
  static const _botDriver = AppUser(
    uid: 'demo-bot-driver',
    name: 'أحمد سمير',
    phone: '01012345678',
    role: Role.driver,
    driverStatus: DriverStatus.approved,
    vehicle: Vehicle.economy,
    carModel: 'هيونداي إلنترا فضي',
    plate: 'ط ص ر ٤٨٢١',
    online: true,
    ratingSum: 492,
    ratingCount: 100,
  );
  static const _botStart = LatLng(29.83799, 31.37701);

  final _changes = StreamController<void>.broadcast();
  final _auth = StreamController<String?>.broadcast();
  String? _uid;
  PriceTable _prices = const PriceTable();
  final Map<String, AppUser> _users = {};
  final List<Ride> _rides = [];
  final List<Report> _reports = [];
  final List<Settlement> _settlements = [];
  final Map<String, List<ChatMessage>> _messages = {};
  final List<Timer> _timers = [];
  int _seq = 0;
  final _rand = math.Random();

  DemoRepo() {
    _users[riderId] = AppUser(
      uid: riderId,
      name: 'محمد علي',
      phone: '01000000001',
      role: Role.rider,
      saved: {'home': Spot.fromPlace(placeById('businessmen'))},
    );
    _users[driverId] = const AppUser(
      uid: driverId,
      name: 'كريم حسن',
      phone: '01000000002',
      role: Role.driver,
      driverStatus: DriverStatus.approved,
      vehicle: Vehicle.economy,
      carModel: 'تويوتا كورولا أبيض',
      plate: 'ق ن م ٣٧٢',
      ratingSum: 470,
      ratingCount: 100,
    );
    _users[adminId] = const AppUser(
        uid: adminId, name: 'الإدارة', phone: '01000000000', role: Role.admin);
    _users[_botDriver.uid] = _botDriver;
    _users['demo-p1'] = const AppUser(
      uid: 'demo-p1',
      name: 'يوسف محمد',
      phone: '01000000011',
      role: Role.driver,
      driverStatus: DriverStatus.pending,
      vehicle: Vehicle.economy,
      carModel: 'تويوتا كورولا 2015',
      plate: 'س ع د ٥١٢',
    );
    _users['demo-p2'] = const AppUser(
      uid: 'demo-p2',
      name: 'إسلام حسن',
      phone: '01000000012',
      role: Role.driver,
      driverStatus: DriverStatus.pending,
      vehicle: Vehicle.moto,
      carModel: 'موتوسيكل بينيلي',
      plate: 'م و ت ١٩',
    );
    // رحلات قديمة علشان النشاط ولوحة الإدارة مايبقوش فاضيين.
    final now = DateTime.now();
    _rides.addAll([
      _pastRide('hospital', 'sadat', 25, now.subtract(const Duration(hours: 3)), driverId),
      _pastRide('othaim', 'h1', 12, now.subtract(const Duration(hours: 2)), driverId),
      _pastRide('souq12', 'nasr', 35, now.subtract(const Duration(days: 1)), _botDriver.uid),
    ]);
  }

  Ride _pastRide(String from, String to, int price, DateTime at, String drv) {
    final d = _users[drv]!;
    return Ride(
      id: 'past-${_seq++}',
      riderId: riderId,
      riderName: 'محمد علي',
      riderPhone: '01000000001',
      driverId: drv,
      driverName: d.name,
      driverPhone: d.phone,
      driverCar: d.carModel,
      driverPlate: d.plate,
      vehicle: Vehicle.economy,
      pickup: Spot.fromPlace(placeById(from)),
      dropoff: Spot.fromPlace(placeById(to)),
      price: price,
      commission: _prices.commission(price),
      status: RideStatus.completed,
      riderRating: 5,
      createdAt: at,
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

  void _later(Duration d, void Function() f) => _timers.add(Timer(d, f));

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
      Role.admin => adminId,
    };
    _auth.add(_uid);
    if (role == Role.driver) _scheduleBotRider();
  }

  @override
  Future<void> signOut() async {
    if (_uid == driverId) _setUser(driverId, online: false);
    _uid = null;
    _auth.add(null);
  }

  @override
  String get uid => _uid ?? riderId;

  void _setUser(String id,
      {bool? online, DriverStatus? status, int? addRating, Map<String, Spot>? saved}) {
    final u = _users[id];
    if (u == null) return;
    _users[id] = AppUser(
      uid: u.uid,
      name: u.name,
      phone: u.phone,
      role: u.role,
      driverStatus: status ?? u.driverStatus,
      vehicle: u.vehicle,
      carModel: u.carModel,
      plate: u.plate,
      online: online ?? u.online,
      ratingSum: u.ratingSum + (addRating ?? 0),
      ratingCount: u.ratingCount + (addRating == null ? 0 : 1),
      saved: saved ?? u.saved,
    );
    _emit();
  }

  @override
  Stream<AppUser?> watchMe() => _watch(() => _users[_uid]);

  @override
  Future<void> createRider(String name) async {}

  @override
  Future<void> createDriver(
      {required String name,
      required Vehicle vehicle,
      required String carModel,
      required String plate}) async {}

  @override
  Future<void> setOnline(bool online) async {
    _setUser(uid, online: online);
    if (online) _scheduleBotRider();
  }

  // ---------- الأسعار ----------
  @override
  Stream<PriceTable> watchPrices() => _watch(() => _prices);

  @override
  Future<void> savePrices(PriceTable t) async {
    _prices = t;
    _emit();
  }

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
    final id = 'ride-${_seq++}';
    _put(Ride(
      id: id,
      riderId: me.uid,
      riderName: me.name,
      riderPhone: me.phone,
      vehicle: vehicle,
      pickup: pickup,
      dropoff: dropoff,
      price: price,
      distanceM: distanceM,
      durationS: durationS,
      commission: commission,
      status: RideStatus.searching,
      createdAt: DateTime.now(),
    ));
    // السواق الوهمي بيقبل بعد 5 ثواني، وبيمشي الرحلة كلها لوحده.
    if (me.uid == riderId) _later(const Duration(seconds: 5), () => _botAccept(id));
    return id;
  }

  Future<void> _botAccept(String id) async {
    final r = _byId(id);
    if (r == null || r.status != RideStatus.searching) return;
    _put(_copy(r,
        status: RideStatus.accepted,
        driver: _botDriver,
        lat: _botStart.latitude,
        lng: _botStart.longitude));
    await _drive(id, _botStart, LatLng(r.pickup.lat, r.pickup.lng), RideStatus.accepted);
    final a = _byId(id);
    if (a == null || a.status != RideStatus.accepted) return;
    _put(_copy(a, status: RideStatus.arrived));
    _later(const Duration(seconds: 4), () async {
      final b = _byId(id);
      if (b == null || b.status != RideStatus.arrived) return;
      _put(_copy(b, status: RideStatus.ongoing));
      await _drive(id, LatLng(b.pickup.lat, b.pickup.lng), LatLng(b.dropoff.lat, b.dropoff.lng),
          RideStatus.ongoing);
      final c = _byId(id);
      if (c != null && c.status == RideStatus.ongoing) {
        _put(_copy(c, status: RideStatus.completed));
      }
    });
  }

  /// يحرّك العربية على الطريق الحقيقي من [from] لـ [to] في حوالي 12 ثانية.
  Future<void> _drive(String id, LatLng from, LatLng to, RideStatus during) async {
    final route = await Routing.route(from, to);
    final pts = _densify(route.points, 40);
    for (final p in pts) {
      final r = _byId(id);
      if (r == null || r.status != during) return;
      _put(_copy(r, lat: p.latitude, lng: p.longitude));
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
      _put(Ride(
        id: 'ride-${_seq++}',
        riderId: 'demo-bot-rider',
        riderName: 'سارة أحمد',
        riderPhone: '01000000033',
        vehicle: me.vehicle ?? Vehicle.economy,
        pickup: Spot.fromPlace(a),
        dropoff: Spot.fromPlace(b),
        price: _prices.price(me.vehicle ?? Vehicle.economy, route.meters, route.seconds),
        distanceM: route.meters,
        durationS: route.seconds,
        commission: _prices.commission(_prices.price(me.vehicle ?? Vehicle.economy, route.meters, route.seconds)),
        status: RideStatus.searching,
        createdAt: DateTime.now(),
      ));
    });
  }

  Ride _copy(Ride r, {RideStatus? status, AppUser? driver, double? lat, double? lng, int? rating}) => Ride(
        id: r.id,
        riderId: r.riderId,
        riderName: r.riderName,
        riderPhone: r.riderPhone,
        driverId: driver?.uid ?? r.driverId,
        driverName: driver?.name ?? r.driverName,
        driverPhone: driver?.phone ?? r.driverPhone,
        driverCar: driver?.carModel ?? r.driverCar,
        driverPlate: driver?.plate ?? r.driverPlate,
        vehicle: r.vehicle,
        pickup: r.pickup,
        dropoff: r.dropoff,
        price: r.price,
        distanceM: r.distanceM,
        durationS: r.durationS,
        commission: r.commission,
        status: status ?? r.status,
        driverLat: lat ?? r.driverLat,
        driverLng: lng ?? r.driverLng,
        riderRating: rating ?? r.riderRating,
        createdAt: r.createdAt,
        shareToken: r.shareToken,
      );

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

  @override
  Stream<List<Ride>> watchOpenRequests(Vehicle vehicle) => _watch(() => _rides
      .where((r) => r.status == RideStatus.searching && r.vehicle == vehicle && r.riderId != uid)
      .toList());

  @override
  Future<bool> acceptRide(String rideId, AppUser me) async {
    final r = _byId(rideId);
    if (r == null || r.status != RideStatus.searching) return false;
    // السواق (المستخدم) بيبدأ من ميدان السادات، والعربية بتتحرك لوحدها.
    const start = LatLng(29.84210, 31.37531);
    _put(_copy(r, status: RideStatus.accepted, driver: me, lat: start.latitude, lng: start.longitude));
    unawaited(_drive(rideId, start, LatLng(r.pickup.lat, r.pickup.lng), RideStatus.accepted));
    return true;
  }

  @override
  Future<void> setRideStatus(String rideId, RideStatus s, {String? shareToken}) async {
    final r = _byId(rideId);
    if (r == null) return;
    _put(_copy(r, status: s));
    if (s == RideStatus.ongoing && r.driverId == driverId) {
      unawaited(_drive(rideId, LatLng(r.pickup.lat, r.pickup.lng),
          LatLng(r.dropoff.lat, r.dropoff.lng), RideStatus.ongoing));
    }
    if ((s == RideStatus.completed || s == RideStatus.cancelled) && r.driverId == driverId) {
      _scheduleBotRider();
    }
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
    final botIsRider = r.riderId == 'demo-bot-rider' && uid == r.driverId;
    if (!botIsDriver && !botIsRider) return;
    _later(const Duration(seconds: 2), () {
      final now = _byId(rideId);
      if (now == null || !now.status.isActive) return;
      _addMessage(rideId, botIsDriver ? _botDriver.uid : 'demo-bot-rider',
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
    if (r != null) {
      _put(Ride(
        id: r.id,
        riderId: r.riderId,
        riderName: r.riderName,
        riderPhone: r.riderPhone,
        driverId: r.driverId,
        driverName: r.driverName,
        driverPhone: r.driverPhone,
        driverCar: r.driverCar,
        driverPlate: r.driverPlate,
        vehicle: r.vehicle,
        pickup: r.pickup,
        dropoff: r.dropoff,
        price: r.price,
        distanceM: r.distanceM,
        durationS: r.durationS,
        commission: r.commission,
        status: r.status,
        driverLat: r.driverLat,
        driverLng: r.driverLng,
        riderRating: r.riderRating,
        createdAt: r.createdAt,
        shareToken: token,
      ));
    }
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
    if (r != null) _put(_copy(r, rating: stars));
    if (ride.driverId != null) _setUser(ride.driverId!, addRating: stars);
  }

  @override
  Stream<List<Ride>> watchMyRides() => _watch(() => _rides.reversed
      .where((r) => r.riderId == uid && !r.status.isActive)
      .toList());

  @override
  Future<void> savePlace(String key, Spot spot) async {
    final u = _users[uid];
    if (u != null) _setUser(uid, saved: {...u.saved, key: spot});
  }

  @override
  Future<void> deleteAccount() async {
    // في العرض بنرجع لشاشة الدخول بس، علشان التجربة تفضل شغالة.
    await signOut();
  }

  @override
  Stream<List<Ride>> watchDriverCompleted(String driverUid) => _watch(() =>
      _rides.where((r) => r.driverId == driverUid && r.status == RideStatus.completed).toList());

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
  Future<void> setDriverStatus(String driverUid, DriverStatus s) async =>
      _setUser(driverUid, status: s, online: s == DriverStatus.approved ? null : false);

  @override
  Stream<List<Ride>> watchRecentRides() => _watch(() {
        final list = [..._rides];
        list.sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));
        return list;
      });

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
    _emit();
  }

  @override
  Future<void> addSettlement(String driverUid, int amount) async {
    _settlements.add(Settlement(
        id: 'set-${_seq++}', driverId: driverUid, amount: amount, createdAt: DateTime.now()));
    _emit();
  }
}
