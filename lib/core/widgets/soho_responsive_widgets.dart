import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import '../utils/responsive_helper.dart';

/// 大画面・横画面での横間延びを防ぎ、コンテンツ最大幅を制限して中央配置するコンテナ。
class SohoResponsiveContainer extends StatelessWidget {
  const SohoResponsiveContainer({
    super.key,
    required this.child,
    this.maxWidth = 840.0,
    this.padding,
  });

  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    Widget content = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    );

    if (padding != null) {
      content = Padding(padding: padding!, child: content);
    }

    return Center(child: content);
  }
}

/// 画面幅に応じて「1カラム表示」と「左リスト＋右詳細の2ペイン分割」を切り替えるレイアウト骨格。
class SohoMasterDetailLayout extends StatelessWidget {
  const SohoMasterDetailLayout({
    super.key,
    required this.masterPane,
    required this.detailPane,
    required this.palette,
    this.masterWidth = 360.0,
    this.maxDetailWidth = 720.0,
    this.breakpointWidth = 760.0,
  });

  final Widget masterPane;
  final Widget detailPane;
  final AppThemePalette palette;
  final double masterWidth;
  final double maxDetailWidth;
  final double breakpointWidth;

  @override
  Widget build(BuildContext context) {
    final double screenWidth = MediaQuery.sizeOf(context).width;

    if (screenWidth < breakpointWidth) {
      return masterPane;
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SizedBox(width: masterWidth, child: masterPane),
        Container(width: 1.0, color: palette.border),
        // 右ペイン：詳細エリア（横方向のみ中央寄せ・縦方向は上寄せ）
        Expanded(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxDetailWidth),
              child: detailPane,
            ),
          ),
        ),
      ],
    );
  }
}

