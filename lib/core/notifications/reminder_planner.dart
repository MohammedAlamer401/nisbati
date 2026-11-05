import 'package:flutter/foundation.dart';

/// أنواع التذكيرات المحلية في «نسبتي».
///
/// لكل نوع مجال معرّفات ثابت ([baseId] + رقم الموعد في السلسلة)، فيُستبدل
/// الإشعار أو يُلغى دائماً بالمعرّف نفسه.
///
/// النصوص عامة عمداً: التطبيق مقفل برمز سري، والإشعار يظهر على شاشة قفل
/// الهاتف، فلا تُعرض فيه مبالغ ولا أسماء عملاء.
enum ReminderKind {
  uncollected(1000, 'خدمات غير محصّلة', 'لديك خدمات لم تُحصَّل مستحقاتها بعد، راجعها في «نسبتي».'),
  backup(2000, 'النسخ الاحتياطي', 'مرّ وقت على آخر نسخة احتياطية، احفظ بياناتك الآن.'),
  daily(3000, 'تذكير يومي', 'هل أنجزت خدمات اليوم؟ سجّلها في «نسبتي» حتى لا تفوتك.');

  const ReminderKind(this.baseId, this.title, this.body);

  final int baseId;
  final String title;
  final String body;

  /// أقصى عدد إشعارات مجدولة من هذا النوع في وقت واحد.
  static const maxPerKind = 20;

  static ReminderKind? fromId(int id) {
    for (final kind in values) {
      if (id >= kind.baseId && id < kind.baseId + maxPerKind) return kind;
    }
    return null;
  }
}

/// تذكير محسوب: نوعه ومعرّفه الثابت ووقته.
@immutable
class PlannedReminder {
  const PlannedReminder({required this.kind, required this.id, required this.at});

  final ReminderKind kind;
  final int id;
  final DateTime at;

  Map<String, Object> toJson() => {'id': id, 'at': at.toIso8601String()};

  static PlannedReminder? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final at = DateTime.tryParse('${json['at']}');
    final kind = id is int ? ReminderKind.fromId(id) : null;
    if (kind == null || at == null) return null;
    return PlannedReminder(kind: kind, id: id as int, at: at);
  }

  @override
  bool operator ==(Object other) => other is PlannedReminder && other.id == id && other.at == at;

  @override
  int get hashCode => Object.hash(id, at);

  @override
  String toString() => 'PlannedReminder($kind #$id @ $at)';
}

/// كل ما تعتمد عليه جدولة التذكيرات؛ تغيّر أي قيمة يعني إعادة الجدولة.
@immutable
class ReminderInputs {
  const ReminderInputs({
    required this.enabled,
    required this.uncollectedDays,
    required this.oldestOutstanding,
    required this.backupDays,
    required this.lastBackupAt,
    required this.firstServiceAt,
    required this.reminderMinutes,
    required this.dailyEnabled,
    required this.dailyMinutes,
    required this.lastServiceAt,
  });

  /// المفتاح العام في الإعدادات.
  final bool enabled;

  /// 0 = إيقاف تذكير غير المحصّل.
  final int uncollectedDays;

  /// تاريخ أقدم خدمة لم يُحصَّل كامل مستحقها، أو `null` إن لم توجد.
  final DateTime? oldestOutstanding;

  /// 0 = إيقاف تذكير النسخ الاحتياطي.
  final int backupDays;
  final DateTime? lastBackupAt;

  /// وقت تسجيل أول خدمة؛ `null` = لا بيانات تستحق النسخ.
  final DateTime? firstServiceAt;

  /// وقت التذكيرات بالدقائق من منتصف الليل.
  final int reminderMinutes;
  final bool dailyEnabled;
  final int dailyMinutes;

  /// وقت تسجيل آخر خدمة: لا تذكير يومي في يوم سُجّلت فيه خدمة.
  final DateTime? lastServiceAt;

  List<Object?> get _props => [
        enabled, uncollectedDays, oldestOutstanding, backupDays, lastBackupAt,
        firstServiceAt, reminderMinutes, dailyEnabled, dailyMinutes, lastServiceAt,
      ];

  @override
  bool operator ==(Object other) => other is ReminderInputs && listEquals(other._props, _props);

  @override
  int get hashCode => Object.hashAll(_props);
}

/// يحسب التذكيرات القادمة خلال [horizon] من [now]، مرتبة بالوقت.
///
/// كل تذكير سلسلة تبدأ من تاريخ ثابت مشتق من البيانات وتتكرر كل N يوماً،
/// فإعادة الحساب في أي لحظة تعطي النتيجة نفسها ما لم تتغير البيانات.
List<PlannedReminder> planReminders(
  ReminderInputs inputs,
  DateTime now, {
  Duration horizon = const Duration(days: 14),
}) {
  if (!inputs.enabled) return const [];
  final until = now.add(horizon);
  final plan = <PlannedReminder>[];

  void series(ReminderKind kind, DateTime anchorDay, int everyDays, int minutes, {bool Function(DateTime)? skip}) {
    var slot = 0;
    var day = _dateOnly(anchorDay);
    // تخطّي المواعيد الفائتة دفعة واحدة بدل المرور عليها يوماً بيوم.
    final today = _dateOnly(now);
    if (day.isBefore(today)) {
      final behind = _daysBetween(day, today);
      day = _addDays(day, (behind ~/ everyDays) * everyDays);
    }
    while (slot < ReminderKind.maxPerKind) {
      final at = _at(day, minutes);
      if (at.isAfter(until)) break;
      if (at.isAfter(now) && !(skip?.call(at) ?? false)) {
        plan.add(PlannedReminder(kind: kind, id: kind.baseId + slot, at: at));
        slot++;
      }
      day = _addDays(day, everyDays);
    }
  }

  final oldest = inputs.oldestOutstanding;
  if (inputs.uncollectedDays > 0 && oldest != null) {
    series(
      ReminderKind.uncollected,
      _addDays(oldest, inputs.uncollectedDays),
      inputs.uncollectedDays,
      inputs.reminderMinutes,
    );
  }

  final backupFrom = inputs.lastBackupAt ?? inputs.firstServiceAt;
  if (inputs.backupDays > 0 && inputs.firstServiceAt != null && backupFrom != null) {
    series(ReminderKind.backup, _addDays(backupFrom, inputs.backupDays), inputs.backupDays, inputs.reminderMinutes);
  }

  if (inputs.dailyEnabled) {
    final last = inputs.lastServiceAt;
    series(
      ReminderKind.daily,
      now,
      1,
      inputs.dailyMinutes,
      skip: (at) => last != null && _dateOnly(last) == _dateOnly(at),
    );
  }

  return plan..sort((a, b) => a.at.compareTo(b.at));
}

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

// الإضافة بالتقويم لا بالساعات، حتى لا يزيح التوقيت الصيفي الموعد.
DateTime _addDays(DateTime d, int days) => DateTime(d.year, d.month, d.day + days);

int _daysBetween(DateTime a, DateTime b) => DateTime.utc(b.year, b.month, b.day)
    .difference(DateTime.utc(a.year, a.month, a.day))
    .inDays;

DateTime _at(DateTime day, int minutes) => DateTime(day.year, day.month, day.day, minutes ~/ 60, minutes % 60);
