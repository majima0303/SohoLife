// ==========================================
// FILE: lib/features/settings/theme_catalog_preview_page.dart (1/4)
// ==========================================
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/soho_responsive_widgets.dart';
import 'settings_provider.dart';

/// 🎨 カラーテーマ ＆ タイポグラフィ確認デモ画面 (`ThemeCatalogPreviewPage`)
class ThemeCatalogPreviewPage extends ConsumerStatefulWidget {
  const ThemeCatalogPreviewPage({super.key});

  @override
  ConsumerState<ThemeCatalogPreviewPage> createState() =>
      _ThemeCatalogPreviewPageState();
}

class _ThemeCatalogPreviewPageState
    extends ConsumerState<ThemeCatalogPreviewPage> {
  SohoColorTheme _previewTheme = SohoColorTheme.raybrig;
  bool _previewDark = false;
  SohoFontScale _previewScale = SohoFontScale.standard;
  bool _sampleSwitch = true;
  int _sampleSegment = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final mode = ref.read(settingsProvider.select((s) => s.themeMode));
      final brightness = MediaQuery.platformBrightnessOf(context);
      setState(() {
        _previewDark = mode == AppThemeMode.system
            ? brightness == Brightness.dark
            : mode != AppThemeMode.light;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppThemePalette.fromMode(
      _previewDark ? AppThemeMode.navy : AppThemeMode.light,
      brightness: _previewDark ? Brightness.dark : Brightness.light,
      colorTheme: _previewTheme,
    );
    final typo = SohoTypography(palette: palette, scale: _previewScale);

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.card.withValues(alpha: 0.88),
        elevation: 0,
        iconTheme: IconThemeData(color: palette.textPrimary),
        title: Text(
          '🎨 テーマ・文字サイズ プレビュー',
          style: typo.titleMedium.copyWith(fontFamily: 'Monospace'),
        ),
        flexibleSpace: ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
            child: Container(color: Colors.transparent),
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: SohoResponsiveContainer(
          maxWidth: 840.0,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildControlPanel(palette, typo),
              const SizedBox(height: 16),
              _buildTypographySection(palette, typo),
              const SizedBox(height: 16),
              _buildSurfaceAndBorderSection(palette, typo),
              const SizedBox(height: 16),
              _buildButtonsAndControlsSection(palette, typo),
              const SizedBox(height: 16),
              _buildStatusAndTagsSection(palette, typo),
              const SizedBox(height: 16),
              _buildChartPreviewSection(palette, typo),
              const SizedBox(height: 36),
            ],
          ),
        ),
      ),
    );
  }

  /// 上部：リアルタイム切替コントロールパネル
  Widget _buildControlPanel(AppThemePalette palette, SohoTypography typo) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.borderSelected, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('リアルタイム切替シミュレーター', style: typo.titleMedium),
              Row(
                children: [
                  Icon(
                    _previewDark
                        ? Icons.dark_mode_rounded
                        : Icons.light_mode_rounded,
                    size: 18,
                    color: palette.primary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _previewDark ? 'ダーク' : 'ライト',
                    style: typo.bodySmall.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(width: 6),
                  CupertinoSwitch(
                    value: _previewDark,
                    activeTrackColor: palette.primary,
                    onChanged: (v) => setState(() => _previewDark = v),
                  ),
                ],
              ),
            ],
          ),
          // ==========================================
          // FILE: lib/features/settings/theme_catalog_preview_page.dart (2/4)
          // ==========================================
          const SizedBox(height: 10),
          Text(
            'カラーテーマ (${SohoColorTheme.values.length}種・自動列挙)',
            style: typo.bodySmall,
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: SohoColorTheme.values.map((theme) {
              final isSelected = _previewTheme == theme;
              return InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => setState(() => _previewTheme = theme),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? palette.primaryContainer
                        : palette.cardElevated,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isSelected ? palette.primary : palette.border,
                      width: isSelected ? 1.5 : 1.0,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildColorPairDot(
                        theme.previewPrimary,
                        theme.previewSecondary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        theme.label,
                        style: typo.bodySmall.copyWith(
                          color: isSelected
                              ? palette.textPrimary
                              : palette.textSecondary,
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          Text('文字サイズ倍率（最小11.5pt保証＋スケーリング）', style: typo.bodySmall),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: CupertinoSlidingSegmentedControl<SohoFontScale>(
              groupValue: _previewScale,
              backgroundColor: palette.cardElevated,
              thumbColor: palette.primary,
              children: {
                for (final scale in SohoFontScale.values)
                  scale: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      '${scale.label} (${scale.factor.toStringAsFixed(2)}x)',
                      style: typo.caption.copyWith(
                        color: _previewScale == scale
                            ? palette.onPrimary
                            : palette.textPrimary,
                      ),
                    ),
                  ),
              },
              onValueChanged: (val) {
                if (val != null) setState(() => _previewScale = val);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildColorPairDot(Color c1, Color c2) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: c1,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white24, width: 0.8),
          ),
        ),
        const SizedBox(width: 2),
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: c2,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white24, width: 0.8),
          ),
        ),
      ],
    );
  }

  /// ① タイポグラフィ（文字サイズ階層）プレビュー
  Widget _buildTypographySection(AppThemePalette palette, SohoTypography typo) {
    return _sectionBox(
      palette: palette,
      typo: typo,
      title: '① タイポグラフィ（文字サイズ階層確認）',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('¥1,248,500 / 9.5h', style: typo.heroAmount),
          Text('heroAmount（21pt基準・強調金額/稼働時間）', style: typo.caption),
          const SizedBox(height: 10),
          Text('ページ・詳細画面大見出し (titleLarge)', style: typo.titleLarge),
          const SizedBox(height: 6),
          Text('カード見出し・明細件名 (titleMedium)', style: typo.titleMedium),
          const SizedBox(height: 6),
          Text(
            '標準本文・フォーム入力値：ヨドバシカメラ マルチメディアAkiba (bodyMedium)',
            style: typo.bodyMedium,
          ),
          const SizedBox(height: 6),
          Text(
            '補足テキスト・摘要・日付：2026/12/17 消耗品費・領収書添付済 (bodySmall)',
            style: typo.bodySmall,
          ),
          const SizedBox(height: 6),
          Text(
            '最小ラベル・管理コード：EXP-20261217-01 / 最小11.5pt保証 (caption)',
            style: typo.caption,
          ),
        ],
      ),
    );
  }

  /// ② 面・階層・枠線バリエーション
  Widget _buildSurfaceAndBorderSection(
    AppThemePalette palette,
    SohoTypography typo,
  ) {
    return _sectionBox(
      palette: palette,
      typo: typo,
      title: '② 面（Surface）・階層・枠線バリエーション',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: palette.cardElevated,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: palette.border),
            ),
            child: Text(
              '通常カード / ネスト入力枠（cardElevated ＋ border 1.0pt）',
              style: typo.bodySmall,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: palette.primaryContainer,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: palette.borderSelected, width: 1.5),
            ),
            child: Text(
              '選択中カード / フォーカス枠（primaryContainer ＋ borderSelected 1.5pt）',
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

  // ==========================================
  // FILE: lib/features/settings/theme_catalog_preview_page.dart (3/4)
  // ==========================================
  /// ③ ボタン・フォーム部品バリエーション
  Widget _buildButtonsAndControlsSection(
    AppThemePalette palette,
    SohoTypography typo,
  ) {
    return _sectionBox(
      palette: palette,
      typo: typo,
      title: '③ ボタン・コントロール配色',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: palette.primary,
                  foregroundColor: palette.onPrimary,
                ),
                onPressed: () {},
                icon: const Icon(Icons.check_rounded, size: 18),
                label: Text(
                  '主アクション',
                  style: typo.bodyMedium.copyWith(
                    color: palette.onPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  backgroundColor: palette.primaryContainer,
                  foregroundColor: palette.primary,
                  side: BorderSide(color: palette.primary, width: 1.4),
                ),
                onPressed: () {},
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(
                  'サブ操作',
                  style: typo.bodyMedium.copyWith(
                    color: palette.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.errorRed,
                  foregroundColor: Colors.white,
                ),
                onPressed: () {},
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                label: Text(
                  '削除・赤伝',
                  style: typo.bodyMedium.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: CupertinoSlidingSegmentedControl<int>(
                  groupValue: _sampleSegment,
                  backgroundColor: palette.cardElevated,
                  thumbColor: palette.primary,
                  children: {
                    0: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text(
                        '事業決済',
                        style: typo.bodySmall.copyWith(
                          color: _sampleSegment == 0
                              ? palette.onPrimary
                              : palette.textPrimary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    1: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text(
                        '個人立替',
                        style: typo.bodySmall.copyWith(
                          color: _sampleSegment == 1
                              ? palette.onPrimary
                              : palette.textPrimary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  },
                  onValueChanged: (v) {
                    if (v != null) setState(() => _sampleSegment = v);
                  },
                ),
              ),
              const SizedBox(width: 12),
              CupertinoSwitch(
                value: _sampleSwitch,
                activeTrackColor: palette.success,
                onChanged: (v) => setState(() => _sampleSwitch = v),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// ④ ステータス＆タグ（通常・情報・警告・異常の安全色対比）
  Widget _buildStatusAndTagsSection(
    AppThemePalette palette,
    SohoTypography typo,
  ) {
    final bgAlpha = palette.isLight ? 0.14 : 0.24;
    final borderAlpha = palette.isLight ? 0.50 : 0.70;

    return _sectionBox(
      palette: palette,
      typo: typo,
      title: '④ タグ・ステータス安全色（ダークモード高コントラスト対応）',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _badge(palette, typo, '正常・確定', palette.success),
              _badge(palette, typo, '情報・受注済', palette.info),
              _badge(palette, typo, '警告 (Lv.1)', palette.warning),
              _badge(palette, typo, '異常・超過 (Lv.2)', palette.critical),
              _badge(palette, typo, 'ブランドタグ', palette.primary),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: palette.warning.withValues(alpha: bgAlpha),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: palette.warning.withValues(alpha: borderAlpha),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  size: 16,
                  color: palette.warning,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '警告バナー（Lv.1）：要対応タスクが残っています',
                    style: typo.bodySmall.copyWith(
                      color: palette.textPrimary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: palette.critical.withValues(alpha: bgAlpha),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: palette.critical.withValues(alpha: borderAlpha),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.error_outline_rounded,
                  size: 16,
                  color: palette.critical,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '異常バナー（Lv.2）：支払期限を超過しています',
                    style: typo.bodySmall.copyWith(
                      color: palette.critical,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // FILE: lib/features/settings/theme_catalog_preview_page.dart (4/4)
  // ==========================================
  Widget _badge(
    AppThemePalette palette,
    SohoTypography typo,
    String label,
    Color color,
  ) {
    final bgAlpha = palette.isLight ? 0.14 : 0.24;
    final borderAlpha = palette.isLight ? 0.50 : 0.70;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: bgAlpha),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: borderAlpha)),
      ),
      child: Text(label, style: typo.badge.copyWith(color: color)),
    );
  }

  /// ⑤ ミニチャート（売上棒グラフ＆会計進捗リング）プレビュー
  Widget _buildChartPreviewSection(
    AppThemePalette palette,
    SohoTypography typo,
  ) {
    const bars = [0.45, 0.62, 0.58, 0.74, 0.68, 0.95];
    return _sectionBox(
      palette: palette,
      typo: typo,
      title: '⑤ ミニチャート配色プレビュー（次期ホームカード用）',
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: SizedBox(
              height: 64,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: List.generate(bars.length, (i) {
                  final isLatest = i == bars.length - 1;
                  return Expanded(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      height: 64 * bars[i],
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        gradient: isLatest
                            ? LinearGradient(
                                begin: Alignment.bottomCenter,
                                end: Alignment.topCenter,
                                colors: [palette.chartStart, palette.chartEnd],
                              )
                            : null,
                        color: isLatest
                            ? null
                            : palette.primary.withValues(alpha: 0.30),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
          const SizedBox(width: 20),
          SizedBox(
            width: 64,
            height: 64,
            child: CustomPaint(
              painter: _PreviewRingPainter(
                progress: 0.82,
                startColor: palette.chartStart,
                endColor: palette.chartEnd,
                trackColor: palette.chartTrack,
              ),
              child: Center(
                child: Text(
                  '82%',
                  style: typo.caption.copyWith(
                    color: palette.textPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionBox({
    required AppThemePalette palette,
    required SohoTypography typo,
    required String title,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: typo.titleMedium),
          Divider(height: 18, color: palette.border),
          child,
        ],
      ),
    );
  }
}

class _PreviewRingPainter extends CustomPainter {
  final double progress;
  final Color startColor;
  final Color endColor;
  final Color trackColor;

  _PreviewRingPainter({
    required this.progress,
    required this.startColor,
    required this.endColor,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - 8) / 2;
    const strokeWidth = 6.5;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, trackPaint);

    final sweepAngle = 2 * math.pi * progress.clamp(0.0, 1.0);
    final rect = Rect.fromCircle(center: center, radius: radius);
    final arcPaint = Paint()
      ..shader = SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: 3 * math.pi / 2,
        colors: [startColor, endColor],
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(rect, -math.pi / 2, sweepAngle, false, arcPaint);
  }

  @override
  bool shouldRepaint(covariant _PreviewRingPainter old) =>
      old.progress != progress ||
      old.startColor != startColor ||
      old.endColor != endColor ||
      old.trackColor != trackColor;
}