/// 画面幅に応じて「下端ボトムシート（< 600pt）」と「中央すりガラスダイアログ（>= 600pt）」に自動変形する共通モーダル関数。
Future<T?> showSohoAdaptiveSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  required AppThemePalette palette,
  bool isWide = false,
  bool isDismissible = true,
  Future<bool> Function()? onWillPop,
}) {
  final bool isCompact = ResponsiveHelper.isCompact(context);
  Future<void> handleEscapeKey(BuildContext sheetContext) async {
    if (!isDismissible) {
      return;
    }
    if (onWillPop != null) {
      final bool canPop = await onWillPop();
      if (!canPop || !sheetContext.mounted) {
        return;
      }
    }
    if (sheetContext.mounted) {
      Navigator.of(sheetContext).maybePop();
    }
  }

  if (isCompact) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      isDismissible: isDismissible,
      enableDrag: isDismissible,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (BuildContext sheetContext) {
        final double maxHeight = MediaQuery.sizeOf(sheetContext).height * 0.90;
        final EdgeInsets viewInsets = MediaQuery.viewInsetsOf(sheetContext);

        return PopScope(
          canPop: onWillPop == null,
          onPopInvokedWithResult: (bool didPop, T? result) async {
            if (didPop || onWillPop == null) {
              return;
            }
            final bool canPop = await onWillPop();
            if (canPop && sheetContext.mounted) {
              Navigator.of(sheetContext).pop(result);
            }
          },
          child: CallbackShortcuts(
            bindings: <ShortcutActivator, VoidCallback>{
              const SingleActivator(LogicalKeyboardKey.escape): () {
                handleEscapeKey(sheetContext);
              },
            },
            child: Focus(
              autofocus: true,
              child: Padding(
                padding: EdgeInsets.only(bottom: viewInsets.bottom),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: maxHeight),
                  child: ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(16.0),
                    ),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 14.0, sigmaY: 14.0),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: palette.card.withValues(alpha: 0.92),
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(16.0),
                          ),
                          border: Border(
                            top: BorderSide(color: palette.border, width: 1.0),
                            left: BorderSide(color: palette.border, width: 1.0),
                            right: BorderSide(
                              color: palette.border,
                              width: 1.0,
                            ),
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            const SizedBox(height: 10.0),
                            Container(
                              width: 36.0,
                              height: 4.5,
                              decoration: BoxDecoration(
                                color: palette.textSecondary.withValues(
                                  alpha: 0.35,
                                ),
                                borderRadius: BorderRadius.circular(2.5),
                              ),
                            ),
                            const SizedBox(height: 8.0),
                            Flexible(child: builder(sheetContext)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: isDismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder:
        (
          BuildContext dialogContext,
          Animation<double> animation,
          Animation<double> secondaryAnimation,
        ) {
          final Size screenSize = MediaQuery.sizeOf(dialogContext);
          final EdgeInsets viewInsets = MediaQuery.viewInsetsOf(dialogContext);
          final double maxDialogWidth = isWide ? 860.0 : 520.0;
          final double maxDialogHeight = screenSize.height * 0.88;

          return PopScope(
            canPop: onWillPop == null,
            onPopInvokedWithResult: (bool didPop, T? result) async {
              if (didPop || onWillPop == null) {
                return;
              }
              final bool canPop = await onWillPop();
              if (canPop && dialogContext.mounted) {
                Navigator.of(dialogContext).pop(result);
              }
            },
            child: CallbackShortcuts(
              bindings: <ShortcutActivator, VoidCallback>{
                const SingleActivator(LogicalKeyboardKey.escape): () {
                  handleEscapeKey(dialogContext);
                },
              },
              child: Focus(
                autofocus: true,
                child: SafeArea(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      24.0,
                      24.0,
                      24.0,
                      24.0 + viewInsets.bottom,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: maxDialogWidth,
                          maxHeight: maxDialogHeight,
                        ),
                        child: Material(
                          type: MaterialType.transparency,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(18.0),
                            child: BackdropFilter(
                              filter: ImageFilter.blur(
                                sigmaX: 14.0,
                                sigmaY: 14.0,
                              ),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: palette.card.withValues(alpha: 0.94),
                                  borderRadius: BorderRadius.circular(18.0),
                                  border: Border.all(
                                    color: palette.border,
                                    width: 1.0,
                                  ),
                                  boxShadow: <BoxShadow>[
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: 0.22,
                                      ),
                                      blurRadius: 24.0,
                                      offset: const Offset(0.0, 10.0),
                                    ),
                                  ],
                                ),
                                child: builder(dialogContext),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
    transitionBuilder:
        (
          BuildContext dialogContext,
          Animation<double> animation,
          Animation<double> secondaryAnimation,
          Widget child,
        ) {
          final CurvedAnimation curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
              child: child,
            ),
          );
        },
  );
}

/// スマホ・タブレット・PCすべての画面幅で統一された3段＋任意スロット構成を描画する共通明細タイル。
class SohoAdaptiveRecordTile extends StatefulWidget {
  const SohoAdaptiveRecordTile({
    super.key,
    required this.palette,
    required this.dateLabel,
    required this.statusBadge,
    required this.title,
    required this.amountText,
    this.displayCode,
    this.subtitle,
    this.tags = const <Widget>[],
    this.trailingAccessory,
    this.warningMessage,
    this.isCriticalWarning = true,
    this.bottomWidget,
    this.isSelected = false,
    this.isDimmed = false,
    this.onTap,
  });

  final AppThemePalette palette;
  final String dateLabel;
  final Widget statusBadge;
  final String title;
  final String amountText;
  final String? displayCode;
  final String? subtitle;
  final List<Widget> tags;
  final Widget? trailingAccessory;
  final String? warningMessage;
  final bool isCriticalWarning; // （初期値 true: 薄赤＋赤文字 / false: 薄オレンジ＋通常文字）
  final Widget? bottomWidget;
  final bool isSelected;
  final bool isDimmed;
  final VoidCallback? onTap;

  @override
  State<SohoAdaptiveRecordTile> createState() => _SohoAdaptiveRecordTileState();
}

class _SohoAdaptiveRecordTileState extends State<SohoAdaptiveRecordTile> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final AppThemePalette palette = widget.palette;
    final Color borderColor = widget.isSelected
        ? AppColors.flightOrange
        : palette.border;
    final double borderWidth = widget.isSelected ? 1.5 : 1.0;

    final Color backgroundColor = widget.isSelected
        ? AppColors.flightOrange.withValues(alpha: 0.08)
        : (_isHovered && widget.onTap != null
              ? palette.textPrimary.withValues(alpha: 0.04)
              : palette.card);

    return Opacity(
      opacity: widget.isDimmed ? 0.55 : 1.0,
      child: MouseRegion(
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: Material(
          color: backgroundColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14.0),
            side: BorderSide(color: borderColor, width: borderWidth),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: BorderRadius.circular(14.0),
            hoverColor: palette.textPrimary.withValues(alpha: 0.03),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(14.0, 12.0, 14.0, 12.0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      _buildHeaderMetaRow(palette),
                      const SizedBox(height: 6.0),
                      _buildMainTitleAmountRow(palette),
                      if (_hasSubtitleRow) ...<Widget>[
                        const SizedBox(height: 6.0),
                        _buildSubtitleRow(palette),
                      ],
                      if (widget.tags.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 6.0),
                        Wrap(
                          spacing: 6.0,
                          runSpacing: 4.0,
                          children: widget.tags,
                        ),
                      ],
                      if (widget.bottomWidget != null) ...<Widget>[
                        const SizedBox(height: 10.0),
                        Divider(
                          height: 1.0,
                          thickness: 1.0,
                          color: palette.border.withValues(alpha: 0.6),
                        ),
                        const SizedBox(height: 8.0),
                        widget.bottomWidget!,
                      ],
                    ],
                  ),
                ),
                if (widget.warningMessage != null &&
                    widget.warningMessage!.trim().isNotEmpty)
                  _buildInlineWarningBar(widget.warningMessage!.trim()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool get _hasSubtitleRow =>
      (widget.subtitle != null && widget.subtitle!.trim().isNotEmpty) ||
      widget.trailingAccessory != null;

  /// 1段目：日付（基準）＋控えめな管理番号（左）／ 固定幅ステータスバッジ（右）
  Widget _buildHeaderMetaRow(AppThemePalette palette) {
    final String code = widget.displayCode?.trim() ?? '';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Expanded(
          child: Row(
            children: <Widget>[
              Text(
                widget.dateLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.0,
                  fontWeight: FontWeight.w600,
                  color: palette.textPrimary.withValues(alpha: 0.85),
                  fontFamily: 'monospace',
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
              if (code.isNotEmpty) ...<Widget>[
                const SizedBox(width: 8.0),
                Expanded(
                  child: Text(
                    code,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.0,
                      fontWeight: FontWeight.w400,
                      color: palette.textSecondary.withValues(alpha: 0.65),
                      fontFamily: 'monospace',
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 8.0),
        widget.statusBadge,
      ],
    );
  }

  /// 2段目：件名・タイトル（左）／ 20pt太字等幅の強調金額＋シェブロン（右）
  Widget _buildMainTitleAmountRow(AppThemePalette palette) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Expanded(
          child: Text(
            widget.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              height: 1.3,
              color: palette.textPrimary,
            ),
          ),
        ),
        const SizedBox(width: 12.0),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 180.0),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(
              widget.amountText,
              style: TextStyle(
                fontSize: 20.0,
                fontWeight: FontWeight.w700,
                color: palette.textPrimary,
                fontFamily: 'monospace',
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
        if (widget.onTap != null) ...<Widget>[
          const SizedBox(width: 4.0),
          Icon(
            Icons.chevron_right_rounded,
            size: 18.0,
            color: palette.textSecondary.withValues(alpha: 0.6),
          ),
        ],
      ],
    );
  }

  /// 3段目：補足詳細テキスト（左）／ 添付アイコン等の補助ウィジェット（右）
  Widget _buildSubtitleRow(AppThemePalette palette) {
    final String sub = widget.subtitle?.trim() ?? '';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Expanded(
          child: sub.isEmpty
              ? const SizedBox.shrink()
              : Text(
                  sub,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.35,
                    color: palette.textSecondary,
                  ),
                ),
        ),
        if (widget.trailingAccessory != null) ...<Widget>[
          const SizedBox(width: 8.0),
          widget.trailingAccessory!,
        ],
      ],
    );
  }

  /// 最下部：インライン警告帯（2段階配色：超過・危険＝赤 / 注意・要対応＝オレンジ＋通常文字）
  Widget _buildInlineWarningBar(String message) {
    final bool isCritical = widget.isCriticalWarning;
    final Color accentColor = isCritical
        ? AppColors.errorRed
        : AppColors.flightOrange;
    final Color textColor = isCritical
        ? AppColors.errorRed
        : widget.palette.textPrimary;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 8.0),
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: 0.08),
        border: Border(
          top: BorderSide(
            color: accentColor.withValues(alpha: 0.25),
            width: 0.8,
          ),
        ),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            isCritical
                ? Icons.error_outline_rounded
                : Icons.info_outline_rounded,
            size: 15.0,
            color: accentColor,
          ),
          const SizedBox(width: 6.0),
          Expanded(
            child: Text(
              message,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: textColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 高さ 22pt・最小横幅 68pt 固定の全モジュール統一ステータスバッジ（拡大率・長文対応版）
class SohoStatusBadge extends StatelessWidget {
  const SohoStatusBadge({
    super.key,
    required this.label,
    required this.color,
    this.isOutlined = false,
  });

  final String label;
  final Color color;
  final bool isOutlined;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(
        minWidth: 68.0,
        maxWidth: 112.0,
        minHeight: 22.0,
        maxHeight: 22.0,
      ),
      child: Container(
        height: 22.0,
        padding: const EdgeInsets.symmetric(horizontal: 8.0),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isOutlined
              ? color.withValues(alpha: 0.08)
              : color.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(6.0),
          border: Border.all(
            color: color.withValues(alpha: isOutlined ? 0.85 : 0.45),
            width: 1.0,
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            softWrap: false,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11.0,
              fontWeight: FontWeight.w700,
              height: 1.0,
              color: color,
            ),
          ),
        ),
      ),
    );
  }
}

