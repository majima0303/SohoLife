import 'package:intl/intl.dart';
import 'package:soho_life/core/models/base_record.dart';
import 'package:soho_life/features/accounting/accounting_model.dart';
import 'package:soho_life/features/expense/expense_model.dart';
import 'package:soho_life/features/payroll/payroll_model.dart';
import 'package:soho_life/features/sales/sales_model.dart';
import 'package:soho_life/features/tax_payment/tax_payment_model.dart';

/// 📒 複式簿記仕訳合成 ＆ PL/BS・通帳ビュー集計エンジン (LedgerSynthesisService)
class LedgerSynthesisService {
  const LedgerSynthesisService();

  /// 全業務モジュールから対象期間の統合仕訳元帳（LedgerEntry）を動的合成
  List<LedgerEntry> synthesizeEntries({
    required List<SalesRecord> salesRecords,
    required List<ExpenseRecord> expenseRecords,
    required List<PayrollRecord> payrollRecords,
    List<TaxPaymentRecord> taxRecords = const <TaxPaymentRecord>[],
    required List<ManualJournalEntry> manualJournals,
    required bool isTaxExcluded,
    required bool isCorporate,
    Set<String> officerUserIds = const <String>{},
    DateTime? periodStart,
    DateTime? periodEnd,
  }) {
    final entries = <LedgerEntry>[];

    // 1. 販売・売上モジュール (`vault_sales`) の仕訳合成
    for (final s in salesRecords) {
      if (s.isDeleted) continue;
      if (!s.salesStatus.hasAccountingEntry) continue;

      final invDate = s.invoiceDate ?? s.createdAt;
      final grossTotal = s.subtotalAmount + s.taxAmount;
      final taxLabel = _resolveSalesTaxLabel(s, isTaxExcluded);

      // 【仕訳① 発生主義】請求日基準
      if (isTaxExcluded && s.taxAmount > 0) {
        if (s.subtotalAmount > 0) {
          entries.add(
            LedgerEntry(
              id: '${s.id}-accrual-base',
              date: invDate,
              debitAccount: '売掛金',
              debitAmount: s.subtotalAmount,
              creditAccount: '売上高',
              creditAmount: s.subtotalAmount,
              description:
                  '${s.clientSnapshot.clientName} / ${s.title} (${s.displayCode})',
              taxCategory: taxLabel,
              sourceModule: 'sales',
            ),
          );
        }
        entries.add(
          LedgerEntry(
            id: '${s.id}-accrual-tax',
            date: invDate,
            debitAccount: '売掛金',
            debitAmount: s.taxAmount,
            creditAccount: '仮受消費税',
            creditAmount: s.taxAmount,
            description:
                '消費税: ${s.clientSnapshot.clientName} (${s.displayCode})',
            taxCategory: taxLabel,
            sourceModule: 'sales',
          ),
        );
      } else {
        entries.add(
          LedgerEntry(
            id: '${s.id}-accrual',
            date: invDate,
            debitAccount: '売掛金',
            debitAmount: grossTotal,
            creditAccount: '売上高',
            creditAmount: grossTotal,
            description:
                '${s.clientSnapshot.clientName} / ${s.title} (${s.displayCode})',
            taxCategory: isTaxExcluded ? '対象外' : '税込',
            sourceModule: 'sales',
          ),
        );
      }
      // 【仕訳② 現金主義】着金履歴ごとに合成
      double cumulativeSettled = 0.0;
      for (final p in s.paymentHistory) {
        final beforeRemaining = (grossTotal - cumulativeSettled).clamp(
          0.0,
          double.infinity,
        );
        final settledThisTime = p.totalSettledReceivable;
        cumulativeSettled += settledThisTime;
        final receivableCredit = settledThisTime <= beforeRemaining
            ? settledThisTime
            : beforeRemaining;
        final overpaymentCredit = settledThisTime > beforeRemaining
            ? (settledThisTime - beforeRemaining)
            : 0.0;

        if (p.receivedAmount > 0) {
          final targetCredit = receivableCredit >= p.receivedAmount
              ? p.receivedAmount
              : receivableCredit;
          if (targetCredit > 0) {
            entries.add(
              LedgerEntry(
                id: '${s.id}-pay-${p.id}-bank',
                date: p.paidDate,
                debitAccount: '普通預金',
                debitAmount: targetCredit,
                creditAccount: '売掛金',
                creditAmount: targetCredit,
                description:
                    '売上入金: ${s.clientSnapshot.clientName} (${s.displayCode})',
                taxCategory: '対象外',
                sourceModule: 'sales',
              ),
            );
          }
          if (overpaymentCredit > 0) {
            entries.add(
              LedgerEntry(
                id: '${s.id}-pay-${p.id}-overpay',
                date: p.paidDate,
                debitAccount: '普通預金',
                debitAmount: overpaymentCredit,
                creditAccount: '前受金',
                creditAmount: overpaymentCredit,
                description:
                    '過入金(前受): ${s.clientSnapshot.clientName} (${s.displayCode})',
                taxCategory: '対象外',
                sourceModule: 'sales',
              ),
            );
          }
        }
        if (p.transferFee > 0) {
          entries.add(
            LedgerEntry(
              id: '${s.id}-pay-${p.id}-fee',
              date: p.paidDate,
              debitAccount: '支払手数料',
              debitAmount: p.transferFee,
              creditAccount: '売掛金',
              creditAmount: p.transferFee,
              description:
                  '振込手数料差引: ${s.clientSnapshot.clientName} (${s.displayCode})',
              taxCategory: isTaxExcluded ? '10%' : '税込',
              sourceModule: 'sales',
            ),
          );
        }
        if (p.withholdingTaxAmount > 0) {
          entries.add(
            LedgerEntry(
              id: '${s.id}-pay-${p.id}-wht',
              date: p.paidDate,
              debitAccount: isCorporate ? '仮払税金' : '事業主貸',
              debitAmount: p.withholdingTaxAmount,
              creditAccount: '売掛金',
              creditAmount: p.withholdingTaxAmount,
              description:
                  '源泉徴収税控除: ${s.clientSnapshot.clientName} (${s.displayCode})',
              taxCategory: '対象外',
              sourceModule: 'sales',
            ),
          );
        }
        if (p.discountAdjustment > 0) {
          entries.add(
            LedgerEntry(
              id: '${s.id}-pay-${p.id}-disc',
              date: p.paidDate,
              debitAccount: '売上値引高',
              debitAmount: p.discountAdjustment,
              creditAccount: '売掛金',
              creditAmount: p.discountAdjustment,
              description:
                  '値引・端数調整: ${s.clientSnapshot.clientName} (${s.displayCode})',
              taxCategory: '対象外',
              sourceModule: 'sales',
            ),
          );
        }
      }
      // 外貨（USD）着金時の為替差損益
      if (s.exchangeGainLoss != 0) {
        final fxDate = s.actualPayDate ?? invDate;
        if (s.exchangeGainLoss > 0) {
          entries.add(
            LedgerEntry(
              id: '${s.id}-fxgain',
              date: fxDate,
              debitAccount: '普通預金',
              debitAmount: s.exchangeGainLoss,
              creditAccount: '為替差益',
              creditAmount: s.exchangeGainLoss,
              description:
                  '為替差益: ${s.clientSnapshot.clientName} (${s.displayCode})',
              taxCategory: '対象外',
              sourceModule: 'sales',
            ),
          );
        } else {
          final loss = s.exchangeGainLoss.abs();
          entries.add(
            LedgerEntry(
              id: '${s.id}-fxloss',
              date: fxDate,
              debitAccount: '為替差損',
              debitAmount: loss,
              creditAccount: '普通預金',
              creditAmount: loss,
              description:
                  '為替差損: ${s.clientSnapshot.clientName} (${s.displayCode})',
              taxCategory: '対象外',
              sourceModule: 'sales',
            ),
          );
        }
      }

      // 【取消反対仕訳（赤伝）】税抜経理時は仮受消費税も分離して反対仕訳を起票
      if (s.salesStatus == SalesStatus.cancelled) {
        final cancelDate = s.cancelledAt ?? invDate;
        if (isTaxExcluded && s.taxAmount > 0) {
          if (s.subtotalAmount > 0) {
            entries.add(
              LedgerEntry(
                id: '${s.id}-cancel-accrual-base',
                date: cancelDate,
                debitAccount: '売上高',
                debitAmount: s.subtotalAmount,
                creditAccount: '売掛金',
                creditAmount: s.subtotalAmount,
                description:
                    '【赤伝取消】${s.clientSnapshot.clientName} (${s.displayCode})',
                taxCategory: taxLabel,
                sourceModule: 'sales',
                isReversal: true,
              ),
            );
          }
          entries.add(
            LedgerEntry(
              id: '${s.id}-cancel-accrual-tax',
              date: cancelDate,
              debitAccount: '仮受消費税',
              debitAmount: s.taxAmount,
              creditAccount: '売掛金',
              creditAmount: s.taxAmount,
              description:
                  '【赤伝取消・消費税】${s.clientSnapshot.clientName} (${s.displayCode})',
              taxCategory: taxLabel,
              sourceModule: 'sales',
              isReversal: true,
            ),
          );
        } else {
          entries.add(
            LedgerEntry(
              id: '${s.id}-cancel-accrual',
              date: cancelDate,
              debitAccount: '売上高',
              debitAmount: grossTotal,
              creditAccount: '売掛金',
              creditAmount: grossTotal,
              description:
                  '【赤伝取消】${s.clientSnapshot.clientName} (${s.displayCode})',
              taxCategory: isTaxExcluded ? '対象外' : '税込',
              sourceModule: 'sales',
              isReversal: true,
            ),
          );
        }
        if (s.actualReceivedAmount > 0) {
          entries.add(
            LedgerEntry(
              id: '${s.id}-cancel-refund',
              date: cancelDate,
              debitAccount: '売掛金',
              debitAmount: s.actualReceivedAmount,
              creditAccount: '普通預金',
              creditAmount: s.actualReceivedAmount,
              description:
                  '【赤伝返金】${s.clientSnapshot.clientName} (${s.displayCode})',
              taxCategory: '対象外',
              sourceModule: 'sales',
              isReversal: true,
            ),
          );
        }
      }
      // 【貸倒損失仕訳】
      if (s.salesStatus == SalesStatus.badDebt) {
        final badDate = s.cancelledAt ?? invDate;
        final badAmt = s.remainingReceivableBalance > 0
            ? s.remainingReceivableBalance
            : grossTotal;
        entries.add(
          LedgerEntry(
            id: '${s.id}-baddebt',
            date: badDate,
            debitAccount: '貸倒損失',
            debitAmount: badAmt,
            creditAccount: '売掛金',
            creditAmount: badAmt,
            description:
                '【貸倒処理】${s.clientSnapshot.clientName} (${s.displayCode})',
            taxCategory: '対象外',
            sourceModule: 'sales',
          ),
        );
      }
    }
    // 2. 経費・定額固定費モジュール (`vault_expenses`) の仕訳合成（本登録確定 approved のみ）
    final ownerLiabilityAccount = isCorporate ? '役員借入金' : '事業主借';
    for (final e in expenseRecords) {
      if (e.isDeleted) continue;
      if (e.status != ApprovalStatus.approved) continue;

      final taxLabel = _resolveExpenseTaxLabel(e.taxRate, isTaxExcluded);
      final baseAmount = (e.amount - e.taxAmount).clamp(0.0, e.amount);

      if (!e.isReimbursable) {
        // 会社払い経費：発生日に経費計上 ＆ 普通預金出金
        _addExpenseEntries(
          entries: entries,
          idPrefix: e.id,
          date: e.date,
          account: e.category,
          totalAmount: e.amount,
          baseAmount: baseAmount,
          taxAmount: e.taxAmount,
          creditAccount: '普通預金',
          description:
              '${e.vendor.isNotEmpty ? "${e.vendor} / " : ""}${e.title} (${e.displayCode})',
          taxLabel: taxLabel,
          isTaxExcluded: isTaxExcluded,
        );
      } else {
        // 個人立替経費：発生日に経費計上 ＆ 役員借入金（または事業主借）計上
        _addExpenseEntries(
          entries: entries,
          idPrefix: '${e.id}-accrual',
          date: e.date,
          account: e.category,
          totalAmount: e.amount,
          baseAmount: baseAmount,
          taxAmount: e.taxAmount,
          creditAccount: ownerLiabilityAccount,
          description:
              '【立替】${e.vendor.isNotEmpty ? "${e.vendor} / " : ""}${e.title} (${e.displayCode})',
          taxLabel: taxLabel,
          isTaxExcluded: isTaxExcluded,
        );

        // 個別精算完了（settled かつ individual）時は精算日に役員借入金消込
        if (e.settlementStatus == SettlementStatus.settled &&
            e.settlementMethod == 'individual') {
          entries.add(
            LedgerEntry(
              id: '${e.id}-settle-indiv',
              date: e.settlementDate ?? e.date,
              debitAccount: ownerLiabilityAccount,
              debitAmount: e.amount,
              creditAccount: '普通預金',
              creditAmount: e.amount,
              description: '【立替個別精算】${e.title} (${e.displayCode})',
              taxCategory: '対象外',
              sourceModule: 'expense',
            ),
          );
        }
      }
    }

    // 3. 給与・賞与モジュール (`vault_payroll`) の仕訳合成（法人モードかつ支払完了 paid のみ）
    if (isCorporate) {
      for (final p in payrollRecords) {
        if (p.isDeleted) continue;
        if (p.payrollStatus != PayrollStatus.paid) continue;

        final isOfficer =
            officerUserIds.isEmpty || officerUserIds.contains(p.userId);
        final expenseAccount = p.isBonus
            ? (isOfficer ? '役員賞与' : '賞与手当')
            : (isOfficer ? '役員報酬' : '給料手当');
        final entryLabel = p.isBonus
            ? '${p.effectiveTitle} (${p.monthKey}支給)'
            : '${p.monthKey}分';

        if (p.grossPay > 0) {
          entries.add(
            LedgerEntry(
              id: '${p.id}-gross',
              date: p.scheduledPayDate,
              debitAccount: expenseAccount,
              debitAmount: p.grossPay,
              creditAccount: '普通預金',
              creditAmount: p.grossPay,
              description: '$entryLabel $expenseAccount (${p.displayCode})',
              taxCategory: '対象外',
              sourceModule: 'payroll',
            ),
          );
        }

        if (p.totalDeductions > 0) {
          entries.add(
            LedgerEntry(
              id: '${p.id}-deduct',
              date: p.scheduledPayDate,
              debitAccount: '普通預金',
              debitAmount: p.totalDeductions,
              creditAccount: '預り金',
              creditAmount: p.totalDeductions,
              description:
                  '$entryLabel ${p.isBonus ? "賞与" : "給与"}天引預り金(社保/税) (${p.displayCode})',
              taxCategory: '対象外',
              sourceModule: 'payroll',
            ),
          );
        }

        if (!p.isBonus && p.reimbursedExpenseTotal > 0) {
          entries.add(
            LedgerEntry(
              id: '${p.id}-reimburse',
              date: p.scheduledPayDate,
              debitAccount: ownerLiabilityAccount,
              debitAmount: p.reimbursedExpenseTotal,
              creditAccount: '普通預金',
              creditAmount: p.reimbursedExpenseTotal,
              description: '${p.monthKey}分 立替経費給与合算精算 (${p.displayCode})',
              taxCategory: '対象外',
              sourceModule: 'payroll',
            ),
          );
        }

        if (p.yearEndTaxAdjustment > 0) {
          entries.add(
            LedgerEntry(
              id: '${p.id}-yeta-refund',
              date: p.scheduledPayDate,
              debitAccount: '預り金',
              debitAmount: p.yearEndTaxAdjustment,
              creditAccount: '普通預金',
              creditAmount: p.yearEndTaxAdjustment,
              description: '$entryLabel 年末調整還付金支給 (${p.displayCode})',
              taxCategory: '対象外',
              sourceModule: 'payroll',
            ),
          );
        } else if (p.yearEndTaxAdjustment < 0) {
          final collectAmt = p.yearEndTaxAdjustment.abs();
          entries.add(
            LedgerEntry(
              id: '${p.id}-yeta-collect',
              date: p.scheduledPayDate,
              debitAccount: '普通預金',
              debitAmount: collectAmt,
              creditAccount: '預り金',
              creditAmount: collectAmt,
              description: '$entryLabel 年末調整追加徴収 (${p.displayCode})',
              taxCategory: '対象外',
              sourceModule: 'payroll',
            ),
          );
        }
      }
    }
    // 4. 納税モジュール (`vault_tax_payment`) の2段階複式簿記仕訳合成
    for (final t in taxRecords) {
      if (t.isDeleted || !t.isApplicable) continue;

      final isWithholding = t.taxCategory == TaxCategory.withholdingIncomeTax;
      final isConsumption = t.taxCategory == TaxCategory.consumptionTax;
      final isCorporateIncomeGroup =
          t.taxCategory == TaxCategory.corporateTax ||
          t.taxCategory == TaxCategory.corporateInhabitantTax;
      final isOwnerPrivateTax =
          !isCorporate &&
          (t.taxCategory == TaxCategory.personalIncomeTax ||
              t.taxCategory == TaxCategory.personalInhabitantTax);

      // ① 中間納付完了時
      if (t.paymentType == TaxPaymentType.interim &&
          t.isPaid &&
          t.paidDate != null &&
          t.actualTaxAmount > 0) {
        final interimDebit = isCorporateIncomeGroup
            ? '仮払法人税等'
            : isConsumption
            ? (isTaxExcluded ? '仮払消費税' : '租税公課')
            : '事業主貸';
        entries.add(
          LedgerEntry(
            id: '${t.id}-tax-interim',
            date: t.paidDate!,
            debitAccount: interimDebit,
            debitAmount: t.actualTaxAmount,
            creditAccount: '普通預金',
            creditAmount: t.actualTaxAmount,
            description: '${t.taxCategory.label} 中間納付 (${t.displayCode})',
            taxCategory: '対象外',
            sourceModule: 'tax',
          ),
        );
      }

      // ② 決算確定時の未払計上
      if (t.paymentType == TaxPaymentType.finalReturn &&
          t.isTaxConfirmed &&
          t.fiscalClosingDate != null &&
          !isOwnerPrivateTax) {
        final expenseAcc = isCorporateIncomeGroup ? '法人税、住民税及び事業税' : '租税公課';
        final payableAcc = isConsumption ? '未払消費税等' : '未払法人税等';

        if (t.interimDeductedTax > 0) {
          final interimCredit = isConsumption ? '仮払消費税' : '仮払法人税等';
          entries.add(
            LedgerEntry(
              id: '${t.id}-tax-interim-offset',
              date: t.fiscalClosingDate!,
              debitAccount: expenseAcc,
              debitAmount: t.interimDeductedTax,
              creditAccount: interimCredit,
              creditAmount: t.interimDeductedTax,
              description:
                  '${t.taxCategory.label} 決算確定・中間控除振替 (${t.displayCode})',
              taxCategory: '対象外',
              sourceModule: 'tax',
            ),
          );
        }

        if (t.actualTaxAmount > 0 && !(isConsumption && isTaxExcluded)) {
          entries.add(
            LedgerEntry(
              id: '${t.id}-tax-accrual',
              date: t.fiscalClosingDate!,
              debitAccount: expenseAcc,
              debitAmount: t.actualTaxAmount,
              creditAccount: payableAcc,
              creditAmount: t.actualTaxAmount,
              description: '${t.taxCategory.label} 決算未払計上 (${t.displayCode})',
              taxCategory: '対象外',
              sourceModule: 'tax',
            ),
          );
        }
      }

      // ③ 期末確定・定期納付完了時
      if (t.paymentType != TaxPaymentType.interim &&
          t.isPaid &&
          t.paidDate != null &&
          t.actualTaxAmount > 0) {
        final debitAcc = isWithholding
            ? '預り金'
            : isOwnerPrivateTax
            ? '事業主貸'
            : isConsumption
            ? (isTaxExcluded ? '未払消費税等' : '租税公課')
            : isCorporateIncomeGroup
            ? '未払法人税等'
            : '租税公課';

        entries.add(
          LedgerEntry(
            id: '${t.id}-tax-paid',
            date: t.paidDate!,
            debitAccount: debitAcc,
            debitAmount: t.actualTaxAmount,
            creditAccount: '普通預金',
            creditAmount: t.actualTaxAmount,
            description: '${t.taxCategory.label} 納付 (${t.displayCode})',
            taxCategory: '対象外',
            sourceModule: 'tax',
          ),
        );
      }
    }
    // 5. 特例ダイレクト仕訳 (`ManualJournalEntry`) の合成
    for (final m in manualJournals) {
      if (m.isDeleted) continue;
      entries.add(
        LedgerEntry(
          id: m.id,
          date: m.date,
          debitAccount: m.debitAccount,
          debitAmount: m.debitAmount,
          creditAccount: m.creditAccount,
          creditAmount: m.creditAmount,
          description: '${m.description} (${m.displayCode})',
          taxCategory: isTaxExcluded ? m.taxCategory : '対象外',
          sourceModule: 'manual',
        ),
      );
    }
    // 日付昇順ソート ＆ 期間フィルタリング
    entries.sort((a, b) => a.date.compareTo(b.date));
    if (periodStart == null && periodEnd == null) return entries;

    return entries.where((e) {
      if (periodStart != null && e.date.isBefore(periodStart)) return false;
      if (periodEnd != null && e.date.isAfter(periodEnd)) return false;
      return true;
    }).toList();
  }

