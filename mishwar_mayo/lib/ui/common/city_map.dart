import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/zones.dart';

/// خريطة المدينة (OpenStreetMap - مجانية).
class CityMap extends StatelessWidget {
  final Spot? pickup;
  final Spot? dropoff;
  final LatLng? car;
  final void Function(LatLng point)? onTap;
  final MapController? controller;

  const CityMap(
      {super.key,
      this.pickup,
      this.dropoff,
      this.car,
      this.onTap,
      this.controller});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FlutterMap(
      mapController: controller,
      options: MapOptions(
        initialCenter: const LatLng(cityLat, cityLng),
        initialZoom: 14,
        minZoom: 12,
        maxZoom: 18,
        onTap: onTap == null ? null : (_, p) => onTap!(p),
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.mishwarmayo.mishwar_mayo',
        ),
        if (pickup != null && dropoff != null)
          PolylineLayer(polylines: [
            Polyline(
              points: [
                LatLng(pickup!.lat, pickup!.lng),
                LatLng(dropoff!.lat, dropoff!.lng)
              ],
              color: scheme.primary,
              strokeWidth: 4,
              pattern: StrokePattern.dashed(segments: const [8, 8]),
            ),
          ]),
        MarkerLayer(markers: [
          if (pickup != null)
            Marker(
              point: LatLng(pickup!.lat, pickup!.lng),
              width: 36,
              height: 36,
              child: Icon(Icons.my_location, color: scheme.primary, size: 32),
            ),
          if (dropoff != null)
            Marker(
              point: LatLng(dropoff!.lat, dropoff!.lng),
              width: 40,
              height: 40,
              alignment: Alignment.topCenter,
              child: Icon(Icons.location_on, color: scheme.error, size: 40),
            ),
          if (car != null)
            Marker(
              point: car!,
              width: 40,
              height: 40,
              child: Container(
                decoration: BoxDecoration(
                  color: scheme.secondary,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: const Icon(Icons.directions_car,
                    color: Colors.black87, size: 22),
              ),
            ),
        ]),
        const RichAttributionWidget(attributions: [
          TextSourceAttribution('© OpenStreetMap'),
        ]),
      ],
    );
  }
}