/// 高さ 20pt 固定・等幅フォントの補助タグバッジ（改訂版数・親番号・区分表示等）。
class SohoTagBadge extends StatelessWidget {
  const SohoTagBadge({super.key, required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 20.0,
      padding: const EdgeInsets.symmetric(horizontal: 6.0),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(5.0),
        border: Border.all(color: color.withValues(alpha: 0.35), width: 0.8),
      ),
      child: Text(
        label,
        softWrap: false,
        overflow: TextOverflow.visible,
        style: TextStyle(
          fontSize: 10.0,
          fontWeight: FontWeight.w600,
          height: 1.0,
          color: color,
          fontFamily: 'monospace',
          fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// 全モジュール共通・右ペイン詳細画面の統一3段ヘッダー。
///
/// 1段目: ステータス・重要タグ (`badges`)
/// 2段目: タイトル (`title`) ＋ 補足情報 (`subtitle`) ＋ 控えめな管理ID (`displayCode`・タップでコピー)
/// 3段目: 詳細レコード操作ボタン群 (`actions`・Wrap自動折り返し)
class SohoDetailPaneHeader extends StatelessWidget {
  const SohoDetailPaneHeader({
    super.key,
    required this.palette,
    required this.title,
    this.subtitle,
    this.displayCode,
    this.badges = const <Widget>[],
    this.actions = const <Widget>[],
  });

  final AppThemePalette palette;
  final String title;
  final String? subtitle;
  final String? displayCode;
  final List<Widget> badges;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final bool hasSubtitle = subtitle != null && subtitle!.trim().isNotEmpty;
    final bool hasCode = displayCode != null && displayCode!.trim().isNotEmpty;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // 1段目: ステータス・重要タグ
        if (badges.isNotEmpty) ...<Widget>[
          Wrap(
            spacing: 8.0,
            runSpacing: 6.0,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: badges,
          ),
          const SizedBox(height: 10.0),
        ],

        // 2段目: タイトル
        Text(
          title,
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 20.0,
            fontWeight: FontWeight.bold,
            height: 1.3,
          ),
        ),

        // 2段目(補足): サブタイトル ＋ 控えめな管理ID
        if (hasSubtitle || hasCode) ...<Widget>[
          const SizedBox(height: 6.0),
          Wrap(
            spacing: 12.0,
            runSpacing: 4.0,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              if (hasSubtitle)
                Text(
                  subtitle!.trim(),
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 12.5,
                    fontFamily: 'Monospace',
                  ),
                ),
              if (hasCode)
                InkWell(
                  borderRadius: BorderRadius.circular(4.0),
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: displayCode!.trim()));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('ID「${displayCode!.trim()}」をコピーしました'),
                        duration: const Duration(seconds: 1),
                      ),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 2.0,
                      vertical: 1.0,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          Icons.tag_rounded,
                          size: 12.0,
                          color: palette.textSecondary.withValues(alpha: 0.7),
                        ),
                        const SizedBox(width: 2.0),
                        Text(
                          displayCode!.trim(),
                          style: TextStyle(
                            color: palette.textSecondary.withValues(alpha: 0.8),
                            fontSize: 11.0,
                            fontFamily: 'Monospace',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],

        // 3段目: 詳細レコード操作ボタン群
        if (actions.isNotEmpty) ...<Widget>[
          const SizedBox(height: 12.0),
          Wrap(
            spacing: 8.0,
            runSpacing: 8.0,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: actions,
          ),
        ],
      ],
    );
  }
}

