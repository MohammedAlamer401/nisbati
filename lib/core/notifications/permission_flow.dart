import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/notifications/application/reminders_controller.dart';
import '../../features/notifications/data/notification_state_repository.dart';
import '../widgets/confirm_dialog.dart';
import 'notification_service.dart';

/// يطلب إذن الإشعارات في الوقت المناسب: أول مرة يحتاج فيها المستخدم تذكيراً.
///
/// يعيد `true` إن كانت الإشعارات مسموحة (أو حالتها غير معروفة).
/// [quiet] لا يعرض رسالة الرفض (الطلب التلقائي بعد أول خدمة)؛
/// [force] يعيد طلب الإذن من النظام حتى لو طُلب سابقاً.
Future<bool> ensureNotificationPermission(
  BuildContext context,
  WidgetRef ref, {
  bool force = false,
  bool quiet = false,
}) async {
  final service = ref.read(notificationServiceProvider);
  final repo = ref.read(notificationStateRepositoryProvider);
  final status = await service.permissionStatus();
  if (status != NotificationPermission.denied) return true;

  final prompted = (await repo.state()).prompted;
  if (!prompted || force) {
    await repo.markPrompted();
    final granted = await service.requestPermission();
    // الإذن الجديد يغيّر ما يُجدول وحالة التنبيهات في الواجهة.
    await ref.read(remindersControllerProvider).resyncAll();
    if (granted) return true;
  }
  if (!quiet && context.mounted) await showPermissionDeniedDialog(context, ref);
  return false;
}

/// رسالة توضح أن التذكيرات لن تعمل حتى تفعيل الإشعارات من إعدادات الهاتف.
Future<void> showPermissionDeniedDialog(BuildContext context, WidgetRef ref) async {
  final open = await showConfirmDialog(
    context,
    title: 'الإشعارات غير مفعّلة',
    message: 'لن تصلك تذكيرات التحصيل والنسخ الاحتياطي حتى تسمح لـ«نسبتي» بالإشعارات من إعدادات الهاتف.',
    confirmLabel: 'فتح الإعدادات',
    cancelLabel: 'لاحقاً',
  );
  if (open) await ref.read(notificationServiceProvider).openSystemSettings();
}
