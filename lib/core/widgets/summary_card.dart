import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_text_styles.dart';
import 'app_svg_icon.dart';

/// بطاقة ملخص: عنوان صغير، وقيمة واضحة، ووصف اختياري (القسم 11).
class SummaryCard extends StatelessWidget {
  const SummaryCard({
    super.key,
    required this.title,
    required this.value,
    this.subtitle,
    this.icon,
    this.accent = AppColors.primary,
    this.large = false,
  });

  final String title;
  final String value;
  final String? subtitle;
  /// مسار من [AppSvgIcons]، يظهر في شارة دائرية بلون [accent].
  final String? icon;
  final Color accent;
  final bool large;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsetsDirectional.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (icon != null) ...[
                  AppIconBadge(icon!, size: 30, color: accent),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    title,
                    style: AppTextStyles.label.copyWith(color: AppColors.textSecondary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                value,
                style: (large ? AppTextStyles.amountLarge : AppTextStyles.amountMedium)
                    .copyWith(color: large ? AppColors.textPrimary : accent),
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(subtitle!, style: AppTextStyles.caption),
            ],
          ],
        ),
      ),
    );
  }
}

/// شريط تنبيه داخل التطبيق بخلفية ملونة خفيفة، كشريط «غير محصّل حتى الآن».
class NoticeStrip extends StatelessWidget {
  const NoticeStrip({
    super.key,
    required this.icon,
    required this.text,
    this.background = AppColors.warningSoft,
    this.foreground = AppColors.warning,
    this.trailing,
    this.onTap,
  });

  final String icon;
  final String text;
  final Color background;
  final Color foreground;

  /// قيمة بارزة في الطرف (مبلغ مثلاً).
  final String? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              AppSvgIcon(icon, size: 24, color: foreground),
              const SizedBox(width: 10),
              Expanded(child: Text(text, style: AppTextStyles.label.copyWith(color: foreground))),
              if (trailing != null)
                Text(trailing!, style: AppTextStyles.money(AppTextStyles.cardTitle.copyWith(color: foreground))),
              if (onTap != null) Icon(Icons.chevron_left_rounded, color: foreground),
            ],
          ),
        ),
      ),
    );
  }
}
