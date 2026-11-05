import 'package:flutter_test/flutter_test.dart';
import 'package:nisbati/core/notifications/reminder_planner.dart';

ReminderInputs inputs({
  bool enabled = true,
  int uncollectedDays = 7,
  DateTime? oldestOutstanding,
  int backupDays = 0,
  DateTime? lastBackupAt,
  DateTime? firstServiceAt,
  bool dailyEnabled = false,
  DateTime? lastServiceAt,
}) =>
    ReminderInputs(
      enabled: enabled,
      uncollectedDays: uncollectedDays,
      oldestOutstanding: oldestOutstanding,
      backupDays: backupDays,
      lastBackupAt: lastBackupAt,
      firstServiceAt: firstServiceAt,
      reminderMinutes: 10 * 60,
      dailyEnabled: dailyEnabled,
      dailyMinutes: 20 * 60,
      lastServiceAt: lastServiceAt,
    );

void main() {
  final now = DateTime(2026, 11, 5, 12, 0);

  group('تذكير الخدمات غير المحصّلة', () {
    test('يبدأ بعد المهلة من تاريخ أقدم خدمة ثم يتكرر بالمهلة نفسها', () {
      final plan = planReminders(inputs(oldestOutstanding: DateTime(2026, 11, 3)), now);
      expect(plan.map((r) => r.at), [DateTime(2026, 11, 10, 10), DateTime(2026, 11, 17, 10)]);
      expect(plan.map((r) => r.id), [1000, 1001]);
      expect(plan.every((r) => r.kind == ReminderKind.uncollected), isTrue);
    });

    test('المتأخر منذ زمن: الموعد التالي في السلسلة دون مواعيد فائتة', () {
      final plan = planReminders(inputs(oldestOutstanding: DateTime(2026, 9, 1)), now);
      // 1 سبتمبر + 7 = 8 سبتمبر، ثم كل 7 أيام: … 3 نوفمبر، 10 نوفمبر.
      expect(plan.first.at, DateTime(2026, 11, 10, 10));
      expect(plan.every((r) => r.at.isAfter(now)), isTrue);
    });

    test('موعد اليوم لم يحن بعد يبقى في الخطة', () {
      final plan = planReminders(inputs(oldestOutstanding: DateTime(2026, 10, 29)), DateTime(2026, 11, 5, 9));
      expect(plan.first.at, DateTime(2026, 11, 5, 10));
    });

    test('لا تذكير إن لم توجد خدمات غير محصّلة أو كان موقوفاً', () {
      expect(planReminders(inputs(), now), isEmpty);
      expect(planReminders(inputs(uncollectedDays: 0, oldestOutstanding: DateTime(2026, 11, 1)), now), isEmpty);
    });
  });

  group('تذكير النسخ الاحتياطي', () {
    test('بعد المدة من آخر نسخة', () {
      final plan = planReminders(
        inputs(uncollectedDays: 0, backupDays: 7, lastBackupAt: DateTime(2026, 11, 1, 18), firstServiceAt: DateTime(2026, 10, 1)),
        now,
      );
      expect(plan.first, PlannedReminder(kind: ReminderKind.backup, id: 2000, at: DateTime(2026, 11, 8, 10)));
    });

    test('لم تُنشأ نسخة قط: من تاريخ أول خدمة', () {
      final plan = planReminders(
        inputs(uncollectedDays: 0, backupDays: 7, firstServiceAt: DateTime(2026, 11, 4, 15)),
        now,
      );
      expect(plan.first.at, DateTime(2026, 11, 11, 10));
    });

    test('لا تذكير بلا بيانات', () {
      expect(planReminders(inputs(uncollectedDays: 0, backupDays: 7), now), isEmpty);
    });
  });

  group('التذكير اليومي', () {
    test('كل يوم في الوقت المختار خلال الأسبوعين القادمين', () {
      final plan = planReminders(inputs(uncollectedDays: 0, dailyEnabled: true), now);
      expect(plan, hasLength(14));
      expect(plan.first.at, DateTime(2026, 11, 5, 20));
      expect(plan.map((r) => r.id).toSet(), hasLength(14));
    });

    test('يُتخطى اليوم إن سُجّلت فيه خدمة', () {
      final plan = planReminders(
        inputs(uncollectedDays: 0, dailyEnabled: true, lastServiceAt: DateTime(2026, 11, 5, 9)),
        now,
      );
      expect(plan.first.at, DateTime(2026, 11, 6, 20));
    });
  });

  test('المفتاح العام يوقف كل التذكيرات', () {
    final plan = planReminders(
      inputs(enabled: false, oldestOutstanding: DateTime(2026, 10, 1), dailyEnabled: true),
      now,
    );
    expect(plan, isEmpty);
  });

  test('المعرّفات ثابتة: إعادة الحساب تعطي الخطة نفسها، والنوع يُستنتج من المعرّف', () {
    final i = inputs(oldestOutstanding: DateTime(2026, 10, 20), backupDays: 14, firstServiceAt: DateTime(2026, 10, 1), dailyEnabled: true);
    final a = planReminders(i, now);
    final b = planReminders(i, now.add(const Duration(minutes: 30)));
    expect(b, a);
    for (final r in a) {
      expect(ReminderKind.fromId(r.id), r.kind);
      expect(PlannedReminder.fromJson(r.toJson()), r);
    }
    expect(a.map((r) => r.id).toSet(), hasLength(a.length));
  });

  test('نصوص الإشعارات عامة: بلا أرقام أو مبالغ تظهر على شاشة القفل', () {
    for (final kind in ReminderKind.values) {
      expect(RegExp(r'[0-9٠-٩]').hasMatch(kind.title + kind.body), isFalse, reason: kind.name);
    }
  });
}
