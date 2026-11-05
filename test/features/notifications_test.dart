import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nisbati/app/router.dart';
import 'package:nisbati/core/database/app_database.dart';
import 'package:nisbati/core/formatting/date_formatter.dart';
import 'package:nisbati/core/money/money.dart';
import 'package:nisbati/core/notifications/notification_service.dart';
import 'package:nisbati/core/notifications/reminder_planner.dart';
import 'package:nisbati/features/backup/data/backup_service.dart';
import 'package:nisbati/features/clients/data/clients_repository.dart';
import 'package:nisbati/features/clients/domain/client_models.dart';
import 'package:nisbati/features/collections/data/collections_repository.dart';
import 'package:nisbati/features/collections/domain/collection_models.dart';
import 'package:nisbati/features/notifications/application/reminders_controller.dart';
import 'package:nisbati/features/notifications/data/notification_state_repository.dart';
import 'package:nisbati/features/profile/data/profile_repository.dart';
import 'package:nisbati/features/services/data/services_repository.dart';
import 'package:nisbati/features/services/domain/service_models.dart';
import 'package:nisbati/features/settings/data/settings_repository.dart';

import '../helpers/fakes.dart';

/// انتظار قصير حتى تصل تحديثات الجداول إلى المتحكم وتنتهي المزامنة.
Future<void> idle() => Future<void>.delayed(const Duration(milliseconds: 60));

