import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/notifications/notification_service.dart';
import '../../../core/notifications/reminder_planner.dart';
import '../../settings/data/settings_repository.dart';
import '../data/notification_state_repository.dart';
import 'reminders_controller.dart';

/// مدة سجل «وصلت مؤخراً».
const recentRemindersWindow = Duration(days: 7);

final notificationStateProvider = StreamProvider<NotificationState>(
  (ref) => ref.watch(notificationStateRepositoryProvider).watchState(),
);

bool _enabled(Ref ref) => ref.watch(preferencesProvider).value?.notificationsEnabled ?? true;

/// التذكيرات القادمة، الأقرب أولاً.
final upcomingRemindersProvider = Provider<List<PlannedReminder>?>((ref) {
  ref.watch(remindersRevisionProvider);
  final log = ref.watch(notificationStateProvider).value?.log;
  if (log == null) return null;
  final now = DateTime.now();
  return log.where((e) => e.at.isAfter(now)).toList()..sort((a, b) => a.at.compareTo(b.at));
});

/// التذكيرات التي حان وقتها خلال آخر 7 أيام، الأحدث أولاً.
final recentRemindersProvider = Provider<List<PlannedReminder>?>((ref) {
  ref.watch(remindersRevisionProvider);
  final log = ref.watch(notificationStateProvider).value?.log;
  if (log == null) return null;
  final now = DateTime.now();
  final from = now.subtract(recentRemindersWindow);
  return log.where((e) => !e.at.isAfter(now) && e.at.isAfter(from)).toList()..sort((a, b) => b.at.compareTo(a.at));
});

/// عدد التذكيرات التي وصلت منذ آخر فتح لشاشة «الإشعارات» — شارة الجرس.
final unseenRemindersCountProvider = Provider<int>((ref) {
  if (!_enabled(ref)) return 0;
  final seenAt = ref.watch(notificationStateProvider).value?.seenAt;
  final recent = ref.watch(recentRemindersProvider) ?? const [];
  return recent.where((e) => seenAt == null || e.at.isAfter(seenAt)).length;
});

/// قيمة «آخر فتح» قبل الفتح الحالي (في الذاكرة فقط)، لتمييز الجديد بنقطة زرقاء.
class PreviousSeenAt extends Notifier<DateTime?> {
  @override
  DateTime? build() => null;

  void set(DateTime? value) => state = value;
}

final previousSeenAtProvider = NotifierProvider<PreviousSeenAt, DateTime?>(PreviousSeenAt.new);

/// يصفّر الشارة عند فتح الشاشة، ويحفظ القيمة السابقة لتمييز الجديد.
Future<void> markNotificationsSeen(WidgetRef ref) async {
  final repo = ref.read(notificationStateRepositoryProvider);
  final current = (await repo.state()).seenAt;
  ref.read(previousSeenAtProvider.notifier).set(current);
  await repo.markSeen(DateTime.now());
}

/// حالة إذن الإشعارات من النظام؛ تُحدَّث بعد كل مزامنة (ومنها العودة إلى التطبيق).
final notificationPermissionProvider = FutureProvider<NotificationPermission>((ref) {
  ref.watch(remindersRevisionProvider);
  return ref.watch(notificationServiceProvider).permissionStatus();
});

/// هل التنبيهات بالدقيقة مسموحة (Android)؟
final exactAlarmsProvider = FutureProvider<bool>((ref) {
  ref.watch(remindersRevisionProvider);
  return ref.watch(notificationServiceProvider).canScheduleExact();
});

/// سبب توقف التذكيرات، أو `null` إن كانت تعمل.
enum RemindersBlock { disabled, denied }

final remindersBlockProvider = Provider<RemindersBlock?>((ref) {
  if (!_enabled(ref)) return RemindersBlock.disabled;
  final permission = ref.watch(notificationPermissionProvider).value;
  return permission == NotificationPermission.denied ? RemindersBlock.denied : null;
});

/// الخدمات المتأخرة التحصيل حسب مهلة التذكير، لشريط الرئيسية (0 إن كان التذكير موقوفاً).
final overdueServicesCountProvider = StreamProvider.autoDispose<int>((ref) {
  final days = ref.watch(preferencesProvider.select((p) => p.value?.uncollectedReminderDays ?? 0));
  if (days <= 0) return Stream.value(0);
  return ref.watch(notificationStateRepositoryProvider).watchOverdueCount(days);
});
