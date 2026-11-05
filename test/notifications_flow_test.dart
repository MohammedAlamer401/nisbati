import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nisbati/core/notifications/notification_service.dart';
import 'package:nisbati/core/notifications/reminder_planner.dart';
import 'package:nisbati/features/clients/data/clients_repository.dart';
import 'package:nisbati/features/clients/domain/client_models.dart';
import 'package:nisbati/features/notifications/data/notification_state_repository.dart';
import 'package:nisbati/features/notifications/presentation/notifications_screen.dart';

import 'helpers/test_app.dart';
import 'services_flow_test.dart' show seedService, unlock;

Finder get bell => find.byTooltip('الإشعارات');

Finder badgeLabel(String text) => find.descendant(of: find.byType(Badge), matching: find.text(text));

const deniedText = 'الإشعارات غير مسموحة على الهاتف، فلن تصلك التذكيرات';
const disabledText = 'الإشعارات متوقفة من الإعدادات، فلن تصلك التذكيرات';

/// يمرّر الرئيسية حتى يظهر [finder] (القائمة تبني عناصرها عند ظهورها فقط).
Future<void> scrollDashboardTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 150, scrollable: find.byType(Scrollable).first);
  await settle(tester);
}

/// يمرّر الإعدادات حتى يظهر [finder].
Future<void> scrollSettingsTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable).last);
  await settle(tester);
}

