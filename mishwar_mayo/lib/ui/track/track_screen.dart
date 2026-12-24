import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/i18n.dart';
import '../../core/models.dart';
import '../../data/repo.dart';
import '../common/brand.dart';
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
    final txt = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: preview,
        backgroundColor: qafMidnight,
        foregroundColor: Colors.white,
        toolbarHeight: 64,
        flexibleSpace: CustomPaint(painter: CityPatternPainter(rtl: !isEnglish)),
        title: Row(mainAxisSize: MainAxisSize.min, children: [
          const BrandMark(size: 22, showName: false),
          const SizedBox(width: 12),
          Text(t('متابعة رحلة', 'Trip tracking'),
              style: const TextStyle(fontFamily: 'PlexArabic', color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600)),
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
                      ? t('ده لينك من نسخة العرض، وبيشتغل بس على نفس الجهاز اللي اتعمل منه. '
                          'في التطبيق الحقيقي بيفتح مع أي حد.',
                          'This is a demo link and only works on the device that made it. In the real app it opens for anyone.')
                      : t('اللينك ده مش موجود أو انتهى.', 'This link does not exist or has expired.'),
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          final car = trip.driverLat == null ? null : LatLng(trip.driverLat!, trip.driverLng!);
          final (title, color) = switch (trip.status) {
            RideStatus.scheduled || RideStatus.booked => (t('رحلة محجوزة لـ ${trip.riderName}', 'Booked trip for ${trip.riderName}'), null),
            RideStatus.searching => (t('${trip.riderName} بيدوّر على سواق', '${trip.riderName} is looking for a driver'), null),
            RideStatus.accepted => (t('السواق في الطريق لـ ${trip.riderName}', 'The driver is on the way to ${trip.riderName}'), null),
            RideStatus.arrived => (t('السواق وصل لـ ${trip.riderName}', 'The driver has reached ${trip.riderName}'), null),
            RideStatus.ongoing => (t('${trip.riderName} في الطريق لـ ${trip.dropoff.name}', '${trip.riderName} is heading to ${trip.dropoff.name}'), null),
            RideStatus.completed => (t('${trip.riderName} وصل بالسلامة ✓', '${trip.riderName} arrived safely ✓'), qafGreen),
            RideStatus.cancelled => (t('الرحلة اتلغت', 'The trip was cancelled'), Theme.of(context).colorScheme.error),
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
                    Text(title, style: txt.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: color)),
                    const SizedBox(height: 4),
                    Text('${trip.pickup.name} ← ${trip.dropoff.name}', style: txt.bodyMedium),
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
                    Text(t('الصفحة دي بتتحدث لوحدها. لو حسيت إن فيه حاجة غلط اتصل بالنجدة 122.',
                            'This page updates by itself. If something feels wrong, call the police on 122.'),
                        style: txt.bodySmall),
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
    if (context.mounted) showMsg(context, t('معرفناش نعمل اللينك، اتأكد من النت', 'Could not create the link, check your connection'));
    return;
  }
  if (!context.mounted) return;
  final link = trackLink(token);
  final message = t('تابع رحلتي مع مشوار مايو لحد ما أوصل: $link', 'Follow my Mishwar Mayo trip until I arrive: $link');
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(t('شارك رحلتك', 'Share your trip'), textAlign: TextAlign.center, style: Theme.of(c).textTheme.titleLarge),
          const SizedBox(height: 6),
          Text(t('اللي معاه اللينك هيشوف العربية على الخريطة وحالة الرحلة لحد ما توصل، '
              'من غير ما يشوف رقمك.', 'Anyone with the link sees the car on the map and the trip status until you arrive, without seeing your number.'), textAlign: TextAlign.center),
          const SizedBox(height: 12),
          SelectableText(link, textAlign: TextAlign.center, textDirection: TextDirection.ltr,
              style: const TextStyle(fontSize: 12)),
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF25D366), foregroundColor: Colors.white),
            onPressed: () => launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(message)}'),
                mode: LaunchMode.externalApplication),
            icon: const Icon(Icons.chat),
            label: Text(t('ابعته على واتساب', 'Send on WhatsApp')),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: link));
              if (c.mounted) showMsg(c, t('اللينك اتنسخ', 'Link copied'));
            },
            icon: const Icon(Icons.copy),
            label: Text(t('انسخ اللينك', 'Copy link')),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(c);
              Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => TrackScreen(token: token, preview: true)));
            },
            child: Text(t('شوف اللي هيظهر لهم', 'Preview what they will see')),
          ),
        ]),
      ),
    ),
  );
}

/// مشاركة أي نص: واتساب أو نسخ.
Future<void> shareText(BuildContext context, String text) => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(text, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF25D366), foregroundColor: Colors.white),
              onPressed: () => launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(text)}'),
                  mode: LaunchMode.externalApplication),
              icon: const Icon(Icons.chat),
              label: Text(t('ابعته على واتساب', 'Send on WhatsApp')),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: text));
                if (c.mounted) {
                  Navigator.pop(c);
                  showMsg(context, t('اتنسخ', 'Copied'));
                }
              },
              icon: const Icon(Icons.copy),
              label: Text(t('انسخ', 'Copy')),
            ),
          ]),
        ),
      ),
    );
