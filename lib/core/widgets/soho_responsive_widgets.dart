// ==========================================
// FILE: lib/core/widgets/soho_responsive_widgets.dart (1/5)
// ==========================================
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/settings/settings_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../utils/currency_formatter.dart';
import '../utils/responsive_helper.dart';

/// 📐 大画面でも中央最適幅を維持するコンテナ（年調・設定・通帳ビュー用）
class SohoResponsiveContainer extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry? padding;

  const SohoResponsiveContainer({
    super.key,
    required this.child,
    this.maxWidth = 840.0,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: padding != null
            ? Padding(padding: padding!, child: child)
            : child,
      ),
    );
  }
}

/// 🖥️ レスポンシブ Master-Detail 2ペインレイアウト
/// 🖥️ レスポンシブ Master-Detail 2ペインレイアウト
class SohoMasterDetailLayout extends ConsumerWidget {
  final AppThemePalette palette;
  final Widget masterPane;
  final Widget? detailPane;
  final String emptyDetailTitle;
  final String emptyDetailSubtitle;
  final IconData emptyDetailIcon;
  final double masterWidth;
  final double maxDetailWidth;

  const SohoMasterDetailLayout({
    super.key,
    required this.palette,
    required this.masterPane,
    required this.detailPane,
    this.emptyDetailTitle = '項目を選択してください',
    this.emptyDetailSubtitle = '左の一覧から行をタップすると、詳細内容と各種操作がここに表示されます',
    this.emptyDetailIcon = Icons.touch_app_outlined,
    this.masterWidth = 390.0,
    this.maxDetailWidth = 740.0,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ResponsiveHelper.isTwoPane(context)) {
      return masterPane;
    }

    final fontScale = ref.watch(settingsProvider.select((s) => s.fontScale));
    final typo = SohoTypography(palette: palette, scale: fontScale);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(width: masterWidth, child: masterPane),
        Container(width: 1, color: palette.border),
        Expanded(
          child: Container(
            color: palette.background,
            child: detailPane != null
                ? SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 36),
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: maxDetailWidth),
                        child: detailPane!,
                      ),
                    ),
                  )
                : _buildEmptyDetailPlaceholder(context, typo),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyDetailPlaceholder(
    BuildContext context,
    SohoTypography typo,
  ) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: palette.card,
                shape: BoxShape.circle,
                border: Border.all(color: palette.border),
              ),
              child: Icon(
                emptyDetailIcon,
                size: 32,
                color: palette.textSecondary,
              ),
            ),
            const SizedBox(height: 14),
            Text(emptyDetailTitle, style: typo.titleMedium),
            const SizedBox(height: 6),
            Text(
              emptyDetailSubtitle,
              textAlign: TextAlign.center,
              style: typo.bodySmall.copyWith(height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}

// ==========================================
// FILE: lib/core/widgets/soho_responsive_widgets.dart (2/5)
// ==========================================
/// 📱💻 適応型モーダルシート / ダイアログ起動ヘルパー
Future<T?> showSohoAdaptiveSheet<T>({
  required BuildContext context,
  required AppThemePalette palette,
  required WidgetBuilder builder,
  bool isWide = false,
  bool isDismissible = true,
}) {
  final isCompact = ResponsiveHelper.isCompact(context);

  if (isCompact) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      isDismissible: isDismissible,
      enableDrag: isDismissible,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final bottomInset = MediaQuery.viewInsetsOf(ctx).bottom;
        return BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.90,
            ),
            padding: EdgeInsets.only(bottom: bottomInset),
            decoration: BoxDecoration(
              color: palette.card.withValues(alpha: 0.96),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(24),
              ),
              border: Border(
                top: BorderSide(color: palette.primary, width: 1.5),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 8),
                Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Flexible(child: builder(ctx)),
              ],
            ),
          ),
        );
      },
    );
  }

  final maxDialogWidth = isWide ? 860.0 : 540.0;
  return showDialog<T>(
    context: context,
    barrierDismissible: isDismissible,
    builder: (ctx) {
      return BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Dialog(
          backgroundColor: palette.card.withValues(alpha: 0.96),
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 24,
            vertical: 24,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: palette.primary, width: 1.5),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: maxDialogWidth,
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.88,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(19),
              child: builder(ctx),
            ),
          ),
        ),
      );
    },
  );
}

/// 🏷️ 統一サイズ・メインステータスバッジ（高さ22pt固定・最小幅68pt固定）
class SohoStatusBadge extends ConsumerWidget {
  final String label;
  final Color color;
  final IconData? icon;
  final double minWidth;
  final bool isOutlined;

  const SohoStatusBadge({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.minWidth = 68.0,
    this.isOutlined = false,
  });

