import 'zones.dart';

enum Vehicle { car, moto }

extension VehicleX on Vehicle {
  String get label => this == Vehicle.car ? 'عربية' : 'موتوسيكل';
  String get key => name;
  static Vehicle parse(String s) => s == 'moto' ? Vehicle.moto : Vehicle.car;
}

/// جدول الأسعار: لكل نوع مركبة 3 أسعار
/// [جوه نفس المنطقة، منطقة جنبها، منطقة بعيدة].
class PriceTable {
  final List<int> car;
  final List<int> moto;
  final int commissionPercent;

  const PriceTable({
    this.car = const [20, 30, 45],
    this.moto = const [10, 15, 25],
    this.commissionPercent = 10,
  });

  factory PriceTable.fromMap(Map<String, dynamic>? m) {
    if (m == null) return const PriceTable();
    List<int> list(dynamic v, List<int> fallback) {
      if (v is List && v.length == 3) {
        return v.map((e) => (e as num).toInt()).toList();
      }
      return fallback;
    }

    return PriceTable(
      car: list(m['car'], const [20, 30, 45]),
      moto: list(m['moto'], const [10, 15, 25]),
      commissionPercent:
          (m['commissionPercent'] as num?)?.toInt() ?? 10,
    );
  }

  Map<String, dynamic> toMap() =>
      {'car': car, 'moto': moto, 'commissionPercent': commissionPercent};

  int price(Vehicle v, Zone from, Zone to) =>
      (v == Vehicle.car ? car : moto)[distanceClass(from, to)];

  int commission(int fare) => (fare * commissionPercent / 100).round();
}

/// 0 = نفس المنطقة، 1 = منطقة جنبها، 2 = أبعد.
int distanceClass(Zone a, Zone b) {
  final dx = (a.gx - b.gx).abs();
  final dy = (a.gy - b.gy).abs();
  final d = dx > dy ? dx : dy;
  return d > 2 ? 2 : d;
}
