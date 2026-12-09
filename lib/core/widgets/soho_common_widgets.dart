import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme/app_colors.dart';
import '../utils/currency_formatter.dart';
import 'fiscal_period_selector.dart';

import '../../features/settings/settings_provider.dart';
import '../../features/settings/tenant_member_model.dart';
import 'soho_common_widgets.dart';

/// 🪟 1. 共通すりガラス・ボトムシート枠 (`SohoGlassBottomSheet`)
///
/// 経費・売上・給与・会計の入力／選択モーダルで共通利用する iOS HIG 準拠のすりガラス容器。
/// - 角丸24pt ＋ BackdropFilter すりガラス効果
/// - ドラッグハンドル ＋ ヘッダー（タイトル＆閉じるボタン） ＋ キーボード回避パディング
class SohoGlassBottomSheet extends StatelessWidget {
  final AppThemePalette palette;
  final String title;
  final Widget? trailingAction;
  final Widget child;
  final Widget? bottomBar;

  const SohoGlassBottomSheet({
    super.key,
    required this.palette,
    required this.title,
    this.trailingAction,
    required this.child,
    this.bottomBar,
  });

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final maxHeight = MediaQuery.of(context).size.height * 0.90;

    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight),
      margin: EdgeInsets.only(bottom: bottomInset),
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: palette.border, width: 1.0),
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            color: palette.card.withOpacity(0.88),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // ドラッグハンドル
                const SizedBox(height: 10),
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.textSecondary.withOpacity(0.4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                // ヘッダーバー
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ),
                      if (trailingAction != null) ...[
                        trailingAction!,
                        const SizedBox(width: 4),
                      ],
                      IconButton(
                        icon: Icon(
                          Icons.close_rounded,
                          color: palette.textSecondary,
                        ),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: palette.border),
                // スクロール可能なメインコンテンツ
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: child,
                  ),
                ),
                // 下部固定アクションバー（任意）
                if (bottomBar != null) ...[
                  Divider(height: 1, color: palette.border),
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                      child: bottomBar!,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 🃏 2. 共通 Inset Grouped カード枠 (`SohoGroupedCard`)
class SohoGroupedCard extends StatelessWidget {
  final AppThemePalette palette;
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;
  final double borderWidth;

  const SohoGroupedCard({
    super.key,
    required this.palette,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.borderColor,
    this.borderWidth = 1.0,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: borderColor ?? palette.border,
          width: borderWidth,
        ),
      ),
      child: child,
    );
  }
}

/// 🏷️ 3. 共通セクション見出し (`SohoSectionHeader`)
class SohoSectionHeader extends StatelessWidget {
  final AppThemePalette palette;
  final String title;
  final Widget? trailing;

  const SohoSectionHeader({
    super.key,
    required this.palette,
    required this.title,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, right: 4, bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: TextStyle(
              color: palette.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.2,
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// 💴 4. 等幅（Monospace）金額・数値明細行 (`SohoKeyValueRow`)
class SohoKeyValueRow extends StatelessWidget {
  final AppThemePalette palette;
  final String label;
  final num amount;
  final String currencyCode;
  final bool showPlusSign;
  final bool isEmphasized;
  final Color? valueColor;

  const SohoKeyValueRow({
    super.key,
    required this.palette,
    required this.label,
    required this.amount,
    this.currencyCode = 'JPY',
    this.showPlusSign = false,
    this.isEmphasized = false,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final formatted = CurrencyFormatter.format(
      amount,
      currencyCode: currencyCode,
      showPlusSign: showPlusSign,
    );
    final effectiveColor =
        valueColor ??
        (showPlusSign && amount > 0
            ? AppColors.successGreen
            : (amount < 0 ? AppColors.errorRed : palette.textPrimary));

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: isEmphasized
                    ? palette.textPrimary
                    : palette.textSecondary,
                fontSize: isEmphasized ? 14 : 13,
                fontWeight: isEmphasized ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
          Text(
            formatted,
            style: TextStyle(
              color: effectiveColor,
              fontSize: isEmphasized ? 16 : 14,
              fontWeight: isEmphasized ? FontWeight.bold : FontWeight.w600,
              fontFamily: 'Monospace',
            ),
          ),
        ],
      ),
    );
  }
}

/// 🔖 5. 共通ステータスバッジピル (`SohoStatusBadge`)
class SohoStatusBadge extends StatelessWidget {
  final String label;
  final Color color;

  const SohoStatusBadge({super.key, required this.label, required this.color});

  /// 完了・承認済・支払完了・入金完了用 (成功グリーン)
  factory SohoStatusBadge.success(String label) =>
      SohoStatusBadge(label: label, color: AppColors.successGreen);

  /// 警告・予約済・請求済・承認待ち用 (フライトオレンジ)
  factory SohoStatusBadge.warning(String label) =>
      SohoStatusBadge(label: label, color: AppColors.flightOrange);

  /// エラー・差し戻し・取消用 (レッド)
  factory SohoStatusBadge.danger(String label) =>
      SohoStatusBadge(label: label, color: AppColors.errorRed);

  /// 計画・下書き・通常用 (スレートグレー)
  factory SohoStatusBadge.neutral(String label, AppThemePalette palette) =>
      SohoStatusBadge(label: label, color: palette.textSecondary);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.55), width: 1.0),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

/// 🔒 6. 過年度ロック・編集制限警告バナー (`SohoLockBanner`)
class SohoLockBanner extends StatelessWidget {
  final String message;
  final Color color;