void main() {
  late AppDatabase db;
  late FakeNotificationService notifications;
  late ProviderContainer container;
  late RemindersController controller;
  late int clientId;

  setUp(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = AppDatabase(NativeDatabase.memory());
    notifications = FakeNotificationService();
    container = ProviderContainer(overrides: [
      appDatabaseProvider.overrideWithValue(db),
      notificationServiceProvider.overrideWithValue(notifications),
    ]);
    controller = container.read(remindersControllerProvider);
    clientId = await ClientsRepository(db).create(const ClientInput(name: 'مصنع هابي'));
  });

  tearDown(() async {
    // تنتهي أي مزامنة أطلقها آخر تعديل قبل إغلاق القاعدة.
    await idle();
    container.dispose();
    await db.close();
  });

  Future<int> addService(DateTime date, {String value = '1000'}) => ServicesRepository(db).create(ServiceInput(
        clientId: clientId,
        serviceTypeId: 1,
        title: 'تركيب شبكة',
        serviceDate: date,
        value: Money.tryParse(value)!,
        percent: Percent.tryParse('20')!,
      ));

  List<ReminderKind> kinds() => notifications.pending.map((r) => r.kind).toSet().toList();

  test('خدمة غير محصّلة تُجدول تذكيرها بمعرّفات ثابتة ومسار غير المحصّل', () async {
    await addService(DateFormatter.today().subtract(const Duration(days: 10)));
    await controller.start();

    final uncollected = notifications.scheduled.values.where((e) => e.$1.kind == ReminderKind.uncollected).toList();
    expect(uncollected, isNotEmpty);
    expect(uncollected.map((e) => e.$1.id), everyElement(inInclusiveRange(1000, 1019)));
    expect(uncollected.map((e) => e.$2).toSet(), {AppRoutes.outstandingServices});
    // تذكير النسخ الاحتياطي (أسبوع افتراضياً) لأن لدينا بيانات ولم تُنشأ نسخة.
    expect(kinds(), containsAll([ReminderKind.uncollected, ReminderKind.backup]));
  });

  test('التحصيل الكامل يلغي تذكير غير المحصّل تلقائياً', () async {
    final id = await addService(DateFormatter.today().subtract(const Duration(days: 10)));
    await controller.start();
    expect(kinds(), contains(ReminderKind.uncollected));

    await CollectionsRepository(db).create(CollectionInput(
      serviceId: id,
      amount: Money.tryParse('200')!,
      date: DateFormatter.today(),
      method: PaymentMethod.cash,
    ));
    await idle();
    expect(kinds(), isNot(contains(ReminderKind.uncollected)));
  });

  test('النسخ الاحتياطي ينقل موعد تذكيره، وتعطيل الإشعارات يلغي الكل', () async {
    await addService(DateFormatter.today());
    await controller.start();
    final before = notifications.pending.where((r) => r.kind == ReminderKind.backup).first.at;

    final backup = BackupService(db, ProfileRepository(db), clock: () => DateTime.now().add(const Duration(days: 3)));
    await backup.markBackedUp();
    await idle();
    final after = notifications.pending.where((r) => r.kind == ReminderKind.backup).first.at;
    expect(after.isAfter(before), isTrue);

    await SettingsRepository(db).setNotificationsEnabled(false);
    await idle();
    expect(notifications.scheduled, isEmpty);
    expect((await NotificationStateRepository(db).state()).log.where((e) => e.at.isAfter(DateTime.now())), isEmpty);
  });

  test('الإذن المرفوض: لا جدولة، ثم تعود عند السماح', () async {
    notifications.permission = NotificationPermission.denied;
    await addService(DateFormatter.today().subtract(const Duration(days: 10)));
    await controller.start();
    expect(notifications.scheduled, isEmpty);

    notifications.permission = NotificationPermission.granted;
    await controller.onResumed();
    expect(notifications.scheduled, isNotEmpty);
  });

  test('السجل: ما مضى يبقى «وصل»، والقادم يُستبدل بالخطة الجديدة', () async {
    final repo = NotificationStateRepository(db);
    final past = PlannedReminder(
      kind: ReminderKind.backup,
      id: 2000,
      at: DateTime.now().subtract(const Duration(hours: 2)),
    );
    final stale = PlannedReminder(
      kind: ReminderKind.daily,
      id: 3000,
      at: DateTime.now().add(const Duration(hours: 2)),
    );
    final old = PlannedReminder(
      kind: ReminderKind.backup,
      id: 2001,
      at: DateTime.now().subtract(const Duration(days: 40)),
    );
    await repo.writeLog([old, past, stale]);
    await addService(DateFormatter.today().subtract(const Duration(days: 10)));
    await controller.start();

    final log = (await repo.state()).log;
    expect(log, contains(past));
    expect(log, isNot(contains(stale)), reason: 'التذكير اليومي غير مفعّل');
    expect(log, isNot(contains(old)), reason: 'أقدم من مدة الاحتفاظ');
    expect(log.where((e) => e.at.isAfter(DateTime.now())).toSet(), notifications.pending.toSet());
  });

  test('عدد الخدمات المتأخرة التحصيل حسب المهلة', () async {
    await addService(DateFormatter.today().subtract(const Duration(days: 10)));
    await addService(DateFormatter.today().subtract(const Duration(days: 2)));
    await addService(DateFormatter.today().subtract(const Duration(days: 30)), value: '0');
    final repo = NotificationStateRepository(db);
    expect(await repo.watchOverdueCount(7).first, 1);
    expect(await repo.watchOverdueCount(1).first, 2);
  });

  test('حالة الإشعارات الخاصة بالجهاز لا تُنقل مع النسخة الاحتياطية', () async {
    final repo = NotificationStateRepository(db);
    await repo.markSeen(DateTime(2026, 11, 1));
    await repo.markPrompted();
    await SettingsRepository(db).setUncollectedReminderDays(14);
    final docs = await Directory.systemTemp.createTemp('nisbati_notif');
    addTearDown(() => docs.delete(recursive: true));
    final backup = BackupService(
      db,
      ProfileRepository(db, documentsDirectory: () async => docs),
      documentsDirectory: () async => docs,
    );
    final bytes = await backup.create();

    await repo.markSeen(DateTime(2026, 11, 4));
    await backup.restore(bytes);
    final state = await repo.state();
    expect(state.seenAt, DateTime(2026, 11, 4), reason: 'تبقى قيمة هذا الجهاز');
    expect(state.prompted, isTrue);
    expect((await SettingsRepository(db).preferences()).uncollectedReminderDays, 14);
  });
}
