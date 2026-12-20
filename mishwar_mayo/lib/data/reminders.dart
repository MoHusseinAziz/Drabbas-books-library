import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../core/i18n.dart';
import '../core/models.dart';

/// تذكير بالحجوزات: إشعار على الموبايل قبل الميعاد بنص ساعة، حتى لو
/// التطبيق مقفول. مابيحتاجش سيرفر لأنه بيتجدول على الموبايل نفسه.
class Reminders {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static final Set<String> _scheduled = {};

  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<bool> _init() async {
    if (!supported) return false;
    if (_ready) return true;
    try {
      tzdata.initializeTimeZones();
      await _plugin.initialize(
        settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
      );
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      _ready = true;
    } catch (_) {
      return false;
    }
    return true;
  }

  static int _id(String rideId) => rideId.hashCode & 0x7fffffff;

  /// يخلي التذكيرات المتجدولة مطابقة لقايمة الحجوزات (يضيف الجديد ويلغي اللي اتشال).
  static Future<void> sync(List<Ride> bookings, {required bool asDriver}) async {
    if (!await _init()) return;
    final ids = bookings.map((r) => r.id).toSet();
    for (final old in _scheduled.difference(ids).toList()) {
      await _plugin.cancel(id: _id(old));
      _scheduled.remove(old);
    }
    for (final r in bookings) {
      final at = r.scheduledAt?.subtract(const Duration(minutes: 30));
      if (at == null || at.isBefore(DateTime.now())) continue;
      try {
        await _plugin.zonedSchedule(
          id: _id(r.id),
          scheduledDate: tz.TZDateTime.from(at.toUtc(), tz.UTC),
          notificationDetails: NotificationDetails(
            android: AndroidNotificationDetails(
              'bookings',
              t('مواعيد الحجز', 'Booked trips'),
              importance: Importance.high,
              priority: Priority.high,
            ),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: asDriver
              ? t('عندك مشوار محجوز كمان نص ساعة', 'You have a booked trip in 30 minutes')
              : t('مشوارك المحجوز كمان نص ساعة', 'Your booked trip is in 30 minutes'),
          body: '${r.pickup.name} ← ${r.dropoff.name}',
        );
        _scheduled.add(r.id);
      } catch (_) {
        // لو الموبايل رفض الإشعارات، الحجز نفسه شغال عادي.
      }
    }
  }
}
