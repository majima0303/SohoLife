// ==========================================
// FILE: lib/core/widgets/soho_common_widgets.dart (1/2)
// ==========================================
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/settings/settings_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// 🔒 確定済み年度ロック警告バナー（全業務詳細画面共通）
class SohoLockBanner extends ConsumerWidget {
  final AppThemePalette palette;
  final String message;

  const SohoLockBanner({
    super.key,
    required this.palette,
    required this.message,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fontScale = ref.watch(settingsProvider.select((s) => s.fontScale));
    final typo = SohoTypography(palette: palette, scale: fontScale);
    final bgAlpha = palette.isLight ? 0.14 : 0.22;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: palette.warning.withValues(alpha: bgAlpha),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: palette.warning.withValues(alpha: 0.65),
          width: 1.2,
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.lock_outline_rounded, size: 16, color: palette.warning),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: typo.bodySmall.copyWith(
                color: palette.textPrimary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 📅 単月選択バー（給与・勤怠・経費などの月次切替共通）
class SohoSingleMonthBar extends ConsumerWidget {
  final AppThemePalette palette;
  final int year;
  final int month;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final String? suffixLabel;

  const SohoSingleMonthBar({
    super.key,
    required this.palette,
    required this.year,
    required this.month,
    required this.onPrev,
    required this.onNext,
    this.suffixLabel,
  });
  // ==========================================
  // FILE: lib/core/widgets/soho_common_widgets.dart (2/2)
  // ==========================================
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fontScale = ref.watch(settingsProvider.select((s) => s.fontScale));
    final typo = SohoTypography(palette: palette, scale: fontScale);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            icon: Icon(Icons.chevron_left_rounded, color: palette.textPrimary),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            onPressed: onPrev,
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$year年 ${month.toString().padLeft(2, '0')}月',
                style: typo.titleMedium.copyWith(fontFamily: 'Monospace'),
              ),
              if (suffixLabel != null && suffixLabel!.isNotEmpty) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: palette.primaryContainer,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: palette.primary.withValues(alpha: 0.55),
                    ),
                  ),
                  child: Text(
                    suffixLabel!,
                    style: typo.badge.copyWith(color: palette.primary),
                  ),
                ),
              ],
            ],
          ),
          IconButton(
            icon: Icon(Icons.chevron_right_rounded, color: palette.textPrimary),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            onPressed: onNext,
          ),
        ],
      ),
    );
  }
}

/// 📝 全画面・全シート共通 入力フォーム装飾ヘルパー
InputDecoration sohoInputDecoration(
  AppThemePalette palette,
  SohoTypography typo, {
  String? labelText,
  String? hintText,
  String? prefixText,
  String? suffixText,
  Widget? prefixIcon,
  Widget? suffixIcon,
  bool isDense = true,
  bool readOnly = false,
}) {
  return InputDecoration(
    labelText: labelText,
    labelStyle: typo.bodySmall.copyWith(color: palette.textSecondary),
    hintText: hintText,
    hintStyle: typo.bodySmall.copyWith(
      color: palette.textSecondary.withValues(alpha: 0.65),
    ),
    prefixText: prefixText,
    prefixStyle: typo.bodyMedium.copyWith(
      color: palette.textSecondary,
      fontFamily: 'Monospace',
    ),
    suffixText: suffixText,
    suffixStyle: typo.bodySmall.copyWith(color: palette.textSecondary),
    prefixIcon: prefixIcon,
    suffixIcon: suffixIcon,
    isDense: isDense,
    filled: true,
    fillColor: readOnly
        ? palette.background.withValues(alpha: 0.45)
        : palette.background,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: palette.border),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: palette.border),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: palette.primary, width: 1.4),
    ),
  );
}

/// 🔍 全詳細画面・設定画面共通 キーワード検索バー（クリアボタン標準装備）
class SohoSearchField extends StatelessWidget {
  final AppThemePalette palette;
  final SohoTypography typo;
  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onClear;

  const SohoSearchField({
    super.key,
    required this.palette,
    required this.typo,
    required this.controller,
    this.hintText = 'キーワードで検索...',
    this.onChanged,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        return TextField(
          controller: controller,
          style: typo.bodyMedium,
          onChanged: onChanged,
          decoration: sohoInputDecoration(
            palette,
            typo,
            hintText: hintText,
            prefixIcon: Icon(
              Icons.search_rounded,
              size: 18,
              color: palette.textSecondary,
            ),
            suffixIcon: value.text.isNotEmpty
                ? IconButton(
                    icon: Icon(
                      Icons.close_rounded,
                      size: 16,
                      color: palette.textSecondary,
                    ),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: () {
                      controller.clear();
                      onChanged?.call('');
                      onClear?.call();
                    },
                  )
                : null,
          ),
        );
      },
    );
  }
}

/// 📑 全編集シート共通 モーダルヘッダー（アイコン ＋ タイトル ＋ 補助アクション ＋ 閉じるボタン）
class SohoSheetHeader extends StatelessWidget {
  final AppThemePalette palette;
  final SohoTypography typo;
  final String title;
  final IconData? icon;
  final List<Widget> actions;
  final VoidCallback? onClose;
  final bool showDivider;

  const SohoSheetHeader({
    super.key,
    required this.palette,
    required this.typo,
    required this.title,
    this.icon,
    this.actions = const [],
    this.onClose,
    this.showDivider = true,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            if (icon != null) ...[
              Icon(icon, color: palette.primary, size: 20),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Text(
                title,
                style: typo.titleMedium.copyWith(
                  fontWeight: FontWeight.bold,
                  fontFamily: 'Monospace',
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ...actions,
                IconButton(
                  icon: Icon(Icons.close_rounded, color: palette.textSecondary),
                  onPressed: onClose ?? () => Navigator.pop(context),
                ),
              ],
            ),
          ],
        ),
        if (showDivider) Divider(color: palette.border),
      ],
    );
  }
}
