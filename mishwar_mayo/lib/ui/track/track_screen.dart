import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/models.dart';
import '../../data/repo.dart';
import '../common/city_map.dart';
import '../common/theme.dart';

/// عنوان نسخة الويب، اللي لينكات المتابعة بتفتح عليها.
const kWebAppUrl = 'https://mohusseinaziz.github.io/Drabbas-books-library/';

String trackLink(String token) => '$kWebAppUrl?track=$token';

/// شاشة المتابعة اللي بتفتح من لينك المشاركة: من غير تسجيل دخول، وبتعرض
/// مكان العربية وحالة الرحلة لحظة بلحظة.
class TrackScreen extends StatelessWidget {
  final String token;
  final bool preview;
  const TrackScreen({super.key, required this.token, this.preview = false});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: preview,
        title: Row(mainAxisSize: MainAxisSize.min, children: [
          Text('مشوار', style: TextStyle(fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.primary)),
          const SizedBox(width: 4),
          const CircleAvatar(radius: 4, backgroundColor: qafLime),
          const SizedBox(width: 10),
          const Text('متابعة رحلة'),
        ]),
      ),
      body: StreamBuilder<SharedTrip?>(
        stream: Repo.instance.watchShare(token),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final trip = snap.data;
          if (trip == null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  Repo.instance.isDemo
                      ? 'ده لينك من نسخة العرض، وبيشتغل بس على نفس الجهاز اللي اتعمل منه. '
                          'في التطبيق الحقيقي بيفتح مع أي حد.'
                      : 'اللينك ده مش موجود أو انتهى.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          final car = trip.driverLat == null ? null : LatLng(trip.driverLat!, trip.driverLng!);
          final (title, color) = switch (trip.status) {
            RideStatus.searching => ('${trip.riderName} بيدوّر على سواق', null),
            RideStatus.accepted => ('السواق في الطريق لـ ${trip.riderName}', null),
            RideStatus.arrived => ('السواق وصل لـ ${trip.riderName}', null),
            RideStatus.ongoing => ('${trip.riderName} في الطريق لـ ${trip.dropoff.name}', null),
            RideStatus.completed => ('${trip.riderName} وصل بالسلامة ✓', qafGreen),
            RideStatus.cancelled => ('الرحلة اتلغت', Theme.of(context).colorScheme.error),
          };
          return Column(children: [
            Expanded(
              child: CityMap(
                pickup: trip.status.isActive ? trip.pickup : null,
                dropoff: trip.dropoff,
                car: trip.status.isActive ? car : null,
                padding: const EdgeInsets.all(50),
              ),
            ),
            Material(
              elevation: 8,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(title, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: color)),
                    const SizedBox(height: 4),
                    Text('${trip.pickup.name} ← ${trip.dropoff.name}', style: t.bodyMedium),
                    if (trip.driverName.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Row(children: [
                        const CircleAvatar(backgroundColor: qafMidnight, child: Icon(Icons.local_taxi, color: qafLime)),
                        const SizedBox(width: 10),
                        Expanded(child: Text('${trip.driverName} · ${trip.car}')),
                        Text(trip.plate, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                      ]),
                    ],
                    const SizedBox(height: 10),
                    Text('الصفحة دي بتتحدث لوحدها. لو حسيت إن فيه حاجة غلط اتصل بالنجدة 122.',
                        style: t.bodySmall),
                  ]),
                ),
              ),
            ),
          ]);
        },
      ),
    );
  }
}

/// مشاركة الرحلة: بيعمل اللينك ويعرض واتساب ونسخ.
Future<void> shareTrip(BuildContext context, Ride ride) async {
  String token;
  try {
    token = await Repo.instance.shareRide(ride);
  } catch (_) {
    if (context.mounted) showMsg(context, 'معرفناش نعمل اللينك، اتأكد من النت');
    return;
  }
  if (!context.mounted) return;
  final link = trackLink(token);
  final message = 'تابع رحلتي مع مشوار مايو لحد ما أوصل: $link';
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('شارك رحلتك', textAlign: TextAlign.center, style: Theme.of(c).textTheme.titleLarge),
          const SizedBox(height: 6),
          const Text('اللي معاه اللينك هيشوف العربية على الخريطة وحالة الرحلة لحد ما توصل، '
              'من غير ما يشوف رقمك.', textAlign: TextAlign.center),
          const SizedBox(height: 12),
          SelectableText(link, textAlign: TextAlign.center, textDirection: TextDirection.ltr,
              style: const TextStyle(fontSize: 12)),
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF25D366), foregroundColor: Colors.white),
            onPressed: () => launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(message)}'),
                mode: LaunchMode.externalApplication),
            icon: const Icon(Icons.chat),
            label: const Text('ابعته على واتساب'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: link));
              if (c.mounted) showMsg(c, 'اللينك اتنسخ');
            },
            icon: const Icon(Icons.copy),
            label: const Text('انسخ اللينك'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(c);
              Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => TrackScreen(token: token, preview: true)));
            },
            child: const Text('شوف اللي هيظهر لهم'),
          ),
        ]),
      ),
    ),
  );
}