  const SohoLockBanner({
    super.key,
    required this.message,
    this.color = AppColors.flightOrange,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withOpacity(0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.5), width: 1.0),
      ),
      child: Row(
        children: [
          Icon(Icons.lock_outline_rounded, color: color, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 🗓️ 7. 単月選択 ＋ 12ヶ月均等フィット切替バー (`SohoSingleMonthBar`)
///
/// 売上画面 (`FiscalPeriodSelector`) と同一の画面幅連動レイアウト（Row + Expanded）を採用し、
/// 画面幅を変更しても12ヶ月すべてが常に画面内に収まって均等伸縮する（単月選択専用）。
/// 各月チップにステータスドット（緑＝完了 / オレンジ＝予約 / グレー＝計画など）を表示可能。
class SohoSingleMonthBar extends StatelessWidget {
  final AppThemePalette palette;
  final int fiscalYear;
  final int fiscalEndMonth;
  final int selectedMonthIndex; // 0〜11
  final ValueChanged<int> onFiscalYearChanged;
  final ValueChanged<int> onMonthSelected;
  final Color? Function(String monthKey)? dotColorBuilder;

  const SohoSingleMonthBar({
    super.key,
    required this.palette,
    required this.fiscalYear,
    required this.fiscalEndMonth,
    required this.selectedMonthIndex,
    required this.onFiscalYearChanged,
    required this.onMonthSelected,
    this.dotColorBuilder,
  });

  @override
  Widget build(BuildContext context) {
    final months = FiscalYearHelper.getMonthsInFiscalYear(
      fiscalYear: fiscalYear,
      fiscalEndMonth: fiscalEndMonth,
    );

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        children: [
          // 事業年度セレクター（左右矢印切替・FiscalPeriodSelector と完全統一）
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                icon: Icon(
                  Icons.chevron_left_rounded,
                  color: palette.textPrimary,
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: () => onFiscalYearChanged(fiscalYear - 1),
              ),
              Text(
                FiscalYearHelper.formatFiscalYearLabel(
                  fiscalYear: fiscalYear,
                  fiscalEndMonth: fiscalEndMonth,
                ),
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'Monospace',
                ),
              ),
              IconButton(
                icon: Icon(
                  Icons.chevron_right_rounded,
                  color: palette.textPrimary,
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: () => onFiscalYearChanged(fiscalYear + 1),
              ),
            ],
          ),
          const Divider(height: 14),
          // 12ヶ月均等フィットバー（単月選択＋ステータスドット・画面幅連動伸縮）
          Row(
            children: List.generate(12, (index) {
              final targetDate = months[index];
              final m = targetDate.month;
              final monthKey =
                  '${targetDate.year}-${targetDate.month.toString().padLeft(2, '0')}';
              final isSelected = index == selectedMonthIndex;
              final dotColor = dotColorBuilder?.call(monthKey);

              return Expanded(
                child: GestureDetector(
                  onTap: () => onMonthSelected(index),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 1.5),
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppColors.flightOrange
                          : palette.background,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: isSelected
                            ? AppColors.flightOrange
                            : palette.border,
                        width: 0.8,
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$m',
                          style: TextStyle(
                            color: isSelected
                                ? Colors.white
                                : palette.textPrimary,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'Monospace',
                          ),
                        ),
                        Text(
                          '月',
                          style: TextStyle(
                            color: isSelected
                                ? Colors.white.withOpacity(0.9)
                                : palette.textSecondary,
                            fontSize: 9,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Container(
                          width: 5,
                          height: 5,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isSelected
                                ? Colors.white
                                : (dotColor ?? Colors.transparent),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}

/// 👥 管理者・経理担当向けの閲覧対象メンバー切替共通ウィジェット
/// 配置ルール：各詳細画面の「期間（年度・月）切替」の直下に配置する
class SohoTargetUserSelector extends ConsumerWidget {
  final AppThemePalette palette;
  final String? selectedUserId;
  final ValueChanged<String?> onChanged;
  final bool includeAllOption;
  final String label;

  const SohoTargetUserSelector({
    super.key,
    required this.palette,
    required this.selectedUserId,
    required this.onChanged,
    this.includeAllOption = false,
    this.label = '対象メンバー',
  });

  String _resolveName(TenantMember m) {
    if (m.employeeName.trim().isNotEmpty) return m.employeeName;
    if (m.displayName.trim().isNotEmpty) return m.displayName;
    return 'メンバー';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    if (!settings.canSwitchTargetUser) {
      return const SizedBox.shrink();
    }

    final members = settings.activeMembers;
    final totalOptions = members.length + (includeAllOption ? 1 : 0);

    return SohoGroupedCard(
      palette: palette,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.people_alt_rounded,
                size: 14,
                color: AppColors.flightOrange,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (totalOptions <= 4)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (includeAllOption)
                  _buildPill(
                    text: '全員',
                    isSelected: selectedUserId == null,
                    onTap: () => onChanged(null),
                  ),
                ...members.map((m) {
                  return _buildPill(
                    text: _resolveName(m),
                    isSelected: selectedUserId == m.userId,
                    onTap: () => onChanged(m.userId),
                  );
                }),
              ],
            )
          else
            DropdownButtonFormField<String?>(
              initialValue: selectedUserId,
              isDense: true,
              dropdownColor: palette.card,
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
              decoration: InputDecoration(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: palette.border),
                ),
              ),
              items: [
                if (includeAllOption)
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('全員（全メンバー合算）'),
                  ),
                ...members.map(
                  (m) => DropdownMenuItem<String?>(
                    value: m.userId,
                    child: Text(_resolveName(m)),
                  ),
                ),
              ],
              onChanged: onChanged,
            ),
        ],
      ),
    );
  }

  Widget _buildPill({
    required String text,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.flightOrange
              : palette.background.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? AppColors.flightOrange : palette.border,
            width: 1,
          ),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: isSelected ? Colors.white : palette.textPrimary,
          ),
        ),
      ),
    );
  }
}
