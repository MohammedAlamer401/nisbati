import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'reminder_planner.dart';

/// حالة إذن الإشعارات من النظام.
enum NotificationPermission { granted, denied, unknown }

/// الإشعارات المحلية المجدولة — دون أي خادم أو اتصال بالإنترنت.
///
/// معرّف الإشعار ثابت لكل تذكير ([PlannedReminder.id])، فيُستبدل أو يُلغى دائماً.
class NotificationService {
  NotificationService([FlutterLocalNotificationsPlugin? plugin])
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  var _initialized = false;

  /// يُستدعى عند الضغط على إشعار والتطبيق يعمل، بمسار الشاشة المطلوبة.
  void Function(String route)? onOpenRoute;

  static const _channelId = 'nisbati_reminders';
  static const _channelName = 'تذكيرات نسبتي';
  static const _channelDescription = 'تذكير بالخدمات غير المحصّلة والنسخ الاحتياطي';

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  IOSFlutterLocalNotificationsPlugin? get _ios =>
      _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();

  bool get _supported =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> initialize() async {
    if (_initialized || !_supported) return;
    tz_data.initializeTimeZones();
    try {
      final local = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(local.identifier));
    } catch (_) {
      // منطقة غير معروفة لقاعدة timezone: نستخدم فرق التوقيت الحالي للجهاز.
      tz.setLocalLocation(_fixedOffsetLocation());
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@drawable/ic_notification'),
        // الإذن يُطلب لاحقاً عند الحاجة وليس عند الفتح الأول.
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (response) {
        final route = response.payload;
        if (route != null && route.startsWith('/')) onOpenRoute?.call(route);
      },
    );
    _initialized = true;
  }

  tz.Location _fixedOffsetLocation() {
    final offset = DateTime.now().timeZoneOffset;
    return tz.Location('Local', [tz.minTime], [0], [
      tz.TimeZone(offset, isDst: false, abbreviation: 'LOCAL'),
    ]);
  }

  /// مسار الشاشة إن فُتح التطبيق بالضغط على إشعار.
  Future<String?> launchRoute() async {
    if (!_supported) return null;
    await initialize();
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details?.didNotificationLaunchApp != true) return null;
    final route = details!.notificationResponse?.payload;
    return route != null && route.startsWith('/') ? route : null;
  }

  /// يطلب الإذن من المستخدم. يعيد `true` إن أصبح مسموحاً.
  Future<bool> requestPermission() async {
    if (!_supported) return false;
    await initialize();
    if (defaultTargetPlatform == TargetPlatform.android) {
      return await _android?.requestNotificationsPermission() ?? false;
    }
    return await _ios?.requestPermissions(alert: true, badge: true, sound: true) ?? false;
  }

  Future<NotificationPermission> permissionStatus() async {
    if (!_supported) return NotificationPermission.unknown;
    await initialize();
    final bool? enabled;
    if (defaultTargetPlatform == TargetPlatform.android) {
      enabled = await _android?.areNotificationsEnabled();
    } else {
      enabled = (await _ios?.checkPermissions())?.isEnabled;
    }
    return switch (enabled) {
      true => NotificationPermission.granted,
      false => NotificationPermission.denied,
      null => NotificationPermission.unknown,
    };
  }

  Future<void> openSystemSettings() async {
    if (!_supported) return;
    if (defaultTargetPlatform == TargetPlatform.android) {
      await _android?.openAppNotificationSettings();
    } else {
      await _ios?.openAppNotificationSettings();
    }
  }

  /// هل التنبيهات بالدقيقة متاحة؟ (Android فقط؛ iOS دقيق دائماً).
  bool get supportsExactAlarms => _supported && defaultTargetPlatform == TargetPlatform.android;

  /// هل يسمح النظام بالتنبيهات الدقيقة (Android فقط)؟
  Future<bool> canScheduleExact() async {
    if (!supportsExactAlarms) return true;
    return await _android?.canScheduleExactNotifications() ?? false;
  }

  /// يفتح شاشة النظام لمنح «المنبهات والتذكيرات» (Android 12+).
  Future<bool> requestExactAlarms() async {
    if (!supportsExactAlarms) return true;
    return await _android?.requestExactAlarmsPermission() ?? false;
  }

  /// يجدول [reminder] ويستبدل أي إشعار سابق بالمعرّف نفسه.
  Future<void> schedule(PlannedReminder reminder, {required String route}) async {
    if (!_supported) return;
    await initialize();
    await _plugin.cancel(id: reminder.id);
    if (!reminder.at.isAfter(DateTime.now())) return;

    final exact = await canScheduleExact();
    await _plugin.zonedSchedule(
      id: reminder.id,
      scheduledDate: tz.TZDateTime.from(reminder.at, tz.local),
      title: reminder.kind.title,
      body: reminder.kind.body,
      payload: route,
      androidScheduleMode: exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDescription,
          importance: Importance.high,
          priority: Priority.high,
          category: AndroidNotificationCategory.reminder,
          color: Color(0xFF2457C5),
        ),
        iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true, presentBanner: true),
      ),
    );
  }

  Future<void> cancel(int id) async {
    if (!_supported) return;
    await initialize();
    await _plugin.cancel(id: id);
  }

  Future<void> cancelAll() async {
    if (!_supported) return;
    await initialize();
    await _plugin.cancelAllPendingNotifications();
  }
}

final notificationServiceProvider = Provider<NotificationService>((ref) => NotificationService());
