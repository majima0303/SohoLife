import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart'; // ← material_ui ではなくこちらに戻す
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants/module_type.dart';
import '../../core/models/base_record.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/business_day_helper.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/responsive_helper.dart';
import '../../core/widgets/fiscal_period_selector.dart';
import '../../core/widgets/soho_common_widgets.dart' show SohoLockBanner;
import '../../core/widgets/soho_confirm_delete_dialog.dart';
import '../../core/widgets/soho_glass_app_bar.dart';
import '../../core/widgets/soho_responsive_widgets.dart';
import '../accounting/accounting_provider.dart';
import '../settings/settings_provider.dart';
import 'expense_model.dart';
import 'expense_provider.dart';
import 'expense_quick_sheet.dart';
import 'receipt_batch_import_sheet.dart';
import 'receipt_ocr_queue_notifier.dart';
import 'receipt_preview_box.dart';
import '../../core/widgets/soho_target_user_selector_pill.dart';
import '../settings/tenant_member_model.dart';

/// 🧾 経費明細 ＆ 証憑管理一覧画面（1カラム / 2ペイン自動切替）
class ExpenseDetailPage extends ConsumerStatefulWidget {
  const ExpenseDetailPage({super.key});

  @override
  ConsumerState<ExpenseDetailPage> createState() => ExpenseDetailPageState();
}

class ExpenseDetailPageState extends ConsumerState<ExpenseDetailPage> {
  String searchQuery = '';
  String? selectedCategory;
  int selectedSegment = 0; // 0: すべて, 1: 事業決済, 2: 立替(未精算), 3: 立替(精算済)
  String? selectedRecordId;

  late int selectedFiscalYear;
  int startMonthIndex = 0;
  int endMonthIndex = 11;
  bool initializedPeriod = false;

