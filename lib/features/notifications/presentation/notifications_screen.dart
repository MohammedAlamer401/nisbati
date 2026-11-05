import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../core/formatting/date_formatter.dart';
import '../../../core/notifications/permission_flow.dart';
import '../../../core/notifications/reminder_planner.dart';
import '../../../core/widgets/app_svg_icon.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/summary_card.dart';
import '../application/notifications_providers.dart';
import '../application/reminders_controller.dart';

/// شاشة «الإشعارات»: التذكيرات القادمة وما وصل خلال آخر 7 أيام.
///
/// تُفتح من جرس الرئيسية، وفتحها يصفّر الشارة.
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  @override
  void initState() {
    super.initState();
    markNotificationsSeen(ref);
  }

  @override
  Widget build(BuildContext context) {
    final upcoming = ref.watch(upcomingRemindersProvider);
    final recent = ref.watch(recentRemindersProvider);
    final block = ref.watch(remindersBlockProvider);
    final seenAt = ref.watch(previousSeenAtProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('الإشعارات')),
      body: RefreshIndicator(
        onRefresh: () => ref.read(remindersControllerProvider).resyncAll(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            if (block != null) ...[
              RemindersBlockedStrip(block: block),
              const SizedBox(height: 16),
            ],
            if (upcoming == null || recent == null)
              const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
            else if (upcoming.isEmpty && recent.isEmpty)
              EmptyState(
                icon: AppSvgIcons.bell,
                title: 'لا توجد تذكيرات',
                message: 'تظهر هنا تذكيرات الخدمات غير المحصّلة والنسخ الاحتياطي عند جدولتها.',
                actionLabel: 'إعدادات الإشعارات',
                onAction: () => context.go(AppRoutes.settings),
              )
            else ...[
              _SectionTitle('القادمة', count: upcoming.length),
              if (upcoming.isEmpty)
                const _Hint('لا تذكيرات مجدولة حالياً')
              else
                _Group(children: [for (final r in upcoming) _ReminderTile(reminder: r, upcoming: true)]),
              _SectionTitle('وصلت خلال آخر 7 أيام', count: recent.length),
              if (recent.isEmpty)
                const _Hint('لم يصلك أي تذكير مؤخراً')
              else
                _Group(children: [
                  for (final r in recent)
                    _ReminderTile(reminder: r, upcoming: false, unread: seenAt == null || r.at.isAfter(seenAt)),
                ]),
            ],
          ],
        ),
      ),
    );
  }
}

/// شريط «التذكيرات متوقفة» — في الرئيسية وشاشة الإشعارات.
class RemindersBlockedStrip extends ConsumerWidget {
  const RemindersBlockedStrip({super.key, required this.block});

  final RemindersBlock block;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return NoticeStrip(
      icon: Icons.notifications_off_rounded,
      text: block == RemindersBlock.disabled
          ? 'الإشعارات متوقفة من الإعدادات، فلن تصلك التذكيرات'
          : 'الإشعارات غير مسموحة على الهاتف، فلن تصلك التذكيرات',
      onTap: () => block == RemindersBlock.disabled
          ? context.go(AppRoutes.settings)
          : ensureNotificationPermission(context, ref, force: true),
    );
  }
}

/// أيقونة ولون كل نوع تذكير.
(IconData, Color, Color) reminderStyle(ReminderKind kind) => switch (kind) {
      ReminderKind.uncollected => (Icons.pending_actions_rounded, AppColors.warning, AppColors.warningSoft),
      ReminderKind.backup => (Icons.cloud_upload_rounded, AppColors.primary, AppColors.primarySoft),
      ReminderKind.daily => (Icons.edit_note_rounded, AppColors.success, AppColors.successSoft),
    };

class _ReminderTile extends StatelessWidget {
  const _ReminderTile({required this.reminder, required this.upcoming, this.unread = false});

  final PlannedReminder reminder;
  final bool upcoming;
  final bool unread;

  @override
  Widget build(BuildContext context) {
    final (icon, color, soft) = reminderStyle(reminder.kind);
    final when = DateFormatter.dayAndTime(reminder.at);
    return ListTile(
      contentPadding: const EdgeInsetsDirectional.fromSTEB(16, 6, 12, 6),
      leading: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(color: upcoming ? soft : AppColors.neutralSoft, shape: BoxShape.circle),
        child: Icon(icon, color: upcoming ? color : AppColors.textSecondary, size: 22),
      ),
      title: Text(
        reminder.kind.title,
        style: AppTextStyles.cardTitle.copyWith(fontWeight: unread ? FontWeight.w700 : FontWeight.w600),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        upcoming ? 'يصلك $when' : 'وصل $when',
        style: AppTextStyles.money(AppTextStyles.caption),
      ),
      trailing: unread
          ? Container(
              width: 10,
              height: 10,
              decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
            )
          : const Icon(Icons.chevron_left_rounded, color: AppColors.textSecondary),
      onTap: () => context.push(reminderRoute(reminder.kind)),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text, {required this.count});

  final String text;
  final int count;

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyles.label.copyWith(color: AppColors.textSecondary);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(8, 16, 8, 8),
      child: Row(
        children: [
          Expanded(child: Text(text, style: style)),
          if (count > 0) Text('$count', style: AppTextStyles.money(style)),
        ],
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(text, style: AppTextStyles.label.copyWith(color: AppColors.textSecondary)),
        ),
      );
}

class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0) const Divider(indent: 72),
            child,
          ],
        ],
      ),
    );
  }
}