  void _addExpenseEntries({
    required List<LedgerEntry> entries,
    required String idPrefix,
    required DateTime date,
    required String account,
    required double totalAmount,
    required double baseAmount,
    required double taxAmount,
    required String creditAccount,
    required String description,
    required String taxLabel,
    required bool isTaxExcluded,
  }) {
    if (isTaxExcluded && taxAmount > 0) {
      if (baseAmount > 0) {
        entries.add(
          LedgerEntry(
            id: '$idPrefix-base',
            date: date,
            debitAccount: account,
            debitAmount: baseAmount,
            creditAccount: creditAccount,
            creditAmount: baseAmount,
            description: description,
            taxCategory: taxLabel,
            sourceModule: 'expense',
          ),
        );
      }
      entries.add(
        LedgerEntry(
          id: '$idPrefix-tax',
          date: date,
          debitAccount: '仮払消費税',
          debitAmount: taxAmount,
          creditAccount: creditAccount,
          creditAmount: taxAmount,
          description: '消費税: $description',
          taxCategory: taxLabel,
          sourceModule: 'expense',
        ),
      );
    } else {
      entries.add(
        LedgerEntry(
          id: idPrefix,
          date: date,
          debitAccount: account,
          debitAmount: totalAmount,
          creditAccount: creditAccount,
          creditAmount: totalAmount,
          description: description,
          taxCategory: isTaxExcluded ? '対象外' : '税込',
          sourceModule: 'expense',
        ),
      );
    }
  }