  bool _hasResumedQueue = false;

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 500), () {
      if (!mounted || _hasResumedQueue) return;
      _hasResumedQueue = true;
      ref.read(receiptOcrQueueProvider.notifier).resumePendingQueue();
    });
  }

  void initPeriodIfNeeded(int fiscalEndMonth) {
    if (initializedPeriod) return;
    selectedFiscalYear = FiscalYearHelper.getCurrentFiscalYear(
      now: DateTime.now(),
      fiscalEndMonth: fiscalEndMonth,
    );
    startMonthIndex = 0;
    endMonthIndex = 11;
    initializedPeriod = true;
  }

  InputDecoration buildInputDecoration(
    AppThemePalette palette, {
    String? hintText,
    Widget? prefixIcon,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: TextStyle(
        color: palette.textSecondary.withValues(alpha: 0.65),
        fontSize: 12,
      ),
      prefixIcon: prefixIcon,
      isDense: true,
      filled: true,
      fillColor: palette.background,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: palette.border, width: 1.2),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: palette.border, width: 1.2),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.flightOrange, width: 1.6),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final expensesMap = ref.watch(expenseProvider);
    final expenseSettings = ref.watch(expenseSettingsProvider);
    final appSettings = ref.watch(settingsProvider);
    final accSettings = ref.watch(accountingSettingsProvider);
    final palette = AppThemePalette.of(context, appSettings.themeMode);
    final fiscalEndMonth = appSettings.effectiveFiscalEndMonth;
    final isTwoPane = ResponsiveHelper.isTwoPane(context);

    initPeriodIfNeeded(fiscalEndMonth);

    final isClosedYear = accSettings.isFiscalYearClosed(selectedFiscalYear);

    final fiscalMonths = FiscalYearHelper.getMonthsInFiscalYear(
      fiscalYear: selectedFiscalYear,
      fiscalEndMonth: fiscalEndMonth,
    );
    final rangeStart = DateTime(
      fiscalMonths[startMonthIndex].year,
      fiscalMonths[startMonthIndex].month,
      1,
    );
    final rangeEnd = DateTime(
      fiscalMonths[endMonthIndex].year,
      fiscalMonths[endMonthIndex].month + 1,
      0,
      23,
      59,
      59,
    );

    final effectiveTargetUserId = ref.watch(effectiveTargetUserIdProvider);

    final allExpenses =
        expensesMap.values
            .where(
              (ExpenseRecord e) =>
                  !e.isDeleted &&
                  (effectiveTargetUserId == null ||
                      e.userId == effectiveTargetUserId) &&
                  !e.date.isBefore(rangeStart) &&
                  !e.date.isAfter(rangeEnd),
            )
            .toList()
          ..sort(
            (ExpenseRecord a, ExpenseRecord b) => b.date.compareTo(a.date),
          );

    final filtered = allExpenses.where((ExpenseRecord e) {
      if (selectedSegment == 1 && e.isReimbursable) return false;
      if (selectedSegment == 2 &&
          (!e.isReimbursable ||
              e.settlementStatus != SettlementStatus.unsettled)) {
        return false;
      }
      if (selectedSegment == 3 &&
          (!e.isReimbursable ||
              e.settlementStatus != SettlementStatus.settled)) {
        return false;
      }
      if (selectedCategory != null && e.category != selectedCategory) {
        return false;
      }
      if (searchQuery.trim().isNotEmpty) {
        final q = searchQuery.toLowerCase();
        final matchTitle = e.title.toLowerCase().contains(q);
        final matchVendor = e.vendor.toLowerCase().contains(q);
        final matchCode = e.displayCode.toLowerCase().contains(q);
        if (!matchTitle && !matchVendor && !matchCode) return false;
      }
      return true;
    }).toList();

    final totalAmount = filtered
        .where((ExpenseRecord e) => e.status != ApprovalStatus.draft)
        .fold<double>(0.0, (double sum, ExpenseRecord e) => sum + e.amount);

    final unsettledTotal = allExpenses
        .where(
          (ExpenseRecord e) =>
              e.status != ApprovalStatus.draft &&
              e.isReimbursable &&
              e.settlementStatus == SettlementStatus.unsettled,
        )
        .fold<double>(0.0, (double sum, ExpenseRecord e) => sum + e.amount);

    ExpenseRecord? selectedRecord;
    if (selectedRecordId != null) {
      selectedRecord = filtered
          .where((ExpenseRecord r) => r.id == selectedRecordId)
          .firstOrNull;
    }

    final masterPane = buildMasterPane(
      context: context,
      palette: palette,
      fiscalEndMonth: fiscalEndMonth,
      isClosedYear: isClosedYear,
      allExpenses: allExpenses,
      totalAmount: totalAmount,
      unsettledTotal: unsettledTotal,
      categories: expenseSettings.categories,
      filtered: filtered,
      isTwoPane: isTwoPane,
      selectedRecord: selectedRecord,
    );

    final detailPane = selectedRecord == null
        ? buildEmptyDetailPlaceholder(palette)
        : buildDetailPane(
            context: context,
            palette: palette,
            record: selectedRecord,
            isClosedYear: isClosedYear,
          );
    return Scaffold(
      backgroundColor: palette.background,
      appBar: SohoGlassAppBar(
        moduleType: ModuleType.expense,
        title: '経費・証憑管理',
        actions: [
          if (!isClosedYear) ...[
            IconButton(
              icon: const Icon(
                Icons.document_scanner_rounded,
                color: AppColors.flightOrange,
              ),
              tooltip: '証憑一括アップロード・カメラ撮影 (OCR)',
              onPressed: () {
                showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: Colors.transparent,
                  builder: (BuildContext modalCtx) =>
                      const ReceiptBatchImportSheet(),
                );
              },
            ),
            IconButton(
              icon: const Icon(
                Icons.add_circle_rounded,
                color: AppColors.flightOrange,
              ),
              tooltip: '新規経費・証憑を手入力登録',
              onPressed: () {
                showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: Colors.transparent,
                  builder: (BuildContext modalCtx) => const ExpenseQuickSheet(),
                );
              },
            ),
          ],
        ],
      ),
      body: SohoMasterDetailLayout(
        palette: palette,
        masterWidth: 420.0,
        maxDetailWidth: 760.0,
        masterPane: masterPane,
        detailPane: detailPane,
      ),
    );
  }

  Widget buildEmptyDetailPlaceholder(AppThemePalette palette) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.receipt_long_rounded,
            size: 48,
            color: palette.textSecondary.withValues(alpha: 0.6),
          ),
          const SizedBox(height: 12),
          Text(
            '左の一覧から経費明細を選択してください',
            style: TextStyle(
              color: palette.textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget buildMasterPane({
    required BuildContext context,
    required AppThemePalette palette,
    required int fiscalEndMonth,
    required bool isClosedYear,
    required List<ExpenseRecord> allExpenses,
    required double totalAmount,
    required double unsettledTotal,
    required List<String> categories,
    required List<ExpenseRecord> filtered,
    required bool isTwoPane,
    required ExpenseRecord? selectedRecord,
  }) {
    final appSettings = ref.watch(settingsProvider);
    final retryableItems = allExpenses
        .where(
          (ExpenseRecord e) =>
              e.status == ApprovalStatus.draft && e.ocrStatus.isRetryable,
        )
        .toList();
    final isOcrProcessing = ref.watch(receiptOcrQueueProvider);
    final confirmedCount = filtered
        .where((ExpenseRecord e) => e.status != ApprovalStatus.draft)
        .length;

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: FiscalPeriodSelector(
              palette: palette,
              fiscalYear: selectedFiscalYear,
              fiscalEndMonth: fiscalEndMonth,
              startMonthIndex: startMonthIndex,
              endMonthIndex: endMonthIndex,
              onFiscalYearChanged: (int newYear) {
                setState(() {
                  selectedFiscalYear = newYear;
                  startMonthIndex = 0;
                  endMonthIndex = 11;
                  selectedRecordId = null;
                });
              },
              onRangeChanged: (int startIdx, int endIdx) {
                setState(() {
                  startMonthIndex = startIdx;
                  endMonthIndex = endIdx;
                  selectedRecordId = null;
                });
              },
            ),
          ),
        ),
        if (appSettings.canSwitchTargetUser)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: SohoTargetUserSelectorPill(
                key: ValueKey(
                  'exp_target_${appSettings.activeMemberId}_${appSettings.activeMembers.length}',
                ),
                palette: palette,
                includeAllOption: true,
                selectedUserId: ref.watch(rawTargetUserIdProvider),
                onSelected: (String? newUserId) {
                  ref.read(rawTargetUserIdProvider.notifier).state = newUserId;
                  setState(() => selectedRecordId = null);
                },
              ),
            ),
          ),

        if (isClosedYear)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: SohoLockBanner(
                message: '年度末繰越済みの確定年度のため、経費の新規登録・編集・削除はロックされています。',
              ),
            ),
          ),
        // 集計サマリーバー
        SliverToBoxAdapter(
          child: Container(
            margin: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: palette.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: palette.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '表示中経費 合計 ($confirmedCount件)',
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          CurrencyFormatter.format(totalAmount),
                          style: const TextStyle(
                            fontFamily: 'Monospace',
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: AppColors.flightOrange,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(width: 1, height: 34, color: palette.border),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '個人立替 未精算残高',
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          CurrencyFormatter.format(unsettledTotal),
                          style: TextStyle(
                            fontFamily: 'Monospace',
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: unsettledTotal > 0
                                ? AppColors.flightOrange
                                : AppColors.successGreen,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        // 事後重複検知バナー（同一日付・金額・支払先が一致する確定明細が2件以上）
        SliverToBoxAdapter(
          child: Builder(
            builder: (BuildContext bCtx) {
              final confirmed = allExpenses
                  .where((ExpenseRecord e) => e.status != ApprovalStatus.draft)
                  .toList();
              final dupKeys = <String>{};
              final seen = <String>{};
              for (final e in confirmed) {
                final v = e.vendor.trim();
                if (v.isEmpty) continue;
                final key =
                    '${e.userId}_${DateFormat('yyyy-MM-dd').format(e.date)}_${e.amount.round()}_$v';
                if (!seen.add(key)) dupKeys.add(key);
              }
              if (dupKeys.isEmpty) return const SizedBox.shrink();
              return Container(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.warningOrange.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppColors.warningOrange.withValues(alpha: 0.6),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.content_copy_rounded,
                      color: AppColors.warningOrange,
                      size: 16,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '同一日付・金額・支払先の重複疑い明細が ${dupKeys.length}グループ あります',
                        style: const TextStyle(
                          color: AppColors.warningOrange,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        // 未読取・エラー（リトライ可能）仮登録明細がある場合の「一括OCRリトライ」バナー
        if (retryableItems.isNotEmpty || isOcrProcessing)
          SliverToBoxAdapter(
            child: Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.flightOrange.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.flightOrange, width: 1.2),
              ),
              child: Row(
                children: [
                  if (isOcrProcessing)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.flightOrange,
                      ),
                    )
                  else
                    const Icon(
                      Icons.warning_amber_rounded,
                      color: AppColors.flightOrange,
                      size: 20,
                    ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isOcrProcessing
                          ? 'バックグラウンドで領収書OCRを解析中...'
                          : '未読取・読み取りエラーの仮登録明細が ${retryableItems.length}件 あります',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (retryableItems.isNotEmpty && !isOcrProcessing)
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.flightOrange,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                      ),
                      onPressed: () async {
                        final count = await ref
                            .read(receiptOcrQueueProvider.notifier)
                            .retryOcr();
                        if (!context.mounted) return;
                        if (count == -1) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Gemini APIキーが未設定です。設定画面で登録してください。',
                              ),
                              backgroundColor: AppColors.errorRed,
                            ),
                          );
                        } else {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('$count件のOCR再読取を開始しました'),
                              backgroundColor: AppColors.flightOrange,
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.refresh_rounded, size: 15),
                      label: const Text(
                        'OCRリトライ',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        // 決済区分セグメント
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: CupertinoSlidingSegmentedControl(
              groupValue: selectedSegment,
              backgroundColor: palette.card,
              children: <int, Widget>{
                0: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    'すべて',
                    style: TextStyle(fontSize: 11, color: palette.textPrimary),
                  ),
                ),
                1: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    '事業決済',
                    style: TextStyle(fontSize: 11, color: palette.textPrimary),
                  ),
                ),
                2: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    '立替(未)',
                    style: TextStyle(fontSize: 11, color: palette.textPrimary),
                  ),
                ),
                3: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    '立替(済)',
                    style: TextStyle(fontSize: 11, color: palette.textPrimary),
                  ),
                ),
              },
              onValueChanged: (int? v) {
                if (v != null) {
                  setState(() {
                    selectedSegment = v;
                    selectedRecordId = null;
                  });
                }
              },
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 10)),
        // 検索バー ＆ 勘定科目チップ
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                TextField(
                  style: TextStyle(color: palette.textPrimary, fontSize: 13),
                  decoration: buildInputDecoration(
                    palette,
                    hintText: '摘要・支払先名・管理コードで検索...',
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      color: palette.textSecondary,
                      size: 18,
                    ),
                  ),
                  onChanged: (String v) => setState(() => searchQuery = v),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      FilterChip(
                        label: const Text(
                          '全科目',
                          style: TextStyle(fontSize: 11),
                        ),
                        selected: selectedCategory == null,
                        selectedColor: AppColors.flightOrange.withValues(
                          alpha: 0.2,
                        ),
                        onSelected: (bool val) =>
                            setState(() => selectedCategory = null),
                      ),
                      const SizedBox(width: 6),
                      ...categories.map((String cat) {
                        final isSelected = selectedCategory == cat;
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: FilterChip(
                            label: Text(
                              cat,
                              style: const TextStyle(fontSize: 11),
                            ),
                            selected: isSelected,
                            selectedColor: AppColors.flightOrange.withValues(
                              alpha: 0.2,
                            ),
                            onSelected: (bool val) => setState(() {
                              selectedCategory = isSelected ? null : cat;
                            }),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 10)),
        // 明細リスト
        if (filtered.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Text(
                '該当する経費・証憑レコードはありません',
                style: TextStyle(color: palette.textSecondary, fontSize: 13),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            sliver: SliverList.builder(
              itemCount: filtered.length,
              itemBuilder: (BuildContext listCtx, int index) {
                final item = filtered[index];
                final isSelected = isTwoPane && selectedRecord?.id == item.id;
                return Padding(
                  key: ValueKey<String>(item.id), // ← この1行を追加！
                  padding: const EdgeInsets.only(bottom: 8),
                  child: buildExpenseCard(
                    context: context,
                    palette: palette,
                    item: item,
                    isTwoPane: isTwoPane,
                    isSelected: isSelected,
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget buildExpenseCard({
    required BuildContext context,
    required AppThemePalette palette,
    required ExpenseRecord item,
    required bool isTwoPane,
    required bool isSelected,
  }) {
    final isDraft = item.status == ApprovalStatus.draft;
    final statusColor = isDraft
        ? (item.ocrStatus == OcrStatus.error
              ? AppColors.errorRed
              : AppColors.flightOrange)
        : (item.isReimbursable
              ? (item.settlementStatus == SettlementStatus.settled
                    ? AppColors.successGreen
                    : AppColors.flightOrange)
              : AppColors.infoBlue);
    final statusLabel = isDraft
        ? item.ocrStatus.label
        : (item.isReimbursable
              ? (item.settlementStatus == SettlementStatus.settled
                    ? '立替精算済'
                    : '個人立替(未)')
              : '事業決済');
    final amountStr = CurrencyFormatter.format(item.amount);
    final dateStr = DateFormat('yyyy/MM/dd').format(item.date);
    final vendorStr = item.vendor.trim().isNotEmpty ? '・${item.vendor}' : '';
    return SohoAdaptiveRecordTile(
      palette: palette,
      isSelected: isSelected,
      dateLabel: dateStr,
      displayCode: item.displayCode,
      title: item.title,
      subtitle: '${item.category}$vendorStr',
      amountText: amountStr,
      statusBadge: SohoStatusBadge(label: statusLabel, color: statusColor),
      tags: [
        if (item.hasReceipt)
          const SohoTagBadge(label: '証憑済', color: AppColors.successGreen),
        if (isDraft)
          const SohoTagBadge(label: '仮登録', color: AppColors.flightOrange),
      ],
      onTap: () {
        if (isTwoPane) {
          setState(() {
            selectedRecordId = (selectedRecordId == item.id) ? null : item.id;
          });
        } else {
          showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            builder: (BuildContext modalCtx) =>
                ExpenseQuickSheet(initialRecord: item),
          );
        }
      },
    );
  }

  Widget buildDetailPane({
    required BuildContext context,
    required AppThemePalette palette,
    required ExpenseRecord record,
    required bool isClosedYear,
  }) {
    final isDraft = record.status == ApprovalStatus.draft;
    final statusColor = isDraft
        ? (record.ocrStatus == OcrStatus.error
              ? AppColors.errorRed
              : AppColors.flightOrange)
        : (record.isReimbursable
              ? (record.settlementStatus == SettlementStatus.settled
                    ? AppColors.successGreen
                    : AppColors.flightOrange)
              : AppColors.infoBlue);
    final statusLabel = isDraft
        ? record.ocrStatus.label
        : (record.isReimbursable
              ? (record.settlementStatus == SettlementStatus.settled
                    ? '立替精算済'
                    : '個人立替(未精算)')
              : '事業決済');
    final isSettlementLocked =
        record.isReimbursable &&
        record.settlementStatus != SettlementStatus.unsettled;
    final canEditOrDelete = !isClosedYear && !isSettlementLocked;
    final taxRateLabel = '${(record.taxRate * 100).round()}%';

    final appSettings = ref.watch(settingsProvider);
    final applicantName = TenantMember.resolveDisplayName(
      appSettings.members,
      record.userId,
    );
    final isPendingApproval = record.status == ApprovalStatus.pending;
    final canApproveThis =
        !isClosedYear &&
        appSettings.canApproveAndManagePayroll &&
        isPendingApproval;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SohoDetailPaneHeader(
            palette: palette,
            displayCode: record.displayCode,
            title: record.title,
            subtitle: [
              DateFormat('yyyy/MM/dd').format(record.date),
              if (record.vendor.trim().isNotEmpty) record.vendor.trim(),
              if (appSettings.isMultiUserMode) '申請者: $applicantName',
            ].join('  /  '),
            badges: [
              SohoStatusBadge(label: statusLabel, color: statusColor),
              if (record.status == ApprovalStatus.pending)
                const SohoTagBadge(
                  label: '承認待ち',
                  color: AppColors.warningOrange,
                ),
              if (record.status == ApprovalStatus.rejected)
                const SohoTagBadge(label: '差戻し', color: AppColors.errorRed),
              SohoTagBadge(
                label: record.category,
                color: palette.textSecondary,
              ),
            ],
            actions: [
              if (canApproveThis) ...[
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.successGreen,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () async {
                    await ref
                        .read(expenseProvider.notifier)
                        .approveExpense(
                          expenseId: record.id,
                          operatorUserId: appSettings.userId,
                        );
                  },
                  icon: const Icon(Icons.check_circle_outline, size: 15),
                  label: const Text(
                    '承認する',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.errorRed,
                    side: BorderSide(
                      color: AppColors.errorRed.withValues(alpha: 0.5),
                    ),
                  ),
                  onPressed: () async {
                    await ref
                        .read(expenseProvider.notifier)
                        .rejectExpense(
                          expenseId: record.id,
                          operatorUserId: appSettings.userId,
                          reason: '詳細画面より差戻し',
                        );
                  },
                  icon: const Icon(Icons.undo_rounded, size: 15),
                  label: const Text('差戻し', style: TextStyle(fontSize: 12)),
                ),
              ],
              if (canEditOrDelete) ...[
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.flightOrange,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () {
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      backgroundColor: Colors.transparent,
                      builder: (BuildContext modalCtx) =>
                          ExpenseQuickSheet(initialRecord: record),
                    );
                  },
                  icon: const Icon(Icons.edit_rounded, size: 15),
                  label: Text(
                    isDraft ? '確認・本登録' : '編集',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.errorRed,
                    side: BorderSide(
                      color: AppColors.errorRed.withValues(alpha: 0.5),
                    ),
                  ),
                  onPressed: () => confirmDelete(record),
                  icon: const Icon(Icons.delete_outline_rounded, size: 15),
                  label: const Text('削除', style: TextStyle(fontSize: 12)),
                ),
              ],
            ],
          ),

          if (record.ocrErrorMessage != null &&
              record.ocrErrorMessage!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.errorRed.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.errorRed.withValues(alpha: 0.5),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    color: AppColors.errorRed,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      record.ocrErrorMessage!,
                      style: const TextStyle(
                        color: AppColors.errorRed,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          // 金額・税率・仕訳情報カード
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: palette.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: palette.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '支払金額（税込）',
                  style: TextStyle(color: palette.textSecondary, fontSize: 12),
                ),
                const SizedBox(height: 4),
                Text(
                  CurrencyFormatter.format(record.amount),
                  style: const TextStyle(
                    fontFamily: 'Monospace',
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: AppColors.flightOrange,
                  ),
                ),
                Divider(height: 24, color: palette.border),
                buildDetailRow(
                  palette,
                  '利用日',
                  DateFormat('yyyy年MM月dd日').format(record.date),
                ),
                const SizedBox(height: 8),
                buildDetailRow(palette, '勘定科目', record.category),
                const SizedBox(height: 8),
                buildDetailRow(
                  palette,
                  '消費税率 / 内消費税額',
                  '$taxRateLabel / ${CurrencyFormatter.format(record.taxAmount)}',
                ),
                const SizedBox(height: 8),
                buildDetailRow(palette, '電子帳簿保存区分', record.storageType.label),
                if (record.invoiceNumber.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  buildDetailRow(
                    palette,
                    'インボイス登録番号',
                    record.invoiceNumber,
                    valueColor: record.isValidInvoiceNumber
                        ? palette.textPrimary
                        : AppColors.flightOrange,
                  ),
                ],
                if (record.isReimbursable &&
                    record.linkedSalaryId != null &&
                    record.linkedSalaryId!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  buildDetailRow(
                    palette,
                    '給与精算連携',
                    '給与明細へ紐づけ済',
                    valueColor: AppColors.successGreen,
                  ),
                ],
              ],
            ),
          ),
          if (record.memo != null && record.memo!.trim().isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: palette.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'メモ・摘要補足',
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    record.memo!,
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
          // 証憑画像・PDFプレビュー（分離バイナリ / Base64 両対応）
          const SizedBox(height: 14),
          ReceiptStoragePreviewBox(
            record: record,
            palette: palette,
            height: 280,
          ),
          if (record.auditLogs.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: palette.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '電帳法 変更・承認履歴（監査ログ）',
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...record.auditLogs.reversed.map((log) {
                    final operatorName = TenantMember.resolveDisplayName(
                      appSettings.members,
                      log.operatorUserId,
                    );
                    final ts = DateFormat('yyyy/MM/dd HH:mm')
                        .format(log.timestamp);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          Text(
                            ts,
                            style: TextStyle(
                              fontFamily: 'Monospace',
                              fontSize: 10.5,
                              color: palette.textSecondary,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${log.reason ?? log.action.label}（操作: $operatorName）',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: palette.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget buildDetailRow(
    AppThemePalette palette,
    String label,
    String value, {
    Color? valueColor,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(color: palette.textSecondary, fontSize: 12),
        ),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: valueColor ?? palette.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.bold,
              fontFamily: 'Monospace',
            ),
          ),
        ),
      ],
    );
  }

  Future confirmDelete(ExpenseRecord item) async {
    final appSettings = ref.read(settingsProvider);
    final ok = await SohoConfirmDeleteDialog.show(
      context,
      title: '経費明細の削除',
      itemName: '${item.displayCode} (${item.title})',
      message: 'この経費明細を論理削除しますか？（電帳法監査ログに記録され、設定のゴミ箱管理から復元可能です）',
    );
    if (!ok) return;
    await ref
        .read(expenseProvider.notifier)
        .deleteExpense(
          item.id,
          operatorUserId: appSettings.userId,
          reason: '詳細画面より削除実行',
        );
    if (mounted && selectedRecordId == item.id) {
      setState(() => selectedRecordId = null);
    }
  }
}
