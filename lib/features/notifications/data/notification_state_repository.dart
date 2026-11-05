import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/material.dart' show TimeOfDay, immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/formatting/date_formatter.dart';
import '../../../core/notifications/reminder_planner.dart';
import '../../settings/data/settings_repository.dart';

/// حالة الإشعارات على هذا الجهاز: سجل التذكيرات المجدولة وآخر فتح للشاشة.
@immutable
class NotificationState {
  const NotificationState({this.log = const [], this.seenAt, this.prompted = false});

  /// كل تذكير جُدول: ما مضى وقته منها «وصل»، والباقي «قادم».
  final List<PlannedReminder> log;

  /// آخر فتح لشاشة «الإشعارات» — أساس الشارة.
  final DateTime? seenAt;

  /// هل طُلب إذن الإشعارات من النظام من قبل؟
  final bool prompted;
}

/// يقرأ ويكتب حالة الإشعارات في جدول الإعدادات (مفاتيح خاصة بالجهاز لا تُنسخ احتياطياً).
class NotificationStateRepository {
  NotificationStateRepository(this._db);

  final AppDatabase _db;

  static const _keys = [SettingKeys.notificationLog, SettingKeys.notificationsSeenAt, SettingKeys.notificationsPrompted];

  SettingsRepository get _settings => SettingsRepository(_db);

  Stream<NotificationState> watchState() => (_db.select(_db.appSettings)..where((s) => s.key.isIn(_keys)))
      .watch()
      .map((rows) => _parse({for (final r in rows) r.key: r.value}));

  Future<NotificationState> state() async {
    final rows = await (_db.select(_db.appSettings)..where((s) => s.key.isIn(_keys))).get();
    return _parse({for (final r in rows) r.key: r.value});
  }

  static NotificationState _parse(Map<String, String> map) {
    final log = <PlannedReminder>[];
    try {
      final raw = jsonDecode(map[SettingKeys.notificationLog] ?? '[]');
      if (raw is List) {
        for (final item in raw) {
          final entry = PlannedReminder.fromJson(item);
          if (entry != null) log.add(entry);
        }
      }
    } on FormatException {
      // سجل تالف: يُعاد بناؤه في المزامنة التالية.
    }
    return NotificationState(
      log: log,
      seenAt: DateTime.tryParse(map[SettingKeys.notificationsSeenAt] ?? ''),
      prompted: map[SettingKeys.notificationsPrompted] == 'true',
    );
  }

  Future<void> writeLog(List<PlannedReminder> log) =>
      _settings.write(SettingKeys.notificationLog, jsonEncode([for (final e in log) e.toJson()]));

  Future<void> markSeen(DateTime at) => _settings.write(SettingKeys.notificationsSeenAt, at.toIso8601String());

  Future<void> markPrompted() => _settings.write(SettingKeys.notificationsPrompted, 'true');

  /// عدد الخدمات التي لم يُحصَّل كامل مستحقها ومضى على تاريخها [days] يوماً أو أكثر.
  Stream<int> watchOverdueCount(int days) {
    final cutoff = DateFormatter.toStorage(DateFormatter.today().subtract(Duration(days: days)));
    return _db.customSelect(
      '''
      SELECT COUNT(*) AS n FROM services s
      WHERE s.service_date <= ? AND s.commission_minor >
        COALESCE((SELECT SUM(c.amount_minor) FROM collections c WHERE c.service_id = s.id), 0)
      ''',
      variables: [Variable.withString(cutoff)],
      readsFrom: {_db.services, _db.collections},
    ).watchSingle().map((row) => row.read<int>('n'));
  }

  /// مدخلات الجدولة من البيانات الحالية.
  Future<ReminderInputs> reminderInputs() async {
    final prefs = await _settings.preferences();

    final oldest = await _db.customSelect(
      '''
      SELECT MIN(s.service_date) AS oldest FROM services s
      WHERE s.commission_minor >
        COALESCE((SELECT SUM(c.amount_minor) FROM collections c WHERE c.service_id = s.id), 0)
      ''',
      readsFrom: {_db.services, _db.collections},
    ).getSingle();
    final oldestKey = oldest.read<String?>('oldest');

    final first = _db.services.createdAt.min();
    final last = _db.services.createdAt.max();
    final range = await (_db.selectOnly(_db.services)..addColumns([first, last])).getSingle();

    int minutes(TimeOfDay t) => t.hour * 60 + t.minute;
    return ReminderInputs(
      enabled: prefs.notificationsEnabled,
      uncollectedDays: prefs.uncollectedReminderDays,
      oldestOutstanding: oldestKey == null ? null : DateFormatter.fromStorage(oldestKey),
      backupDays: prefs.backupReminderDays,
      lastBackupAt: prefs.lastBackupAt,
      firstServiceAt: range.read(first),
      reminderMinutes: minutes(prefs.reminderTime),
      dailyEnabled: prefs.dailyReminderEnabled,
      dailyMinutes: minutes(prefs.dailyReminderTime),
      lastServiceAt: range.read(last),
    );
  }
}

final notificationStateRepositoryProvider = Provider<NotificationStateRepository>(
  (ref) => NotificationStateRepository(ref.watch(appDatabaseProvider)),
);