  String _resolveSalesTaxLabel(SalesRecord s, bool isTaxExcluded) {
    if (!isTaxExcluded) return '税込';
    if (s.items.any((i) => i.taxCategory == SalesTaxCategory.reduced8)) {
      return '8%';
    }
    if (s.taxAmount > 0) return '10%';
    return '対象外';
  }

  String _resolveExpenseTaxLabel(double taxRate, bool isTaxExcluded) {
    if (!isTaxExcluded) return '税込';
    if ((taxRate - 0.10).abs() < 0.001) return '10%';
    if ((taxRate - 0.08).abs() < 0.001) return '8%';
    return '対象外';
  }

  /// 📊 閲覧専用 12ヶ月通帳ビュー推移表の算出 (MonthlyPassbookRow)
  List<MonthlyPassbookRow> buildPassbookRows({
    required int fiscalYear,
    required int fiscalEndMonth,
    required double bankOpeningBalance,
    required List<LedgerEntry> allEntries,
  }) {
    final startMonth = (fiscalEndMonth % 12) + 1;
    final startYear = fiscalYear;

    final rows = <MonthlyPassbookRow>[];
    double runningBalance = bankOpeningBalance;
    for (int i = 0; i < 12; i++) {
      final targetDate = DateTime(startYear, startMonth + i, 1);
      final y = targetDate.year;
      final m = targetDate.month;

      double deposits = 0.0;
      double withdrawals = 0.0;

      for (final e in allEntries) {
        if (e.date.year == y && e.date.month == m) {
          if (e.debitAccount == '普通預金') deposits += e.debitAmount;
          if (e.creditAccount == '普通預金') withdrawals += e.creditAmount;
        }
      }

      final closing = runningBalance + deposits - withdrawals;
      rows.add(
        MonthlyPassbookRow(
          year: y,
          month: m,
          openingBalance: runningBalance,
          depositTotal: deposits,
          withdrawalTotal: withdrawals,
          closingBalance: closing,
        ),
      );
      runningBalance = closing;
    }
    return rows;
  }

