import 'package:nisbati/core/notifications/notification_service.dart';
import 'package:nisbati/core/notifications/reminder_planner.dart';

/// خدمة إشعارات وهمية في الذاكرة تسجّل ما جُدول وأُلغي (لا قنوات منصة في الاختبارات).
class FakeNotificationService extends NotificationService {
  FakeNotificationService({this.permission = NotificationPermission.granted, this.grantOnRequest = true});

  NotificationPermission permission;

  /// ما يحدث عند طلب الإذن: موافقة أو رفض.
  bool grantOnRequest;
  bool exact = true;
  var permissionRequests = 0;
  var settingsOpened = 0;

  /// الإشعارات المجدولة حالياً حسب المعرّف، مع مسار الشاشة.
  final scheduled = <int, (PlannedReminder, String)>{};
  var cancelAllCalls = 0;

  List<PlannedReminder> get pending => [for (final e in scheduled.values) e.$1]..sort((a, b) => a.at.compareTo(b.at));

  @override
  Future<void> initialize() async {}

  @override
  Future<String?> launchRoute() async => null;

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    if (grantOnRequest) permission = NotificationPermission.granted;
    return grantOnRequest;
  }

  @override
  Future<NotificationPermission> permissionStatus() async => permission;

  @override
  Future<void> openSystemSettings() async => settingsOpened++;

  @override
  bool get supportsExactAlarms => true;

  @override
  Future<bool> canScheduleExact() async => exact;

  @override
  Future<bool> requestExactAlarms() async => exact = true;

  @override
  Future<void> schedule(PlannedReminder reminder, {required String route}) async {
    scheduled.remove(reminder.id);
    if (reminder.at.isAfter(DateTime.now())) scheduled[reminder.id] = (reminder, route);
  }

  @override
  Future<void> cancel(int id) async => scheduled.remove(id);

  @override
  Future<void> cancelAll() async {
    cancelAllCalls++;
    scheduled.clear();
  }
}
