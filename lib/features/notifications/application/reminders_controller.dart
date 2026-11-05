import 'dart:async';

import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router.dart';
import '../../../core/database/app_database.dart';
import '../../../core/notifications/notification_service.dart';
import '../../../core/notifications/reminder_planner.dart';
import '../data/notification_state_repository.dart';

/// مدة الاحتفاظ بسجل التذكيرات التي وصلت.
const _logRetention = Duration(days: 30);

/// الشاشة التي يفتحها كل نوع تذكير.
String reminderRoute(ReminderKind kind) => switch (kind) {
      ReminderKind.uncollected => AppRoutes.outstandingServices,
      ReminderKind.backup => AppRoutes.backup,
      ReminderKind.daily => AppRoutes.newService(),
    };

/// يزيد بعد كل مزامنة، فتُعاد قراءة ما يعتمد على «الآن» وإذن النظام.
class RemindersRevision extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final remindersRevisionProvider = NotifierProvider<RemindersRevision, int>(RemindersRevision.new);

/// يبقي الإشعارات المجدولة مطابقة للبيانات.
///
/// تُعاد المزامنة عند كل تشغيل وعودة إلى التطبيق، وعند تغيّر أي بيانات تؤثر
/// في التذكيرات (الخدمات، التحصيلات، الإعدادات، النسخ الاحتياطي).
class RemindersController {
  RemindersController(this._ref);

  final Ref _ref;
  StreamSubscription<void>? _changes;
  ReminderInputs? _lastInputs;
  List<PlannedReminder>? _scheduled;
  Future<void>? _running;
  var _again = false;

  NotificationService get _service => _ref.read(notificationServiceProvider);
  NotificationStateRepository get _repo => _ref.read(notificationStateRepositoryProvider);

  bool get started => _changes != null;

  var _disposed = false;

  void dispose() {
    _disposed = true;
    _changes?.cancel();
  }

  /// يبدأ متابعة تغيّر البيانات ويزامن أول مرة.
  Future<void> start() async {
    if (started) return;
    final db = _ref.read(appDatabaseProvider);
    _changes = db
        .tableUpdates(TableUpdateQuery.onAllTables([db.services, db.collections, db.appSettings]))
        .listen((_) => _onDataChanged());
    await resyncAll();
  }

  /// عند العودة إلى التطبيق: قد يتغير إذن النظام أو يحين تذكير.
  Future<void> onResumed() async {
    if (!started) return;
    try {
      await resyncAll();
    } catch (_) {
      // تعذّر المزامنة لا يوقف التطبيق؛ تُعاد في المرة القادمة.
    }
  }

  Future<void> _onDataChanged() async {
    if (_disposed) return;
    if (_running != null) {
      _again = true;
      return;
    }
    try {
      // كتابة سجل التذكيرات نفسها تغيّر جدول الإعدادات؛ لا نعيد الجدولة إلا إن تغيرت المدخلات.
      if (await _repo.reminderInputs() != _lastInputs) await resyncAll();
    } catch (_) {
      // كما في onResumed.
    }
  }

  /// يلغي كل التذكيرات ويعيد جدولتها من البيانات الحالية.
  Future<void> resyncAll() async {
    if (_running != null) {
      _again = true;
      return _running;
    }
    final run = _run();
    _running = run;
    try {
      await run;
    } finally {
      _running = null;
    }
  }

  Future<void> _run() async {
    do {
      _again = false;
      await _resyncOnce();
    } while (_again && !_disposed);
  }

  Future<void> _resyncOnce() async {
    final now = DateTime.now();
    final inputs = await _repo.reminderInputs();
    final permission = await _service.permissionStatus();
    final plan = permission == NotificationPermission.denied ? const <PlannedReminder>[] : planReminders(inputs, now);

    if (!listEquals(plan, _scheduled)) {
      await _service.cancelAll();
      for (final reminder in plan) {
        await _service.schedule(reminder, route: reminderRoute(reminder.kind));
      }
      _scheduled = plan;
    }

    // ما مضى وقته يبقى في السجل («وصل»)، والقادم يُستبدل بالخطة الجديدة.
    final log = (await _repo.state()).log;
    final next = [
      for (final e in log)
        if (!e.at.isAfter(now) && now.difference(e.at) < _logRetention) e,
      ...plan,
    ];
    if (!listEquals(next, log)) await _repo.writeLog(next);

    _lastInputs = inputs;
    if (!_disposed) _ref.read(remindersRevisionProvider.notifier).bump();
  }
}

final remindersControllerProvider = Provider<RemindersController>((ref) {
  final controller = RemindersController(ref);
  ref.onDispose(controller.dispose);
  return controller;
});