  factory SohoStatusBadge.success(String label, AppThemePalette palette) =>
      SohoStatusBadge(label: label, color: palette.success);

  factory SohoStatusBadge.warning(String label, AppThemePalette palette) =>
      SohoStatusBadge(label: label, color: palette.warning);

  factory SohoStatusBadge.neutral(String label, AppThemePalette palette) =>
      SohoStatusBadge(
        label: label,
        color: palette.textSecondary,
        isOutlined: true,
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final palette = AppThemePalette.of(
      context,
      settings.themeMode,
      colorTheme: settings.colorTheme,
    );
    final typo = SohoTypography(palette: palette, scale: settings.fontScale);
    final bgAlpha = isOutlined ? 0.06 : (palette.isLight ? 0.14 : 0.24);
    final borderAlpha = palette.isLight ? 0.50 : 0.70;

    return Container(
      height: 22,
      constraints: BoxConstraints(minWidth: minWidth),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: bgAlpha),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: color.withValues(alpha: borderAlpha),
          width: 0.9,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: typo.badge.copyWith(color: color, height: 1.1),
          ),
        ],
      ),
    );
  }
}

/// 🔖 統一サイズ・補助属性タグ（高さ20pt固定）
class SohoTagBadge extends ConsumerWidget {
  final String label;
  final Color color;
  final IconData? icon;