  /// 📊 損益計算書 (PL) ＆ 貸借対照表 (BS) 集計 ＆ 翌期繰越残高生成
  FinancialStatements buildFinancialStatements({
    required int fiscalYear,
    required FiscalYearOpeningBalance opening,
    required List<LedgerEntry> periodEntries,
    required bool isCorporate,
  }) {
    double salesTotal = 0.0;
    double payrollTotal = 0.0;
    double nonOperatingNet = 0.0;
    double corporateTaxes = 0.0;
    final expenseBreakdown = <String, double>{};

    double bank = opening.bankOpeningBalance;
    double ar = opening.accountsReceivable;
    double prepaidTax = opening.prepaidTax;
    double prepaidConsumptionTax = 0.0;
    double ap = opening.accountsPayable;
    double officerLoan = opening.officerLoan;
    double unearned = opening.unearnedRevenue;
    double deposits = opening.depositsReceived;
    double receivedConsumptionTax = 0.0;
    final capitalStock = opening.capitalStock;
    final retainedOrCapital = opening.retainedEarningsOrProprietorCapital;

    void applyAccountDelta(String account, double delta) {
      switch (account) {
        case '普通預金':
          bank += delta;
          break;
        case '売掛金':
          ar += delta;
          break;
        case '仮払税金':
        case '仮払法人税等':
          prepaidTax += delta;
          break;
        case '仮払消費税':
          prepaidConsumptionTax += delta;
          break;
        case '未払金':
        case '未払法人税等':
        case '未払消費税等':
          ap -= delta;
          break;
        case '役員借入金':
        case '事業主借':
          officerLoan -= delta;
          break;
        case '前受金':
          unearned -= delta;
          break;
        case '預り金':
          deposits -= delta;
          break;
        case '仮受消費税':
          receivedConsumptionTax -= delta;
          break;
        case '事業主貸':
          prepaidTax += delta;
          break;
        case '売上高':
        case '売上値引高':
          salesTotal -= delta;
          break;
        case '役員報酬':
        case '給料手当':
        case '役員賞与':
        case '賞与手当':
          payrollTotal += delta;
          break;
        case '受取利息':
        case '為替差益':
        case '雑収入':
        case '為替差損':
        case '貸倒損失':
        case '雑損失':
          nonOperatingNet -= delta;
          break;
        case '法人税、住民税及び事業税':
          corporateTaxes += delta;
          break;
        default:
          expenseBreakdown[account] =
              (expenseBreakdown[account] ?? 0.0) + delta;
          break;
      }
    }

    for (final e in periodEntries) {
      applyAccountDelta(e.debitAccount, e.debitAmount);
      applyAccountDelta(e.creditAccount, -e.creditAmount);
    }

    final totalExpenses = expenseBreakdown.values.fold(0.0, (s, v) => s + v);
    final netIncome =
        salesTotal -
        totalExpenses -
        payrollTotal +
        nonOperatingNet -
        corporateTaxes;

    final bsAssets = <String, double>{
      '普通預金': bank,
      if (ar.abs() > 0.01) '売掛金': ar,
      if (prepaidTax.abs() > 0.01) (isCorporate ? '仮払税金' : '事業主貸'): prepaidTax,
      if (prepaidConsumptionTax.abs() > 0.01) '仮払消費税': prepaidConsumptionTax,
    };

    final bsLiabilities = <String, double>{
      if (ap.abs() > 0.01) '未払金': ap,
      if (officerLoan.abs() > 0.01)
        (isCorporate ? '役員借入金' : '事業主借'): officerLoan,
      if (unearned.abs() > 0.01) '前受金': unearned,
      if (deposits.abs() > 0.01) '預り金': deposits,
      if (receivedConsumptionTax.abs() > 0.01) '仮受消費税': receivedConsumptionTax,
    };

    final bsEquity = <String, double>{
      if (isCorporate && capitalStock.abs() > 0.01) '資本金': capitalStock,
      (isCorporate ? '繰越利益剰余金' : '元入金'): retainedOrCapital,
      '当期純利益': netIncome,
    };

    final totalAssets = bsAssets.values.fold(0.0, (s, v) => s + v);
    final totalLiabilitiesAndEquity =
        bsLiabilities.values.fold(0.0, (s, v) => s + v) +
        bsEquity.values.fold(0.0, (s, v) => s + v);

    // 未精算消費税（仮受消費税 - 仮払消費税）の自動相殺・翌期繰越
    final netConsumptionTax = receivedConsumptionTax - prepaidConsumptionTax;
    final nextAccountsPayable = netConsumptionTax > 0
        ? ap + netConsumptionTax
        : ap;
    final nextPrepaidTax = netConsumptionTax < 0
        ? prepaidTax + netConsumptionTax.abs()
        : prepaidTax;

    final nextOpening = FiscalYearOpeningBalance(
      fiscalYear: fiscalYear + 1,
      bankOpeningBalance: bank,
      accountsReceivable: ar,
      prepaidTax: nextPrepaidTax,
      accountsPayable: nextAccountsPayable,
      officerLoan: officerLoan,
      unearnedRevenue: unearned,
      depositsReceived: deposits,
      capitalStock: capitalStock,
      isAutoCarriedOver: true,
    );

    return FinancialStatements(
      totalSales: salesTotal,
      totalExpenses: totalExpenses,
      totalPayroll: payrollTotal,
      nonOperatingNet: nonOperatingNet,
      corporateTaxes: corporateTaxes,
      netIncome: netIncome,
      plExpenseBreakdown: expenseBreakdown,
      bsAssets: bsAssets,
      bsLiabilities: bsLiabilities,
      bsEquity: bsEquity,
      totalAssets: totalAssets,
      totalLiabilitiesAndEquity: totalLiabilitiesAndEquity,
      nextYearOpeningBalance: nextOpening,
    );
  }

