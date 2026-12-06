import 'dart:typed_data';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/constants/module_type.dart';
import '../../core/models/base_record.dart';
import '../../core/presentation/soho_document_preview_page.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/business_day_helper.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/vault/receipt_storage_repository.dart';
import '../../core/widgets/fiscal_period_selector.dart';
import '../../core/widgets/soho_common_widgets.dart';
import '../accounting/accounting_provider.dart';
import '../expense/expense_model.dart';
import '../expense/expense_provider.dart';
import '../settings/settings_provider.dart';
import 'payroll_calculator.dart';
import 'payroll_edit_sheet.dart';
import 'payroll_model.dart';
import 'payroll_provider.dart';

/// 👔 給与管理・単月明細詳細ビュー (`PayrollDetailPage` - spec_payroll-v5.md 準拠)
class PayrollDetailPage extends ConsumerStatefulWidget {
  final int fiscalEndMonth;
  final List<int> closedFiscalYears;

  const PayrollDetailPage({
    super.key,
    this.fiscalEndMonth = 3,
    this.closedFiscalYears = const [],
  });

  @override
  ConsumerState<PayrollDetailPage> createState() => _PayrollDetailPageState();
}

class _PayrollDetailPageState extends ConsumerState<PayrollDetailPage> {
  late int _fiscalYear;
  late int _selectedMonthIndex;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final endMonth = ref.read(settingsProvider).effectiveFiscalEndMonth;
    _fiscalYear = FiscalYearHelper.getCurrentFiscalYear(
      now: now,
      fiscalEndMonth: endMonth,
    );
    final months = FiscalYearHelper.getMonthsInFiscalYear(
      fiscalYear: _fiscalYear,
      fiscalEndMonth: endMonth,
    );
    final idx = months.indexWhere(
      (m) => m.year == now.year && m.month == now.month,
    );
    _selectedMonthIndex = idx >= 0 ? idx : 0;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(expenseProvider.notifier).loadExpenses();
      ref.read(payrollProvider.notifier).loadAll();
    });
  }

  @override
  Widget build(BuildContext context) {
    final appSettings = ref.watch(settingsProvider);
    final payrollState = ref.watch(payrollProvider);
    final notifier = ref.read(payrollProvider.notifier);
    final palette = AppThemePalette.of(context, appSettings.themeMode);
    final fiscalEndMonth = appSettings.effectiveFiscalEndMonth;

    final months = FiscalYearHelper.getMonthsInFiscalYear(
      fiscalYear: _fiscalYear,
      fiscalEndMonth: fiscalEndMonth,
    );
    final targetDate = months[_selectedMonthIndex];
    final monthKey =
        '${targetDate.year}-${targetDate.month.toString().padLeft(2, '0')}';

    final existingRecord = payrollState.findRecord(
      appSettings.userId,
      monthKey,
    );
    final master = payrollState.getMasterOrDefault(
      appSettings.userId,
      appSettings.tenantId,
    );

    final canEdit =
        appSettings.userRole == UserRole.admin ||
        appSettings.userRole == UserRole.accountant;
    final isClosedYear = BusinessDayHelper.isClosedFiscalYear(
      targetDate: targetDate,
      fiscalEndMonth: fiscalEndMonth,
      closedFiscalYears: widget.closedFiscalYears,
    );
    // 未生成月の場合の試算値フォールバック
    final baseSalary = existingRecord?.baseSalary ?? master.defaultBaseSalary;
    final overtimePay = existingRecord?.overtimePay ?? 0.0;
    final allowances = existingRecord?.allowances ?? master.defaultAllowances;
    final grossPay = baseSalary + overtimePay + allowances;

    final healthIns = existingRecord?.healthInsurance ?? master.healthInsurance;
    final nursingIns =
        existingRecord?.nursingCareInsurance ?? master.nursingCareInsurance;
    final pension = existingRecord?.welfarePension ?? master.welfarePension;
    final employmentIns =
        existingRecord?.employmentInsurance ?? master.employmentInsurance;
    final socialInsTotal = healthIns + nursingIns + pension + employmentIns;

    final incomeTax =
        existingRecord?.incomeTax ??
        (payrollState.settings.useAutoIncomeTax
            ? PayrollCalculator.calculateWithholdingIncomeTax(
                monthKey: monthKey,
                grossPay: grossPay,
                socialInsuranceTotal: socialInsTotal,
                dependentsCount: appSettings.dependentsCount,
              )
            : master.defaultIncomeTax);
    final residentTax =
        existingRecord?.residentTax ??
        master.getResidentTaxForYearMonth(monthKey);

    final otherDed = existingRecord?.otherDeductions ?? 0.0;
    final totalDeductions = socialInsTotal + incomeTax + residentTax + otherDed;

    final reimbursedTotal = existingRecord?.reimbursedExpenseTotal ?? 0.0;
    final yearEndAdj = existingRecord?.yearEndTaxAdjustment ?? 0.0;
    final netPay = grossPay - totalDeductions + reimbursedTotal + yearEndAdj;

    final payDate =
        existingRecord?.scheduledPayDate ??
        PayrollCalculator.calculateScheduledPayDate(
          monthKey: monthKey,
          settings: payrollState.settings,
        );
    final status = existingRecord?.payrollStatus ?? PayrollStatus.planned;

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.card.withOpacity(0.9),
        foregroundColor: palette.textPrimary,
        elevation: 0,
        title: const Text(
          '給与明細・報酬管理',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        actions: [
          if (existingRecord != null)
            IconButton(
              icon: const Icon(
                Icons.picture_as_pdf_rounded,
                color: AppColors.flightOrange,
              ),
              tooltip: '給与支払明細書 PDF出力',
              onPressed: () => _exportPayslipPdf(
                context: context,
                appSettings: appSettings,
                record: existingRecord,
              ),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 1. 単月切替 12ヶ月横スクロールバー
          SohoSingleMonthBar(
            palette: palette,
            fiscalYear: _fiscalYear,
            fiscalEndMonth: fiscalEndMonth,
            selectedMonthIndex: _selectedMonthIndex,
            onFiscalYearChanged: (fy) => setState(() => _fiscalYear = fy),
            onMonthSelected: (idx) => setState(() => _selectedMonthIndex = idx),
            dotColorBuilder: (mKey) {
              final rec = payrollState.findRecord(appSettings.userId, mKey);
              if (rec == null) return palette.textSecondary.withOpacity(0.4);
              switch (rec.payrollStatus) {
                case PayrollStatus.paid:
                  return AppColors.successGreen;
                case PayrollStatus.reserved:
                  return AppColors.flightOrange;
                case PayrollStatus.planned:
                  return palette.textSecondary;
              }
            },
          ),
          const SizedBox(height: 14),

          if (isClosedYear)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: SohoLockBanner(message: '確定済みの過年度のため閲覧専用です。'),
            ),
          // 2. 差引手取支給額 ヒーローカード
          SohoGroupedCard(
            palette: palette,
            borderColor: status == PayrollStatus.reserved
                ? AppColors.flightOrange
                : palette.border,
            borderWidth: status == PayrollStatus.reserved ? 1.5 : 1.0,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${targetDate.year}年${targetDate.month}月分 支給明細',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    _statusBadge(status, palette),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '支給予定日: ${DateFormat('yyyy/MM/dd (E)', 'ja_JP').format(payDate)}',
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 12,
                    fontFamily: 'Monospace',
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  CurrencyFormatter.format(netPay),
                  style: const TextStyle(
                    color: AppColors.flightOrange,
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'Monospace',
                  ),
                ),
                if (canEdit && !isClosedYear) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.flightOrange,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: const Icon(Icons.edit_note_rounded, size: 18),
                      label: Text(
                        status == PayrollStatus.planned
                            ? 'この月の給与を入力・確定する'
                            : 'ステータス変更・明細詳細',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      onPressed: () async {
                        final rec = await notifier.ensureRecordForMonth(
                          targetUserId: appSettings.userId,
                          monthKey: monthKey,
                        );
                        if (context.mounted) {
                          await showModalBottomSheet(
                            context: context,
                            isScrollControlled: true,
                            backgroundColor: Colors.transparent,
                            builder: (_) => PayrollEditSheet(
                              recordId: rec.id,
                              closedFiscalYears: widget.closedFiscalYears,
                              fiscalEndMonth: fiscalEndMonth,
                            ),
                          );
                          // 給与確定後に会計集計キャッシュを即時無効化
                          ref.invalidate(fiscalYearLedgerEntriesProvider);
                          ref.invalidate(fiscalYearFinancialStatementsProvider);
                          ref.invalidate(fiscalYearPassbookRowsProvider);
                        }
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),

          // 3. 支給の部
          SohoSectionHeader(palette: palette, title: '支給の部'),
          SohoGroupedCard(
            palette: palette,
            child: Column(
              children: [
                SohoKeyValueRow(
                  palette: palette,
                  label: '基本給・役員報酬',
                  amount: baseSalary,
                ),
                SohoKeyValueRow(
                  palette: palette,
                  label: '残業手当',
                  amount: overtimePay,
                ),
                SohoKeyValueRow(
                  palette: palette,
                  label: '各種手当',
                  amount: allowances,
                ),
                Divider(color: palette.border, height: 14),
                SohoKeyValueRow(
                  palette: palette,
                  label: '課税総支給額 合計',
                  amount: grossPay,
                  isEmphasized: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // 4. 控除の部
          SohoSectionHeader(palette: palette, title: '控除の部'),
          SohoGroupedCard(
            palette: palette,
            child: Column(
              children: [
                SohoKeyValueRow(
                  palette: palette,
                  label: '健康保険料',
                  amount: healthIns,
                ),
                SohoKeyValueRow(
                  palette: palette,
                  label: '介護保険料',
                  amount: nursingIns,
                ),
                SohoKeyValueRow(
                  palette: palette,
                  label: '厚生年金保険料',
                  amount: pension,
                ),
                SohoKeyValueRow(
                  palette: palette,
                  label: '雇用保険料',
                  amount: employmentIns,
                ),
                SohoKeyValueRow(
                  palette: palette,
                  label: '源泉所得税',
                  amount: incomeTax,
                ),
                SohoKeyValueRow(
                  palette: palette,
                  label: '住民税',
                  amount: residentTax,
                ),
                SohoKeyValueRow(
                  palette: palette,
                  label: 'その他控除',
                  amount: otherDed,
                ),
                Divider(color: palette.border, height: 14),
                SohoKeyValueRow(
                  palette: palette,
                  label: '控除額 合計',
                  amount: totalDeductions,
                  isEmphasized: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          // 5. 立替経費精算（非課税）＆ 年末調整過不足
          if (appSettings.isModuleEnabled(ModuleType.expense)) ...[
            SohoSectionHeader(
              palette: palette,
              title: '立替経費精算（非課税・双方向連動）',
              trailing: (!isClosedYear && status == PayrollStatus.planned)
                  ? GestureDetector(
                      onTap: () => _openExpensePicker(
                        context: context,
                        monthKey: monthKey,
                        targetUserId: appSettings.userId,
                      ),
                      child: const Text(
                        '[ ＋ 未精算経費を取り込む ]',
                        style: TextStyle(
                          color: AppColors.flightOrange,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    )
                  : null,
            ),
            _buildLinkedExpensesCard(
              palette: palette,
              existingRecord: existingRecord,
              status: status,
              isClosedYear: isClosedYear,
              notifier: notifier,
            ),
            const SizedBox(height: 14),
          ],

          // 6. 年末調整・差引支給額サマリー
          SohoSectionHeader(palette: palette, title: '差引手取支給額サマリー'),
          SohoGroupedCard(
            palette: palette,
            child: Column(
              children: [
                SohoKeyValueRow(
                  palette: palette,
                  label: '立替経費精算（非課税加算）',
                  amount: reimbursedTotal,
                  showPlusSign: true,
                ),
                SohoKeyValueRow(
                  palette: palette,
                  label: '年末調整過不足（+還付 / -徴収）',
                  amount: yearEndAdj,
                  showPlusSign: true,
                ),
                Divider(color: palette.border, height: 14),
                SohoKeyValueRow(
                  palette: palette,
                  label: '差引手取支給額',
                  amount: netPay,
                  isEmphasized: true,
                  valueColor: AppColors.flightOrange,
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildLinkedExpensesCard({
    required AppThemePalette palette,
    required PayrollRecord? existingRecord,
    required PayrollStatus status,
    required bool isClosedYear,
    required PayrollNotifier notifier,
  }) {
    final expenses = ref.watch(expenseProvider);
    final linkedList = existingRecord == null
        ? <ExpenseRecord>[]
        : expenses.values
              .where(
                (e) => !e.isDeleted && e.linkedSalaryId == existingRecord.id,
              )
              .toList();

    return SohoGroupedCard(
      palette: palette,
      child: linkedList.isEmpty
          ? Text(
              'この月の給与に紐づけられた立替経費はありません。',
              style: TextStyle(color: palette.textSecondary, fontSize: 12),
            )
          : Column(
              children: linkedList.map((exp) {
                final isPending = exp.status == ApprovalStatus.pending;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              exp.title,
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              '${DateFormat('MM/dd').format(exp.date)} ・ ${exp.category}${isPending ? '【承認待ち・未合算】' : ''}',
                              style: TextStyle(
                                color: isPending
                                    ? AppColors.flightOrange
                                    : palette.textSecondary,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        CurrencyFormatter.format(exp.amount),
                        style: TextStyle(
                          color: isPending
                              ? palette.textSecondary
                              : palette.textPrimary,
                          fontFamily: 'Monospace',
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                      if (!isClosedYear &&
                          status == PayrollStatus.planned &&
                          existingRecord != null)
                        IconButton(
                          icon: const Icon(
                            Icons.link_off_rounded,
                            size: 18,
                            color: AppColors.errorRed,
                          ),
                          tooltip: '紐づけ解除',
                          onPressed: () => notifier.unlinkExpenseFromMonth(
                            payrollRecordId: existingRecord.id,
                            expenseId: exp.id,
                          ),
                        ),
                    ],
                  ),
                );
              }).toList(),
            ),
    );
  }

  Widget _statusBadge(PayrollStatus status, AppThemePalette palette) {
    switch (status) {
      case PayrollStatus.paid:
        return SohoStatusBadge.success(status.label);
      case PayrollStatus.reserved:
        return SohoStatusBadge.warning(status.label);
      case PayrollStatus.planned:
        return SohoStatusBadge.neutral(status.label, palette);
    }
  }

  void _openExpensePicker({
    required BuildContext context,
    required String monthKey,
    required String targetUserId,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _PayrollExpensePickerSheet(
        monthKey: monthKey,
        targetUserId: targetUserId,
      ),
    );
  }

  Future<void> _exportPayslipPdf({
    required BuildContext context,
    required AppSettings appSettings,
    required PayrollRecord record,
  }) async {
    final regularData = await rootBundle.load(
      'assets/fonts/NotoSansJP-Regular.ttf',
    );
    final boldData = await rootBundle.load('assets/fonts/NotoSansJP-Bold.ttf');
    final font = pw.Font.ttf(regularData);
    final boldFont = pw.Font.ttf(boldData);

    // 共通設定の自社印影（companySealId）が登録されていれば取得（未登録時は null）
    Uint8List? sealBytes;
    final sealId = appSettings.companySealId;
    if (sealId != null && sealId.isNotEmpty) {
      sealBytes = await ref
          .read(receiptStorageRepositoryProvider)
          .loadBinary(tenantId: appSettings.tenantId, blobId: sealId);
    }
    final hasSeal = sealBytes != null && sealBytes.isNotEmpty;

    final doc = pw.Document(
      title: '給与支払明細書_${record.monthKey}',
      author: appSettings.companyName,
    );

    pw.Widget rowItem(String label, double val, {bool bold = false}) {
      return pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 3),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              label,
              style: pw.TextStyle(font: bold ? boldFont : font, fontSize: 10),
            ),
            pw.Text(
              CurrencyFormatter.format(val),
              style: pw.TextStyle(font: bold ? boldFont : font, fontSize: 10),
            ),
          ],
        ),
      );
    }

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        theme: pw.ThemeData.withFont(base: font, bold: boldFont),
        build: (pw.Context ctx) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                '給与支払明細書 (${record.monthKey.replaceAll('-', '年')}月分)',
                style: pw.TextStyle(font: boldFont, fontSize: 18),
              ),
              pw.SizedBox(height: 8),
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text('会社名: ${appSettings.companyName}'),
                        pw.Text(
                          '受給者氏名: ${record.employeeName.isEmpty ? appSettings.employeeName : record.employeeName} 様',
                        ),
                        pw.Text(
                          '支給日: ${DateFormat('yyyy年MM月dd日').format(record.scheduledPayDate)}  /  伝票番号: ${record.displayCode}',
                        ),
                      ],
                    ),
                  ),
                  if (hasSeal) ...[
                    pw.SizedBox(width: 12),
                    pw.Container(
                      width: 44,
                      height: 44,
                      alignment: pw.Alignment.center,
                      child: pw.Image(
                        pw.MemoryImage(sealBytes!),
                        fit: pw.BoxFit.contain,
                      ),
                    ),
                  ],
                ],
              ),
              pw.Divider(),
              pw.Text('【支給の部】', style: pw.TextStyle(font: boldFont)),
              rowItem('基本給・役員報酬', record.baseSalary),
              rowItem('残業手当', record.overtimePay),
              rowItem('各種手当', record.allowances),
              rowItem('課税総支給額 合計', record.grossPay, bold: true),
              pw.Divider(),
              pw.Text('【控除の部】', style: pw.TextStyle(font: boldFont)),
              rowItem('健康保険料', record.healthInsurance),
              rowItem('介護保険料', record.nursingCareInsurance),
              rowItem('厚生年金保険料', record.welfarePension),
              rowItem('雇用保険料', record.employmentInsurance),
              rowItem('源泉所得税', record.incomeTax),
              rowItem('住民税', record.residentTax),
              rowItem('その他控除', record.otherDeductions),
              rowItem('控除額 合計', record.totalDeductions, bold: true),
              pw.Divider(),
              pw.Text('【精算・差引支給額】', style: pw.TextStyle(font: boldFont)),
              rowItem('立替経費精算（非課税）', record.reimbursedExpenseTotal),
              rowItem('年末調整過不足', record.yearEndTaxAdjustment),
              pw.SizedBox(height: 6),
              rowItem('差引手取支給額', record.netPay, bold: true),
            ],
          );
        },
      ),
    );

    final pdfBytes = await doc.save();
    if (!context.mounted) return;

    Navigator.push(
      context,
      CupertinoPageRoute(
        builder: (_) => SohoDocumentPreviewPage(
          title: '給与支払明細書_${record.monthKey}',
          pdfFileName: '給与支払明細書_${record.monthKey}.pdf',
          buildPdf: (_) async => pdfBytes,
        ),
      ),
    );
  }
}

