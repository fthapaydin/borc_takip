import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'reminder_planner.dart';

/// Vade bildirimleri telefonda kurulur; içerik hiçbir dış servise gitmez.
abstract class Notifications {
  Future<bool> requestPermission();
  Future<void> replaceAll(List<PlannedReminder> plan);
  Future<void> cancelAll();
}

class LocalNotifications implements Notifications {
  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _ready;

  static bool get _supported =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> _init() => _ready ??= () async {
    tz_data.initializeTimeZones();
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_notification'),
        iOS: DarwinInitializationSettings(requestAlertPermission: false, requestSoundPermission: false, requestBadgePermission: false),
      ),
    );
  }();

  @override
  Future<bool> requestPermission() async {
    if (!_supported) return false;
    await _init();
    final bool? android = await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
    final bool? ios = await _plugin
        .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
        ?.requestPermissions(alert: true, sound: true);
    return android ?? ios ?? false;
  }

  @override
  Future<void> replaceAll(List<PlannedReminder> plan) async {
    if (!_supported) return;
    await _init();
    await _plugin.cancelAllPendingNotifications();
    for (final (int id, PlannedReminder r) in plan.indexed) {
      await _plugin.zonedSchedule(
        id: id,
        title: r.title,
        body: r.body,
        scheduledDate: tz.TZDateTime.from(r.at, tz.UTC),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'vade',
            'Vade hatırlatmaları',
            channelDescription: 'Vadesi yaklaşan, gelen ve geçen kayıtlar',
            importance: Importance.high,
            priority: Priority.high,
            // Kilit ekranında tutar ve ad görünmez
            visibility: NotificationVisibility.private,
          ),
          iOS: DarwinNotificationDetails(),
        ),
        // Tam dakikasında gelmesi gerekmez; özel alarm izni istenmez
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }

  @override
  Future<void> cancelAll() async {
    if (!_supported) return;
    await _init();
    await _plugin.cancelAll();
  }
}
