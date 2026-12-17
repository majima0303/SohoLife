// ==========================================
// FILE: lib/core/widgets/cockpit_module_carousel.dart (1/3)
// ==========================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/settings/settings_provider.dart';
import '../constants/module_type.dart';
import '../module/soho_module.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// 🎠 スマホ縦画面（ResponsiveHelper.isCompact）向け水平カードカルーセル
///
/// 02_home_and_settings.md 1.3 準拠:
/// - viewportFraction: 0.88 の見切れレイアウト（1件のみ時は 1.0）
/// - 各カードのアコーディオン開閉に伴う可変高さ追従（Expandable PageView パターン）
/// - 上部ピル型ナビゲーションインジケーター（短縮ラベル展開 ＋ 要対応ドットバッジ）
class CockpitModuleCarousel extends ConsumerStatefulWidget {
  final AppThemePalette palette;
  final List<SohoModule> activeModules;
  final Set<ModuleType> pendingModuleTypes;

  const CockpitModuleCarousel({
    super.key,
    required this.palette,
    required this.activeModules,
    required this.pendingModuleTypes,
  });

  @override
  ConsumerState<CockpitModuleCarousel> createState() =>
      CockpitModuleCarouselState();
}

class CockpitModuleCarouselState extends ConsumerState<CockpitModuleCarousel> {
  late PageController _pageController;
  int _currentIndex = 0;
  double _currentFraction = 0.88;
  final Map<int, double> _pageHeights = {};

  double get _targetFraction => widget.activeModules.length <= 1 ? 1.0 : 0.88;

  @override
  void initState() {
    super.initState();
    _currentFraction = _targetFraction;
    _pageController = PageController(
      initialPage: _currentIndex,
      viewportFraction: _currentFraction,
    );
  }

  @override
  void didUpdateWidget(covariant CockpitModuleCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final maxIdx = (widget.activeModules.length - 1).clamp(0, 999);
    if (_currentIndex > maxIdx) {
      _currentIndex = maxIdx;
    }
    final nextFraction = _targetFraction;
    if ((nextFraction - _currentFraction).abs() > 0.001) {
      _currentFraction = nextFraction;
      _pageController.dispose();
      _pageController = PageController(
        initialPage: _currentIndex,
        viewportFraction: _currentFraction,
      );
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  /// 外部（要対応タスクバナー等）から指定モジュールページへジャンプ
  void jumpToModule(ModuleType type) {
    final idx = widget.activeModules.indexWhere((m) => m.type == type);
    if (idx == -1 || !_pageController.hasClients) return;
    _pageController.animateToPage(
      idx,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  String _shortModuleLabel(ModuleType type) {
    switch (type) {
      case ModuleType.attendance:
        return '勤怠';
      case ModuleType.expense:
        return '経費';
      case ModuleType.payroll:
        return '給与';
      case ModuleType.sales:
        return '売上';
      case ModuleType.accounting:
        return '会計';
      case ModuleType.yearEndTax:
        return '年調';
      case ModuleType.taxPayment:
        return '納税';
    }
  }

  // ==========================================
  // FILE: lib/core/widgets/cockpit_module_carousel.dart (2/3)
  // ==========================================
  void _updatePageHeight(int index, double height) {
    if (height <= 0) return;
    final prev = _pageHeights[index];
    if (prev == null || (prev - height).abs() > 1.0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          _pageHeights[index] = height;
        });
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final modules = widget.activeModules;
    if (modules.isEmpty) return const SizedBox.shrink();

    final fontScale = ref.watch(settingsProvider.select((s) => s.fontScale));
    final typo = SohoTypography(palette: widget.palette, scale: fontScale);
    final currentHeight = _pageHeights[_currentIndex] ?? 240.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (modules.length > 1) ...[
          _buildPillIndicatorBar(modules, typo),
          const SizedBox(height: 8),
        ],
        AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          height: currentHeight,
          child: PageView.builder(
            controller: _pageController,
            itemCount: modules.length,
            onPageChanged: (index) {
              HapticFeedback.selectionClick();
              setState(() {
                _currentIndex = index;
              });
            },
            itemBuilder: (context, index) {
              final isSelected = index == _currentIndex;
              return AnimatedScale(
                scale: isSelected ? 1.0 : 0.96,
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                child: AnimatedOpacity(
                  opacity: isSelected ? 1.0 : 0.75,
                  duration: const Duration(milliseconds: 200),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: modules.length <= 1 ? 12.0 : 6.0,
                    ),
                    child: OverflowBox(
                      minHeight: 0,
                      maxHeight: double.infinity,
                      alignment: Alignment.topCenter,
                      child: _MeasuredCardWrapper(
                        onHeightChanged: (h) => _updatePageHeight(index, h),
                        child: modules[index].buildDashboardCard(context),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildPillIndicatorBar(List<SohoModule> modules, SohoTypography typo) {
    final palette = widget.palette;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: List.generate(modules.length, (index) {
          final module = modules[index];
          final isSelected = index == _currentIndex;
          final hasAlert = widget.pendingModuleTypes.contains(module.type);

          return Padding(
            padding: const EdgeInsets.only(right: 6),
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () {
                if (!_pageController.hasClients) return;
                _pageController.animateToPage(
                  index,
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                );
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                height: 34,
                padding: EdgeInsets.symmetric(horizontal: isSelected ? 12 : 8),
                decoration: BoxDecoration(
                  color: isSelected ? palette.primary : palette.card,
                  borderRadius: BorderRadius.circular(17),
                  border: Border.all(
                    color: isSelected
                        ? palette.primary
                        : (hasAlert
                              ? palette.warning.withValues(alpha: 0.75)
                              : palette.border),
                    width: isSelected || hasAlert ? 1.2 : 1.0,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Icon(
                          module.type.icon,
                          size: 18,
                          color: isSelected
                              ? palette.onPrimary
                              : palette.textSecondary,
                        ),
                        if (hasAlert && !isSelected)
                          Positioned(
                            top: -2,
                            right: -2,
                            child: Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: palette.warning,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: palette.card,
                                  width: 1.2,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (isSelected) ...[
                      const SizedBox(width: 6),
                      Text(
                        _shortModuleLabel(module.type),
                        style: typo.bodySmall.copyWith(
                          color: palette.onPrimary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

// ==========================================
// FILE: lib/core/widgets/cockpit_module_carousel.dart (3/3)
// ==========================================
class _MeasuredCardWrapper extends StatefulWidget {
  final Widget child;
  final ValueChanged<double> onHeightChanged;

  const _MeasuredCardWrapper({
    required this.child,
    required this.onHeightChanged,
  });

  @override
  State<_MeasuredCardWrapper> createState() => _MeasuredCardWrapperState();
}

class _MeasuredCardWrapperState extends State<_MeasuredCardWrapper> {
  void _measure() {
    if (!mounted) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) {
      widget.onHeightChanged(box.size.height);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    return NotificationListener<SizeChangedLayoutNotification>(
      onNotification: (_) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
        return true;
      },
      child: SizeChangedLayoutNotifier(child: widget.child),
    );
  }
}
