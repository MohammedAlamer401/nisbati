/// تنسيق التواريخ — ميلادي فقط بأرقام غربية (القسمان 4 و12.3 في الوثيقة).
///
/// التواريخ تُخزَّن «تاريخاً فقط» بصيغة `YYYY-MM-DD` دون وقت أو منطقة زمنية.
abstract final class DateFormatter {
  static const months = [
    'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
    'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
  ];

  static String _two(int n) => n.toString().padLeft(2, '0');

  /// `25/10/2026` للقوائم.
  static String short(DateTime date) => '${_two(date.day)}/${_two(date.month)}/${date.year}';

  /// `25 أكتوبر 2026` للتفاصيل والتقارير.
  static String long(DateTime date) => '${date.day} ${months[date.month - 1]} ${date.year}';

  /// `أكتوبر 2026` لعناوين الأشهر.
  static String monthYear(DateTime date) => '${months[date.month - 1]} ${date.year}';

  /// `2026-10-25` للتخزين.
  static String toStorage(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${_two(date.month)}-${_two(date.day)}';

  /// يقرأ `YYYY-MM-DD` ويعيد تاريخاً محلياً بلا وقت.
  static DateTime fromStorage(String value) {
    final parts = value.split('-');
    if (parts.length != 3) throw FormatException('صيغة تاريخ غير صالحة', value);
    return DateTime(int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2]));
  }

  /// تاريخ اليوم بلا وقت.
  static DateTime today() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  static const weekdays = ['الإثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];

  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  /// «اليوم» أو «غداً» أو «أمس» أو `الإثنين 9 نوفمبر` (مع السنة إن اختلفت).
  static String relativeDay(DateTime d) {
    final diff = DateTime.utc(d.year, d.month, d.day).difference(_utcDay(today())).inDays;
    if (diff == 0) return 'اليوم';
    if (diff == 1) return 'غداً';
    if (diff == -1) return 'أمس';
    final sameYear = d.year == DateTime.now().year;
    return '${weekdays[d.weekday - 1]} ${d.day} ${months[d.month - 1]}${sameYear ? '' : ' ${d.year}'}';
  }

  static DateTime _utcDay(DateTime d) => DateTime.utc(d.year, d.month, d.day);

  /// `10:30 ص` بنظام 12 ساعة.
  static String time(DateTime d) {
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    return '$h:${_two(d.minute)} ${d.hour < 12 ? 'ص' : 'م'}';
  }

  /// «اليوم 10:00 ص».
  static String dayAndTime(DateTime d) => '${relativeDay(d)} ${time(d)}';
}