  /// 📤 外部会計ソフト互換 CSV 文字列生成（弥生・freee・MF・汎用対応）
  String generateExportCsv({
    required List<LedgerEntry> entries,
    required AccountingExportFormat format,
  }) {
    final df = DateFormat('yyyy/MM/dd');
    final buf = StringBuffer();

    switch (format) {
      case AccountingExportFormat.yayoi:
        buf.writeln(
          '識別フラグ,伝票No,決算,取引日付,借方勘定科目,借方補助科目,借方税区分,借方金額,貸方勘定科目,貸方補助科目,貸方税区分,貸方金額,摘要',
        );
        for (int i = 0; i < entries.length; i++) {
          final e = entries[i];
          buf.writeln(
            '2000,${i + 1},,${df.format(e.date)},${e.debitAccount},,${e.taxCategory},${e.debitAmount.round()},${e.creditAccount},,${e.taxCategory},${e.creditAmount.round()},"${e.description.replaceAll('"', '""')}"',
          );
        }
        break;
      case AccountingExportFormat.freee:
        buf.writeln('収支区分,管理番号,発生日,決済期日,取引先,勘定科目,税区分,金額,税計算区分,税額,備考');
        for (final e in entries) {
          buf.writeln(
            '振替,${e.id},${df.format(e.date)},,,${e.debitAccount},${e.taxCategory},${e.debitAmount.round()},内税,0,"${e.creditAccount} / ${e.description.replaceAll('"', '""')}"',
          );
        }
        break;
      case AccountingExportFormat.moneyForward:
        buf.writeln(
          '取引No,取引日,借方勘定科目,借方補助科目,借方税区分,借方金額(円),貸方勘定科目,借方補助科目,貸方税区分,貸方金額(円),摘要',
        );
        for (int i = 0; i < entries.length; i++) {
          final e = entries[i];
          buf.writeln(
            '${i + 1},${df.format(e.date)},${e.debitAccount},,${e.taxCategory},${e.debitAmount.round()},${e.creditAccount},,${e.taxCategory},${e.creditAmount.round()},"${e.description.replaceAll('"', '""')}"',
          );
        }
        break;
      case AccountingExportFormat.generic:
        buf.writeln('日付,借方科目,借方金額,貸方科目,貸方金額,摘要,税区分,発生元');
        for (final e in entries) {
          buf.writeln(
            '${df.format(e.date)},${e.debitAccount},${e.debitAmount.round()},${e.creditAccount},${e.creditAmount.round()},"${e.description.replaceAll('"', '""')}",${e.taxCategory},${e.sourceModule}',
          );
        }
        break;
    }
    return buf.toString();
  }
}