/// 📸 未精算立替経費の検索・一括取込モーダル (`_PayrollExpensePickerSheet`)
class _PayrollExpensePickerSheet extends ConsumerStatefulWidget {
  final String monthKey;
  final String targetUserId;

  const _PayrollExpensePickerSheet({
    required this.monthKey,
    required this.targetUserId,
  });

  @override
  ConsumerState<_PayrollExpensePickerSheet> createState() =>
      _PayrollExpensePickerSheetState();
}

class _PayrollExpensePickerSheetState
    extends ConsumerState<_PayrollExpensePickerSheet> {
  final Set<String> _selectedIds = {};
  String _searchQuery = '';

  @override
  Widget build(BuildContext context) {
    final appSettings = ref.watch(settingsProvider);
    final palette = AppThemePalette.of(context, appSettings.themeMode);
    final expenses = ref.watch(expenseProvider);

    final candidates = expenses.values.where((e) {
      if (e.isDeleted) return false;
      if (!e.isReimbursable) return false;
      if (e.settlementStatus != SettlementStatus.unsettled) return false;
      if (e.linkedSalaryId != null && e.linkedSalaryId!.isNotEmpty) {
        return false;
      }
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        return e.title.toLowerCase().contains(q) ||
            e.vendor.toLowerCase().contains(q) ||
            e.category.toLowerCase().contains(q);
      }
      return true;
    }).toList()..sort((a, b) => b.date.compareTo(a.date));

    final selectedTotal = candidates
        .where((e) => _selectedIds.contains(e.id))
        .fold<double>(0.0, (sum, e) => sum + e.amount);

    return SohoGlassBottomSheet(
      palette: palette,
      title: '未精算の個人立替経費を取り込む',
      bottomBar: SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.flightOrange,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          icon: const Icon(Icons.add_link_rounded, size: 18),
          label: Text(
            '選択した ${_selectedIds.length} 件（${CurrencyFormatter.format(selectedTotal)}）を合算する',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
          onPressed: _selectedIds.isEmpty
              ? null
              : () async {
                  await ref
                      .read(payrollProvider.notifier)
                      .linkExpensesToMonth(
                        targetUserId: widget.targetUserId,
                        monthKey: widget.monthKey,
                        expenseIds: _selectedIds.toList(),
                        isSingleUserCorp: true,
                      );
                  if (context.mounted) Navigator.pop(context);
                },
        ),
      ),
      child: Column(
        children: [
          TextField(
            style: TextStyle(color: palette.textPrimary, fontSize: 13),
            decoration: InputDecoration(
              hintText: '件名・取引先・勘定科目で絞り込み...',
              prefixIcon: const Icon(Icons.search_rounded, size: 18),
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onChanged: (v) => setState(() => _searchQuery = v.trim()),
          ),
          const SizedBox(height: 10),
          if (candidates.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                '取り込み可能な未精算の個人立替経費はありません。',
                style: TextStyle(color: palette.textSecondary, fontSize: 12),
              ),
            )
          else
            ...candidates.map((exp) {
              final checked = _selectedIds.contains(exp.id);
              return CheckboxListTile(
                value: checked,
                activeColor: AppColors.flightOrange,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  exp.title,
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: Text(
                  '${DateFormat('yyyy/MM/dd').format(exp.date)} ・ ${exp.category}',
                  style: TextStyle(color: palette.textSecondary, fontSize: 11),
                ),
                secondary: Text(
                  CurrencyFormatter.format(exp.amount),
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontFamily: 'Monospace',
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                onChanged: (val) {
                  setState(() {
                    if (val == true) {
                      _selectedIds.add(exp.id);
                    } else {
                      _selectedIds.remove(exp.id);
                    }
                  });
                },
              );
            }),
        ],
      ),
    );
  }
}