  const SohoTagBadge({
    super.key,
    required this.label,
    required this.color,
    this.icon,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final palette = AppThemePalette.of(
      context,
      settings.themeMode,
      colorTheme: settings.colorTheme,
    );
    final typo = SohoTypography(palette: palette, scale: settings.fontScale);
    final bgAlpha = palette.isLight ? 0.12 : 0.22;
    final borderAlpha = palette.isLight ? 0.45 : 0.65;

    return Container(
      height: 20,
      padding: const EdgeInsets.symmetric(horizontal: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: bgAlpha),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          color: color.withValues(alpha: borderAlpha),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: color),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: typo.caption.copyWith(
              color: color,
              fontWeight: FontWeight.bold,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}

// ==========================================
// FILE: lib/core/widgets/soho_responsive_widgets.dart (3/5)
// ==========================================
/// 📋 描画幅連動・適応型明細カードタイル（420pt未満＝3行 / 420pt以上＝2行・既存引数完全互換）
class SohoAdaptiveRecordTile extends ConsumerWidget {
  final AppThemePalette palette;
  final String title;
  final String amountText;
  final Color? amountColor;
  final String? dateText;
  final String? dateLabel;
  final String? displayCode;
  final String? subtitleText;
  final String? subtitle;
  final Widget statusBadge;
  final List<Widget> extraBadges;
  final List<Widget> tags;
  final Widget? trailingAccessory;
  final Widget? warningBanner;
  final String? warningMessage;
  final Widget? bottomWidget;
  final Widget? leadingIcon;
  final bool isSelected;
  final bool isDimmed;
  final VoidCallback? onTap;

  const SohoAdaptiveRecordTile({
    super.key,
    required this.palette,
    required this.title,
    required this.amountText,
    this.amountColor,
    this.dateText,
    this.dateLabel,
    this.displayCode,
    this.subtitleText,
    this.subtitle,
    required this.statusBadge,
    this.extraBadges = const [],
    this.tags = const [],
    this.trailingAccessory,
    this.warningBanner,
    this.warningMessage,
    this.bottomWidget,
    this.leadingIcon,
    this.isSelected = false,
    this.isDimmed = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fontScale = ref.watch(settingsProvider.select((s) => s.fontScale));
    final typo = SohoTypography(palette: palette, scale: fontScale);
    final effectiveDate = dateText ?? dateLabel;
    final effectiveSubtitle = subtitleText ?? subtitle;
    final effectiveBadges = [...extraBadges, ...tags];

    Widget? effectiveWarning = warningBanner;
    if (effectiveWarning == null &&
        warningMessage != null &&
        warningMessage!.trim().isNotEmpty) {
      effectiveWarning = Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: palette.warning.withValues(
            alpha: palette.isLight ? 0.14 : 0.22,
          ),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: palette.warning.withValues(alpha: 0.55),
            width: 0.8,
          ),
        ),
        child: Row(
          children: [
            Icon(Icons.warning_amber_rounded, size: 14, color: palette.warning),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                warningMessage!,
                style: typo.caption.copyWith(
                  color: palette.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow =
            constraints.maxWidth < ResponsiveHelper.narrowTileMaxWidth;
        final effectiveAmountColor =
            amountColor ??
            (isDimmed ? palette.textSecondary : palette.textPrimary);

        return Opacity(
          opacity: isDimmed ? 0.72 : 1.0,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: isSelected ? palette.primaryContainer : palette.card,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isSelected ? palette.primary : palette.border,
                  width: isSelected ? 1.5 : 1.0,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (isNarrow) ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if (leadingIcon != null) ...[
                          leadingIcon!,
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: typo.bodyMedium.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        if (trailingAccessory != null) ...[
                          const SizedBox(width: 6),
                          trailingAccessory!,
                        ],
                      ],
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        if (effectiveDate != null &&
                            effectiveDate.isNotEmpty) ...[
                          Text(
                            effectiveDate,
                            style: typo.caption.copyWith(
                              fontFamily: 'Monospace',
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        if (displayCode != null && displayCode!.isNotEmpty)
                          Expanded(
                            child: Text(
                              displayCode!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: typo.caption.copyWith(
                                fontFamily: 'Monospace',
                              ),
                            ),
                          )
                        else
                          const Spacer(),
                        const SizedBox(width: 8),
                        Text(
                          amountText,
                          style: typo.titleMedium.copyWith(
                            color: effectiveAmountColor,
                            fontFamily: 'Monospace',
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        statusBadge,
                        if (effectiveBadges.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Expanded(
                            child: Wrap(
                              spacing: 4,
                              runSpacing: 4,
                              children: effectiveBadges,
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (effectiveSubtitle != null &&
                        effectiveSubtitle.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        effectiveSubtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: typo.caption,
                      ),
                    ],
                  ] else ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if (leadingIcon != null) ...[
                          leadingIcon!,
                          const SizedBox(width: 10),
                        ],
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: typo.bodyMedium.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        if (trailingAccessory != null) ...[
                          const SizedBox(width: 6),
                          trailingAccessory!,
                        ],
                        const SizedBox(width: 12),
                        Text(
                          amountText,
                          style: typo.titleMedium.copyWith(
                            color: effectiveAmountColor,
                            fontFamily: 'Monospace',
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        statusBadge,
                        const SizedBox(width: 8),
                        if (effectiveDate != null &&
                            effectiveDate.isNotEmpty) ...[
                          Text(
                            effectiveDate,
                            style: typo.caption.copyWith(
                              fontFamily: 'Monospace',
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        if (displayCode != null && displayCode!.isNotEmpty) ...[
                          Text(
                            displayCode!,
                            style: typo.caption.copyWith(
                              fontFamily: 'Monospace',
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (
                                  int i = 0;
                                  i < effectiveBadges.length;
                                  i++
                                ) ...[
                                  if (i > 0) const SizedBox(width: 4),
                                  effectiveBadges[i],
                                ],
                                if (effectiveSubtitle != null &&
                                    effectiveSubtitle.isNotEmpty) ...[
                                  if (effectiveBadges.isNotEmpty)
                                    const SizedBox(width: 8),
                                  Text(
                                    effectiveSubtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: typo.caption,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (effectiveWarning != null) ...[
                    const SizedBox(height: 6),
                    effectiveWarning,
                  ],
                  if (bottomWidget != null) ...[
                    const SizedBox(height: 6),
                    bottomWidget!,
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// ==========================================
// FILE: lib/core/widgets/soho_responsive_widgets.dart (4/5)
// ==========================================
/// 🧭 右詳細ペイン共通・3段ヘッダー（既存引数完全互換）
class SohoDetailPaneHeader extends ConsumerWidget {
  final AppThemePalette palette;
  final String title;
  final String? subtitle;
  final String? displayCode;
  final Widget? statusBadge;
  final List<Widget> badges;
  final List<Widget> extraBadges;
  final List<Widget> actions;
  final List<Widget> actionButtons;

  const SohoDetailPaneHeader({
    super.key,
    required this.palette,
    required this.title,
    this.subtitle,
    this.displayCode,
    this.statusBadge,
    this.badges = const [],
    this.extraBadges = const [],
    this.actions = const [],
    this.actionButtons = const [],
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fontScale = ref.watch(settingsProvider.select((s) => s.fontScale));
    final typo = SohoTypography(palette: palette, scale: fontScale);
    final allBadges = <Widget>[
      if (statusBadge != null) statusBadge!,
      ...badges,
      ...extraBadges,
    ];
    final allActions = <Widget>[...actions, ...actionButtons];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (allBadges.isNotEmpty) ...[
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: allBadges,
            ),
            const SizedBox(height: 10),
          ],
          Text(title, style: typo.titleLarge.copyWith(height: 1.25)),
          if (subtitle != null && subtitle!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(subtitle!, style: typo.bodySmall),
          ],
          if (displayCode != null && displayCode!.isNotEmpty) ...[
            const SizedBox(height: 4),
            InkWell(
              onTap: () {
                Clipboard.setData(ClipboardData(text: displayCode!));
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('管理コード「$displayCode」をコピーしました'),
                    duration: const Duration(seconds: 2),
                  ),
                );
              },
              borderRadius: BorderRadius.circular(4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    displayCode!,
                    style: typo.caption.copyWith(fontFamily: 'Monospace'),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.copy_rounded,
                    size: 13,
                    color: palette.textSecondary,
                  ),
                ],
              ),
            ),
          ],
          if (allActions.isNotEmpty) ...[
            const Divider(height: 20),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.start,
              children: allActions,
            ),
          ],
        ],
      ),
    );
  }
}

/// 🗂️ Inset Grouped スタイル共通カードコンテナ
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
      padding: padding,
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: borderColor ?? palette.border,
          width: borderWidth,
        ),
      ),
      child: child,
    );
  }
}

// ==========================================
// FILE: lib/core/widgets/soho_responsive_widgets.dart (5/5)
// ==========================================
/// 📑 共通セクション見出し行
class SohoSectionHeader extends ConsumerWidget {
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
  Widget build(BuildContext context, WidgetRef ref) {
    final fontScale = ref.watch(settingsProvider.select((s) => s.fontScale));
    final typo = SohoTypography(palette: palette, scale: fontScale);

    return Padding(
      padding: const EdgeInsets.only(bottom: 6, left: 2, right: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              title,
              style: typo.bodySmall.copyWith(fontWeight: FontWeight.bold),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// 💴 共通キー・金額行（給与明細・年調・帳票内訳用）
class SohoKeyValueRow extends ConsumerWidget {
  final AppThemePalette palette;
  final String label;
  final double amount;
  final bool isEmphasized;
  final bool showPlusSign;
  final Color? valueColor;

  const SohoKeyValueRow({
    super.key,
    required this.palette,
    required this.label,
    required this.amount,
    this.isEmphasized = false,
    this.showPlusSign = false,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fontScale = ref.watch(settingsProvider.select((s) => s.fontScale));
    final typo = SohoTypography(palette: palette, scale: fontScale);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: (isEmphasized ? typo.bodyMedium : typo.bodySmall).copyWith(
                color: isEmphasized
                    ? palette.textPrimary
                    : palette.textSecondary,
                fontWeight: isEmphasized ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
          Text(
            CurrencyFormatter.format(amount, showPlusSign: showPlusSign),
            style: (isEmphasized ? typo.titleMedium : typo.bodySmall).copyWith(
              color: valueColor ?? palette.textPrimary,
              fontFamily: 'Monospace',
              fontWeight: isEmphasized ? FontWeight.bold : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// 📊 共通KPIサマリーメトリックカード
class SohoSummaryMetricCard extends ConsumerWidget {
  final AppThemePalette palette;
  final String label;
  final String value;
  final Color? valueColor;
  final bool isHighlighted;

  const SohoSummaryMetricCard({
    super.key,
    required this.palette,
    required this.label,
    required this.value,
    this.valueColor,
    this.isHighlighted = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fontScale = ref.watch(settingsProvider.select((s) => s.fontScale));
    final typo = SohoTypography(palette: palette, scale: fontScale);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isHighlighted ? palette.primaryContainer : palette.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isHighlighted ? palette.primary : palette.border,
          width: isHighlighted ? 1.4 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: typo.caption,
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: typo.titleMedium.copyWith(
                color:
                    valueColor ??
                    (isHighlighted ? palette.primary : palette.textPrimary),
                fontFamily: 'Monospace',
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 📱 すりガラス・ボトムシート / モーダルコンテナ
class SohoGlassBottomSheet extends ConsumerWidget {
  final AppThemePalette palette;
  final String title;
  final Widget? trailingAction;
  final Widget? bottomBar;
  final Widget child;

  const SohoGlassBottomSheet({
    super.key,
    required this.palette,
    required this.title,
    this.trailingAction,
    this.bottomBar,
    required this.child,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fontScale = ref.watch(settingsProvider.select((s) => s.fontScale));
    final typo = SohoTypography(palette: palette, scale: fontScale);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: typo.titleMedium,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              ?trailingAction,
              IconButton(
                icon: Icon(Icons.close_rounded, color: palette.textSecondary),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
        Divider(height: 1, color: palette.border),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: child,
          ),
        ),
        if (bottomBar != null)
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            decoration: BoxDecoration(
              color: palette.card,
              border: Border(top: BorderSide(color: palette.border)),
            ),
            child: bottomBar,
          ),
      ],
    );
  }
}