/// 全画面共通の上部サマリーKPIカード（ラベル左上・強調数値右下寄せ・等幅19pt）
class SohoSummaryMetricCard extends StatelessWidget {
  const SohoSummaryMetricCard({
    super.key,
    required this.palette,
    required this.label,
    required this.value,
    this.valueColor,
    this.isHighlighted = false,
  });

  final AppThemePalette palette;
  final String label;
  final String value;
  final Color? valueColor;
  final bool isHighlighted;

  @override
  Widget build(BuildContext context) {
    final Color effectiveColor =
        valueColor ??
        (isHighlighted ? AppColors.flightOrange : palette.textPrimary);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 10.0),
      decoration: BoxDecoration(
        color: isHighlighted
            ? AppColors.flightOrange.withValues(alpha: 0.10)
            : palette.card,
        borderRadius: BorderRadius.circular(12.0),
        border: Border.all(
          color: isHighlighted ? AppColors.flightOrange : palette.border,
          width: isHighlighted ? 1.4 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            label,
            textAlign: TextAlign.left,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: isHighlighted
                  ? AppColors.flightOrange
                  : palette.textSecondary,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6.0),
          Align(
            alignment: Alignment.centerRight,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                value,
                style: TextStyle(
                  color: effectiveColor,
                  fontSize: 19.0,
                  fontWeight: FontWeight.w700,
                  fontFamily: 'monospace',
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
