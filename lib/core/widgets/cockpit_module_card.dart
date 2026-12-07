import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme/app_colors.dart';
import '../../features/settings/settings_provider.dart';

/// 🛩️ SOHO LIFE 共通アコーディオン型コックピットモジュールカード UI
///
/// `spec_core-v2.md` 確定仕様に100%準拠。
/// - ヘッダー: モジュールアイコン ＋ タイトル ＋ メイン数値サマリー（等幅 Monospace）
/// - 未完了タスク自動強調 (hasPendingTask == true): 枠線フライトオレンジ (0xFFF18F01, 1.5pt) 化
/// - 開閉トグル ＋ 常時アクションバー (カード下部固定)
/// - iOS風 Inset Grouped 角丸カード (borderRadius: 16)
/// - UIテーマ設定 (Navy, OLED, Slate, Clean Light, System) にリアルタイム完全同調
class CockpitModuleCard extends ConsumerStatefulWidget {
  final String title;
  final String mainSummary;
  final Widget icon;
  final bool hasPendingTask;
  final String? pendingTaskMessage;
  final Widget accordionContent;
  final List<Widget> alwaysActions;
  final VoidCallback? onDetailTap;

  const CockpitModuleCard({
    super.key,
    required this.title,
    required this.mainSummary,
    required this.icon,
    this.hasPendingTask = false,
    this.pendingTaskMessage,
    required this.accordionContent,
    required this.alwaysActions,
    this.onDetailTap,
  });

  @override
  ConsumerState<CockpitModuleCard> createState() => _CockpitModuleCardState();
}

class _CockpitModuleCardState extends ConsumerState<CockpitModuleCard> {
  late bool _isExpanded;

  @override
  void initState() {
    super.initState();
    // hasPendingTask == true の場合は初期状態から自動強制展開
    _isExpanded = widget.hasPendingTask;
  }

  @override
  void didUpdateWidget(covariant CockpitModuleCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.hasPendingTask && !oldWidget.hasPendingTask) {
      setState(() {
        _isExpanded = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(settingsProvider.select((s) => s.themeMode));
    final palette = AppThemePalette.of(context, themeMode);

    // 未完了タスクありの場合はフライトオレンジ (1.5pt) 枠線強調、通常時はテーマ枠線
    final borderColor = widget.hasPendingTask
        ? AppColors.flightOrange
        : palette.border;
    final borderWidth = widget.hasPendingTask ? 1.5 : 1.0;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: borderWidth),
        boxShadow: widget.hasPendingTask
            ? [
                BoxShadow(
                  color: AppColors.flightOrange.withOpacity(0.25),
                  blurRadius: 10,
                  spreadRadius: 1,
                ),
              ]
            : [],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ==========================================
            // 1. ヘッダーエリア (タップで開閉)
            // ==========================================
            InkWell(
              onTap: () {
                setState(() {
                  _isExpanded = !_isExpanded;
                });
              },
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    // モジュールアイコン
                    widget.icon,
                    const SizedBox(width: 10),

                    // モジュールタイトル
                    Expanded(
                      child: Text(
                        widget.title,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),

                    // メイン数値サマリー (等幅 Monospace)
                    Text(
                      widget.mainSummary,
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'Monospace',
                      ),
                    ),
                    const SizedBox(width: 8),

                    // 開閉トグル矢印アイコン
                    Icon(
                      _isExpanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      color: widget.hasPendingTask
                          ? AppColors.flightOrange
                          : palette.textSecondary,
                    ),
                  ],
                ),
              ),
            ),

            // ==========================================
            // 2. アコーディオン展開エリア
            // ==========================================
            AnimatedCrossFade(
              firstChild: const SizedBox(width: double.infinity),
              secondChild: Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(color: palette.border, width: 0.5),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 12),

                    // 未完了タスク警告バナー (存在する時のみ表示)
                    if (widget.hasPendingTask &&
                        widget.pendingTaskMessage != null) ...[
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.flightOrange.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: AppColors.flightOrange.withOpacity(0.5),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.warning_amber_rounded,
                              color: AppColors.flightOrange,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                widget.pendingTaskMessage!,
                                style: const TextStyle(
                                  color: AppColors.flightOrange,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    // モジュール固有プレビューコンテンツ
                    widget.accordionContent,

                    const SizedBox(height: 12),

                    // 右下 詳細画面リンク
                    if (widget.onDetailTap != null)
                      Align(
                        alignment: Alignment.centerRight,
                        child: InkWell(
                          onTap: widget.onDetailTap,
                          borderRadius: BorderRadius.circular(6),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 4,
                            ),
                            child: Text(
                              '[ 詳細画面へ ＞ ]',
                              style: TextStyle(
                                color: AppColors.flightOrange,
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              crossFadeState: _isExpanded
                  ? CrossFadeState.showSecond
                  : CrossFadeState.showFirst,
              duration: const Duration(milliseconds: 250),
            ),

            // ==========================================
            // 3. 常時アクションバー (カード下部固定)
            // ==========================================
            if (widget.alwaysActions.isNotEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: palette.background.withOpacity(0.6),
                  border: Border(
                    top: BorderSide(color: palette.border, width: 0.8),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: widget.alwaysActions,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
