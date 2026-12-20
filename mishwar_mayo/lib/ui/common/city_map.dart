import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/pricing.dart';
import '../../core/zones.dart';
import 'theme.dart';

/// مزوّد الخرايط: OpenStreetMap (مجاني ومن غير مفتاح).
/// سياسة الاستخدام بتسمح بالاستخدام الخفيف زي التجربة والبداية. لما عدد
/// المستخدمين يكبر، يتبدل الرابط ده بمزوّد مدفوع رخيص أو سيرفر خرايط خاص،
/// من غير ما يتغير باقي الكود.
class MapTiles {
  static const url = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
}

/// خريطة المدينة: نقطة الركوب، الوجهة، الطريق الحقيقي، والعربية.
class CityMap extends StatefulWidget {
  final Spot? pickup;
  final Spot? dropoff;
  final List<LatLng>? route;
  final LatLng? car;
  final void Function(LatLng point)? onTap;
  final EdgeInsets padding;

  /// دايرة منطقة الخدمة (في إعدادات الإدارة).
  final ServiceArea? area;

  const CityMap({
    super.key,
    this.pickup,
    this.dropoff,
    this.route,
    this.car,
    this.onTap,
    this.area,
    this.padding = const EdgeInsets.fromLTRB(40, 90, 40, 360),
  });

  @override
  State<CityMap> createState() => _CityMapState();
}

class _CityMapState extends State<CityMap> {
  final _controller = MapController();
  bool _ready = false;

  List<LatLng> get _focus => [
        ...?widget.route,
        if (widget.pickup != null) LatLng(widget.pickup!.lat, widget.pickup!.lng),
        if (widget.dropoff != null) LatLng(widget.dropoff!.lat, widget.dropoff!.lng),
        if (widget.car != null && widget.route == null) widget.car!,
      ];

  void _fit() {
    if (!_ready) return;
    final pts = _focus;
    if (pts.length >= 2) {
      _controller.fitCamera(CameraFit.coordinates(
          coordinates: pts, padding: widget.padding, maxZoom: 17));
    } else if (pts.length == 1) {
      _controller.move(pts.first, 15.5);
    }
  }

  @override
  void didUpdateWidget(covariant CityMap old) {
    super.didUpdateWidget(old);
    final changed = old.route != widget.route ||
        old.pickup?.name != widget.pickup?.name ||
        old.dropoff?.name != widget.dropoff?.name;
    if (changed) WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final routeColor = dark ? qafLime : qafMidnight;
    return FlutterMap(
      mapController: _controller,
      options: MapOptions(
        initialCenter: const LatLng(cityLat, cityLng),
        initialZoom: 14.5,
        minZoom: 12,
        maxZoom: 18,
        onMapReady: () {
          _ready = true;
          _fit();
        },
        onTap: widget.onTap == null ? null : (_, p) => widget.onTap!(p),
      ),
      children: [
        TileLayer(
          urlTemplate: MapTiles.url,
          userAgentPackageName: 'com.mishwarmayo.mishwar_mayo',
          tileBuilder: dark ? darkModeTileBuilder : null,
        ),
        if (widget.area != null)
          CircleLayer(circles: [
            CircleMarker(
              point: LatLng(widget.area!.lat, widget.area!.lng),
              radius: widget.area!.radiusM.toDouble(),
              useRadiusInMeter: true,
              color: qafLime.withValues(alpha: .18),
              borderColor: qafMidnight,
              borderStrokeWidth: 2,
            ),
          ]),
        if (widget.route != null && widget.route!.length > 1)
          PolylineLayer(polylines: [
            Polyline(points: widget.route!, color: Colors.white, strokeWidth: 9),
            Polyline(points: widget.route!, color: routeColor, strokeWidth: 5.5),
          ]),
        MarkerLayer(markers: [
          if (widget.pickup != null)
            Marker(
              point: LatLng(widget.pickup!.lat, widget.pickup!.lng),
              width: 26,
              height: 26,
              child: Container(
                decoration: BoxDecoration(
                  color: qafMidnight,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2.5),
                ),
                child: const Center(
                  child: CircleAvatar(radius: 4, backgroundColor: qafLime),
                ),
              ),
            ),
          if (widget.dropoff != null)
            Marker(
              point: LatLng(widget.dropoff!.lat, widget.dropoff!.lng),
              width: 24,
              height: 24,
              child: Container(
                decoration: BoxDecoration(
                  color: qafMidnight,
                  border: Border.all(color: Colors.white, width: 2.5),
                ),
                child: Center(child: Container(width: 7, height: 7, color: qafLime)),
              ),
            ),
          if (widget.car != null)
            Marker(
              point: widget.car!,
              width: 40,
              height: 40,
              child: Container(
                decoration: BoxDecoration(
                  color: qafMidnight,
                  shape: BoxShape.circle,
                  border: Border.all(color: qafLime, width: 2.5),
                  boxShadow: const [BoxShadow(blurRadius: 6, color: Colors.black26)],
                ),
                child: const Icon(Icons.local_taxi, color: qafLime, size: 22),
              ),
            ),
        ]),
        const RichAttributionWidget(
          alignment: AttributionAlignment.bottomLeft,
          attributions: [
            TextSourceAttribution('© OpenStreetMap contributors'),
            TextSourceAttribution('OSRM'),
          ],
        ),
      ],
    );
  }
}