void main() {
  appTest('الجرس يحمل شارة ما وصل، وفتح الشاشة يصفّرها ويميّز الجديد', (tester, app) async {
    final now = DateTime.now();
    await NotificationStateRepository(app.db).writeLog([
      PlannedReminder(kind: ReminderKind.backup, id: 2000, at: now.subtract(const Duration(hours: 3))),
      PlannedReminder(kind: ReminderKind.uncollected, id: 1000, at: now.subtract(const Duration(days: 1))),
      // أقدم من 7 أيام: لا يظهر ولا يُعدّ.
      PlannedReminder(kind: ReminderKind.uncollected, id: 1001, at: now.subtract(const Duration(days: 9))),
    ]);
    await seedService(app);
    await unlock(tester, app);

    expect(badgeLabel('2'), findsOneWidget);
    await tapVisible(tester, bell);
    expect(find.byType(NotificationsScreen), findsOneWidget);
    expect(find.text('وصلت خلال آخر 7 أيام'), findsOneWidget);
    expect(find.textContaining('وصل '), findsNWidgets(2));
    // التذكيرات القادمة من الخطة الفعلية (الخدمة غير محصّلة منذ أكثر من أسبوع).
    expect(find.text('القادمة'), findsOneWidget);
    expect(find.textContaining('يصلك'), findsWidgets);

    await tester.tap(find.byType(BackButton));
    await settle(tester);
    expect(find.byType(Badge), findsOneWidget);
    expect(badgeLabel('2'), findsNothing);
  });

  appTest('الإذن المرفوض: شريط في الرئيسية يطلب الإذن، ويختفي بعد السماح', (tester, app) async {
    app.notifications.permission = NotificationPermission.denied;
    await seedService(app);
    await unlock(tester, app);
    expect(app.notifications.scheduled, isEmpty);

    final strip = find.text(deniedText);
    await scrollDashboardTo(tester, strip);
    await tapVisible(tester, strip);
    expect(app.notifications.permissionRequests, 1);
    expect(strip, findsNothing);
    expect(app.notifications.scheduled, isNotEmpty);
  });

  appTest('رفض الإذن مرة أخرى يعرض رسالة فتح إعدادات الهاتف', (tester, app) async {
    app.notifications
      ..permission = NotificationPermission.denied
      ..grantOnRequest = false;
    await seedService(app);
    await unlock(tester, app);

    final strip = find.text(deniedText);
    await scrollDashboardTo(tester, strip);
    await tapVisible(tester, strip);
    expect(find.text('الإشعارات غير مفعّلة'), findsOneWidget);
    await tapVisible(tester, find.text('فتح الإعدادات'));
    expect(app.notifications.settingsOpened, 1);
  });

  appTest('الإعدادات: إيقاف الإشعارات يلغي التذكيرات ويظهر شريطاً في الرئيسية', (tester, app) async {
    await seedService(app);
    await unlock(tester, app);
    expect(app.notifications.scheduled, isNotEmpty);
    final overdue = find.text('خدمة واحدة لم تُحصَّل منذ أكثر من 7 أيام');
    await scrollDashboardTo(tester, overdue);
    expect(overdue, findsOneWidget);

    await tapVisible(tester, find.text('الإعدادات'));
    await scrollSettingsTo(tester, find.text('التنبيه في الدقيقة نفسها'));
    expect(find.text('إذن الإشعارات في الهاتف'), findsOneWidget);
    expect(find.text('مسموح'), findsOneWidget);
    expect(find.text('الخدمات غير المحصّلة'), findsOneWidget);

    await tapVisible(tester, find.text('تفعيل الإشعارات'));
    expect(app.notifications.scheduled, isEmpty);
    expect(find.text('الخدمات غير المحصّلة'), findsNothing);

    await tapVisible(tester, find.text('الرئيسية'));
    final off = find.text(disabledText);
    await scrollDashboardTo(tester, off);
    expect(off, findsOneWidget);
  });

  appTest('الإعدادات: تغيير مهلة غير المحصّل وتفعيل التذكير اليومي يعيدان الجدولة', (tester, app) async {
    await seedService(app);
    await unlock(tester, app);
    await tapVisible(tester, find.text('الإعدادات'));
    await scrollSettingsTo(tester, find.text('الخدمات غير المحصّلة'));

    await tapVisible(tester, find.text('الخدمات غير المحصّلة'));
    await tapVisible(tester, find.text('إيقاف').last);
    expect(app.notifications.pending.where((r) => r.kind == ReminderKind.uncollected), isEmpty);

    await scrollSettingsTo(tester, find.text('تذكير يومي بتسجيل الخدمات'));
    await tapVisible(tester, find.text('تذكير يومي بتسجيل الخدمات'));
    expect(app.notifications.pending.where((r) => r.kind == ReminderKind.daily), isNotEmpty);
    expect(find.text('وقت التذكير اليومي'), findsOneWidget);
  });

  appTest('أول خدمة تُحفظ تطلب إذن الإشعارات مرة واحدة دون رسالة رفض', (tester, app) async {
    app.notifications
      ..permission = NotificationPermission.denied
      ..grantOnRequest = false;
    await ClientsRepository(app.db).create(const ClientInput(name: 'مصنع هابي'));
    await unlock(tester, app);

    await tapVisible(tester, find.text('الخدمات'));
    await tapVisible(tester, find.byType(FloatingActionButton));
    await tapVisible(tester, find.text('اختر العميل').first);
    await tapVisible(tester, find.text('مصنع هابي'));
    await tester.enterText(find.widgetWithText(TextFormField, 'مثال: تركيب 5 نقاط شبكة'), 'تركيب شبكة');
    await tester.enterText(find.byType(TextFormField).at(1), '100');
    await tapVisible(tester, find.text('حفظ الخدمة'));
    await tester.pump(const Duration(seconds: 5));
    await settle(tester);

    // الطلب الهادئ لا يعرض رسالة الرفض، وتُفتح تفاصيل الخدمة كالعادة.
    expect(find.text('الإشعارات غير مفعّلة'), findsNothing);
    expect(find.text('تفاصيل الخدمة'), findsOneWidget);
    expect(app.notifications.permissionRequests, 1);
    // يُسجَّل الطلب، فلا يتكرر مع الخدمات التالية.
    expect((await NotificationStateRepository(app.db).state()).prompted, isTrue);
  });
}
