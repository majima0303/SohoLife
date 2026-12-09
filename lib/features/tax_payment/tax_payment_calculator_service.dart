import 'dart:math' as math;

import '../../core/utils/business_day_helper.dart';
import '../../core/utils/record_helper.dart';
import '../../core/utils/tax_rounding_helper.dart';
import '../accounting/accounting_model.dart';
import '../payroll/payroll_model.dart';
import '../year_end_tax/year_end_tax_model.dart';
import 'tax_payment_model.dart';

/// 🏛️ 納税スケジュール生成・2段階税率仮算出・前年中間判定エンジン (`TaxCalculationService`)
class TaxCalculationService {
  const TaxCalculationService();

  /// 1人法人モード：年800万円境界2段階税率による法人税・地方法人税仮算出（100円未満切捨）
  double calcCorporateTax({
    required double taxableIncome,
    required TaxPaymentSettings settings,
  }) {
    if (taxableIncome <= 0) return 0.0;
    final under8M = math.min(taxableIncome, 8000000.0);
    final over8M = math.max(0.0, taxableIncome - 8000000.0);

    final corpTax =
        under8M * (settings.corporateTaxRateUnder8M / 100.0) +
        over8M * (settings.corporateTaxRateOver8M / 100.0);
    final localCorpTax = corpTax * 0.103; // 地方法人税 10.3%
    return TaxRoundingHelper.floorToUnit(corpTax + localCorpTax, 100);
  }

  /// 1人法人モード：法人住民税（法人税割＋均等割）・法人事業税・特別法人事業税仮算出
  double calcCorporateInhabitantAndEnterpriseTax({
    required double taxableIncome,
    required TaxPaymentSettings settings,
  }) {
    final equalization = settings.corporateEqualizationTax;
    if (taxableIncome <= 0) return equalization;

    final under8M = math.min(taxableIncome, 8000000.0);
    final over8M = math.max(0.0, taxableIncome - 8000000.0);
    final corpTaxBase =
        under8M * (settings.corporateTaxRateUnder8M / 100.0) +
        over8M * (settings.corporateTaxRateOver8M / 100.0);

    // 法人住民税（法人税割）
    final inhabitantTaxPortion =
        corpTaxBase * (settings.corporateInhabitantTaxRate / 100.0);

    // 法人事業税（所得割 3段階）
    final tier1 = math.min(taxableIncome, 4000000.0) * 0.035;
    final tier2 =
        math.min(math.max(0.0, taxableIncome - 4000000.0), 4000000.0) * 0.053;
    final tier3 = math.max(0.0, taxableIncome - 8000000.0) * 0.070;
    final enterpriseTax = tier1 + tier2 + tier3;

    // 特別法人事業税（事業税の 37.0%）
    final specialEnterpriseTax = enterpriseTax * 0.37;

    final incomeLinkedTax = TaxRoundingHelper.floorToUnit(
      inhabitantTaxPortion + enterpriseTax + specialEnterpriseTax,
      100,
    );
    return incomeLinkedTax + equalization;
  }

  /// 個人事業主モード：超過累進税率＋復興特別所得税2.1%による申告所得税仮算出（100円未満切捨）
  double calcPersonalIncomeTax({
    required double businessProfit,
    required TaxPaymentSettings settings,
  }) {
    const basicDeduction = 480000.0; // 基礎控除
    final taxable = math.max(
      0.0,
      businessProfit - settings.personalBlueReturnDeduction - basicDeduction,
    );
    final roundedBase = TaxRoundingHelper.floorToUnit(taxable, 1000);
    if (roundedBase <= 0) return 0.0;

    double tax;
    if (roundedBase <= 1949000) {
      tax = roundedBase * 0.05;
    } else if (roundedBase <= 3299000) {
      tax = roundedBase * 0.10 - 97500;
    } else if (roundedBase <= 6949000) {
      tax = roundedBase * 0.20 - 427500;
    } else if (roundedBase <= 8999000) {
      tax = roundedBase * 0.23 - 636000;
    } else if (roundedBase <= 17999000) {
      tax = roundedBase * 0.33 - 1536000;
    } else if (roundedBase <= 39999000) {
      tax = roundedBase * 0.40 - 2796000;
    } else {
      tax = roundedBase * 0.45 - 4796000;
    }

    final withReconstruction = tax * 1.021; // 復興特別所得税 2.1%
    return TaxRoundingHelper.floorToUnit(withReconstruction, 100);
  }

  /// 個人事業主モード：個人事業税仮算出（事業主控除290万円・設定税率・100円未満切捨）
  double calcPersonalBusinessTax({
    required double businessProfit,
    required TaxPaymentSettings settings,
  }) {
    final taxable = math.max(0.0, businessProfit - 2900000.0);
    if (taxable <= 0) return 0.0;
    final rate = settings.personalBusinessTaxRate / 100.0;
    return TaxRoundingHelper.floorToUnit(taxable * rate, 100);
  }

  /// 消費税仮算出（免税 / 2割特例 / 簡易課税 / 本則課税対応・100円未満切捨）
  double calcConsumptionTax({
    required TaxableBusinessType taxableType,
    required bool isEffectiveTaxable,
    required double receivedConsumptionTax,
    required double paidConsumptionTax,
    required TaxPaymentSettings settings,
  }) {
    if (!isEffectiveTaxable || taxableType == TaxableBusinessType.exempt) {
      return 0.0;
    }
    if (receivedConsumptionTax <= 0) return 0.0;

    double rawTax;
    if (taxableType == TaxableBusinessType.twentyPercentSpecial) {
      rawTax = receivedConsumptionTax * 0.20;
    } else if (taxableType == TaxableBusinessType.simplified) {
      final deemedRate = (settings.simplifiedConsumptionRatio / 100.0).clamp(
        0.0,
        1.0,
      );
      rawTax = receivedConsumptionTax * (1.0 - deemedRate);
    } else {
      rawTax = math.max(0.0, receivedConsumptionTax - paidConsumptionTax);
    }
    return TaxRoundingHelper.floorToUnit(rawTax, 100);
  }

  /// 給与明細＋年末調整確定実績からの期間内源泉徴収預り金集計
  double sumWithholdingTaxForRange({
    required List<PayrollRecord> payrollRecords,
    required List<YearEndTaxRecord> yearEndTaxRecords,
    required DateTime start,
    required DateTime end,
  }) {
    double total = 0.0;
    final reflectedYears = <String>{};

    for (final p in payrollRecords) {
      if (p.isDeleted || p.payrollStatus != PayrollStatus.paid) continue;
      if (p.scheduledPayDate.isBefore(start) ||
          p.scheduledPayDate.isAfter(end)) {
        continue;
      }
      total += (p.incomeTax - p.yearEndTaxAdjustment);
      if (p.yearEndTaxAdjustment != 0) {
        reflectedYears.add(p.monthKey.substring(0, 4));
      }
    }

    // 年末調整モジュール確定済（completed）で給与未反映の過不足額（+還付/-徴収）を加減算
    for (final y in yearEndTaxRecords) {
      if (y.isDeleted || !y.isCompleted) continue;
      final yearNum = int.tryParse(y.yearKey);
      if (yearNum == null) continue;
      final reflectDate =
          y.targetMonth == TaxAdjustmentTargetMonth.decemberPayroll
          ? DateTime(yearNum, 12, 25)
          : DateTime(yearNum + 1, 1, 25);
      if (reflectDate.isBefore(start) || reflectDate.isAfter(end)) continue;

      final unreflectedDelta = y.adjustmentAmount - y.alreadyReflectedAmount;
      if (unreflectedDelta != 0) {
        total -= unreflectedDelta;
      }
    }
    return math.max(0.0, total);
  }

  /// 事業年度開始日・決算期末日の算出（例: 2026年度・3月決算 -> 2026/04/01 〜 2027/03/31）
  ({DateTime start, DateTime end}) resolveFiscalYearDates({
    required int fiscalYear,
    required int fiscalEndMonth,
  }) {
    final startMonth = (fiscalEndMonth % 12) + 1;
    final start = DateTime(fiscalYear, startMonth, 1);
    final end = DateTime(fiscalYear, startMonth + 12, 0);
    return (start: start, end: end);
  }

  /// 指定年度の納付スケジュール一式を自動生成（既存入力値を維持しつつ試算額を最新更新）
  List<TaxPaymentRecord> generateOrSyncSchedulesForYear({
    required int fiscalYear,
    required bool isCorporate,
    required int fiscalEndMonth,
    required TaxPaymentSettings settings,
    required List<TaxPaymentRecord> existingRecords,
    required FinancialStatements statements,
    required TaxableBusinessType taxableType,
    required bool isEffectiveTaxable,
    required List<PayrollRecord> payrollRecords,
    List<YearEndTaxRecord> yearEndTaxRecords = const [],
  }) {
    final prefix = settings.autoPrefix.endsWith('-')
        ? settings.autoPrefix
        : '${settings.autoPrefix}-';
    final existingMap = <String, TaxPaymentRecord>{};
    for (final r in existingRecords) {
      if (!r.isDeleted && r.targetFiscalYear == fiscalYear) {
        final key =
            '${r.taxCategory.code}_${r.paymentType.code}_${r.targetPeriod}';
        existingMap[key] = r;
      }
    }

    double prevConfirmed(TaxCategory cat) {
      double sum = 0.0;
      for (final r in existingRecords) {
        if (!r.isDeleted &&
            r.targetFiscalYear == fiscalYear - 1 &&
            r.paymentType == TaxPaymentType.finalReturn &&
            r.taxCategory == cat &&
            r.isTaxConfirmed) {
          sum += r.annualConfirmedTax > 0
              ? r.annualConfirmedTax
              : r.actualTaxAmount;
        }
      }
      return sum;
    }

    double paidInterimAmount(TaxCategory cat) {
      double sum = 0.0;
      for (final r in existingRecords) {
        if (!r.isDeleted &&
            r.targetFiscalYear == fiscalYear &&
            r.paymentType == TaxPaymentType.interim &&
            r.taxCategory == cat &&
            r.isApplicable &&
            r.isPaid) {
          sum += r.actualTaxAmount;
        }
      }
      return sum;
    }

    final effectiveEndMonth = isCorporate ? fiscalEndMonth : 12;
    final fyDates = resolveFiscalYearDates(
      fiscalYear: fiscalYear,
      fiscalEndMonth: effectiveEndMonth,
    );
    final taxableIncome = math.max(0.0, statements.netIncome);
    final receivedTax = statements.bsLiabilities['仮受消費税'] ?? 0.0;
    final paidTax = statements.bsAssets['仮払消費税'] ?? 0.0;

    final estConsumptionTax = calcConsumptionTax(
      taxableType: taxableType,
      isEffectiveTaxable: isEffectiveTaxable,
      receivedConsumptionTax: receivedTax,
      paidConsumptionTax: paidTax,
      settings: settings,
    );

    final generated = <TaxPaymentRecord>[];
    int seq = 1;

    TaxPaymentRecord buildOrMerge({
      required TaxCategory category,
      required TaxPaymentType type,
      required String periodLabel,
      required DateTime rawDueDate,
      DateTime? closingDate,
      required bool defaultApplicable,
      required double estimatedAmount,
    }) {
      final adjustedDue = BusinessDayHelper.adjustForward(rawDueDate);
      final key = '${category.code}_${type.code}_$periodLabel';
      final prev = existingMap[key];
      final code =
          prev?.displayCode ??
          RecordHelper.generateMasterDisplayCode(
            prefix: '$prefix$fiscalYear-',
            sequenceNumber: seq,
          );
      seq++;
      if (prev != null) {
        final interimDeducted = type == TaxPaymentType.finalReturn
            ? paidInterimAmount(category)
            : 0.0;
        final updatedActual = prev.isTaxConfirmed
            ? (type == TaxPaymentType.finalReturn
                  ? math.max(0.0, prev.annualConfirmedTax - interimDeducted)
                  : prev.actualTaxAmount)
            : prev.actualTaxAmount;

        return prev.copyWith(
          dueDate: adjustedDue,
          fiscalClosingDate: closingDate ?? prev.fiscalClosingDate,
          estimatedTaxAmount: estimatedAmount,
          interimDeductedTax: interimDeducted,
          actualTaxAmount: updatedActual,
        );
      }

      return TaxPaymentRecord(
        id: RecordHelper.generateRecordId('tax'),
        displayCode: code,
        targetFiscalYear: fiscalYear,
        taxCategory: category,
        paymentType: type,
        isApplicable: defaultApplicable,
        targetPeriod: periodLabel,
        dueDate: adjustedDue,
        fiscalClosingDate: closingDate,
        estimatedTaxAmount: estimatedAmount,
      );
    }

    if (isCorporate) {
      final interimDue = DateTime(
        fyDates.start.year,
        fyDates.start.month + 8,
        0,
      );
      final finalDue = DateTime(fyDates.end.year, fyDates.end.month + 3, 0);

      final prevCorp = prevConfirmed(TaxCategory.corporateTax);
      final hasCorpInterim = prevCorp > settings.corporateInterimThreshold;
      final estCorpInterim = hasCorpInterim
          ? TaxRoundingHelper.floorToUnit(prevCorp / 2.0, 100)
          : 0.0;
      generated.add(
        buildOrMerge(
          category: TaxCategory.corporateTax,
          type: TaxPaymentType.interim,
          periodLabel: '$fiscalYear年度 中間納付',
          rawDueDate: interimDue,
          defaultApplicable: hasCorpInterim,
          estimatedAmount: estCorpInterim,
        ),
      );
      generated.add(
        buildOrMerge(
          category: TaxCategory.corporateTax,
          type: TaxPaymentType.finalReturn,
          periodLabel: '$fiscalYear年度 期末確定申告',
          rawDueDate: finalDue,
          closingDate: fyDates.end,
          defaultApplicable: true,
          estimatedAmount: calcCorporateTax(
            taxableIncome: taxableIncome,
            settings: settings,
          ),
        ),
      );

      final prevInhab = prevConfirmed(TaxCategory.corporateInhabitantTax);
      final estInhabInterim = hasCorpInterim
          ? TaxRoundingHelper.floorToUnit(prevInhab / 2.0, 100)
          : 0.0;
      generated.add(
        buildOrMerge(
          category: TaxCategory.corporateInhabitantTax,
          type: TaxPaymentType.interim,
          periodLabel: '$fiscalYear年度 中間納付',
          rawDueDate: interimDue,
          defaultApplicable: hasCorpInterim,
          estimatedAmount: estInhabInterim,
        ),
      );
      generated.add(
        buildOrMerge(
          category: TaxCategory.corporateInhabitantTax,
          type: TaxPaymentType.finalReturn,
          periodLabel: '$fiscalYear年度 期末確定申告',
          rawDueDate: finalDue,
          closingDate: fyDates.end,
          defaultApplicable: true,
          estimatedAmount: calcCorporateInhabitantAndEnterpriseTax(
            taxableIncome: taxableIncome,
            settings: settings,
          ),
        ),
      );

      final prevCons = prevConfirmed(TaxCategory.consumptionTax);
      final hasConsInterim = isEffectiveTaxable && prevCons > 480000.0;
      final estConsInterim = hasConsInterim
          ? TaxRoundingHelper.floorToUnit(prevCons / 2.0, 100)
          : 0.0;
      generated.add(
        buildOrMerge(
          category: TaxCategory.consumptionTax,
          type: TaxPaymentType.interim,
          periodLabel: '$fiscalYear年度 中間納付',
          rawDueDate: interimDue,
          defaultApplicable: hasConsInterim,
          estimatedAmount: estConsInterim,
        ),
      );
      generated.add(
        buildOrMerge(
          category: TaxCategory.consumptionTax,
          type: TaxPaymentType.finalReturn,
          periodLabel: '$fiscalYear年度 期末確定申告',
          rawDueDate: finalDue,
          closingDate: fyDates.end,
          defaultApplicable: isEffectiveTaxable,
          estimatedAmount: estConsumptionTax,
        ),
      );

      if (settings.isSpecialWithholdingProvision) {
        generated.add(
          buildOrMerge(
            category: TaxCategory.withholdingIncomeTax,
            type: TaxPaymentType.periodic,
            periodLabel: '$fiscalYear年 上期納期特例 (1〜6月分)',
            rawDueDate: DateTime(fiscalYear, 7, 10),
            defaultApplicable: true,
            estimatedAmount: sumWithholdingTaxForRange(
              payrollRecords: payrollRecords,
              yearEndTaxRecords: yearEndTaxRecords,
              start: DateTime(fiscalYear, 1, 1),
              end: DateTime(fiscalYear, 6, 30),
            ),
          ),
        );
        generated.add(
          buildOrMerge(
            category: TaxCategory.withholdingIncomeTax,
            type: TaxPaymentType.periodic,
            periodLabel: '$fiscalYear年 下期納期特例 (7〜12月分)',
            rawDueDate: DateTime(fiscalYear + 1, 1, 20),
            defaultApplicable: true,
            estimatedAmount: sumWithholdingTaxForRange(
              payrollRecords: payrollRecords,
              yearEndTaxRecords: yearEndTaxRecords,
              start: DateTime(fiscalYear, 7, 1),
              end: DateTime(fiscalYear, 12, 31),
            ),
          ),
        );
      } else {
        for (int i = 0; i < 12; i++) {
          final mStart = DateTime(
            fyDates.start.year,
            fyDates.start.month + i,
            1,
          );
          final mEnd = DateTime(mStart.year, mStart.month + 1, 0);
          generated.add(
            buildOrMerge(
              category: TaxCategory.withholdingIncomeTax,
              type: TaxPaymentType.periodic,
              periodLabel: '${mStart.year}年${mStart.month}月分 源泉所得税',
              rawDueDate: DateTime(mStart.year, mStart.month + 1, 10),
              defaultApplicable: true,
              estimatedAmount: sumWithholdingTaxForRange(
                payrollRecords: payrollRecords,
                yearEndTaxRecords: yearEndTaxRecords,
                start: mStart,
                end: mEnd,
              ),
            ),
          );
        }
      }
    } else {
      final prevInc = prevConfirmed(TaxCategory.personalIncomeTax);
      final hasEstimatedTax = prevInc >= settings.personalEstimatedTaxThreshold;
      final estInstallment = hasEstimatedTax
          ? TaxRoundingHelper.floorToUnit(prevInc / 3.0, 100)
          : 0.0;

      generated.add(
        buildOrMerge(
          category: TaxCategory.personalIncomeTax,
          type: TaxPaymentType.interim,
          periodLabel: '$fiscalYear年分 予定納税 第1期',
          rawDueDate: DateTime(fiscalYear, 7, 31),
          defaultApplicable: hasEstimatedTax,
          estimatedAmount: estInstallment,
        ),
      );
      generated.add(
        buildOrMerge(
          category: TaxCategory.personalIncomeTax,
          type: TaxPaymentType.interim,
          periodLabel: '$fiscalYear年分 予定納税 第2期',
          rawDueDate: DateTime(fiscalYear, 11, 30),
          defaultApplicable: hasEstimatedTax,
          estimatedAmount: estInstallment,
        ),
      );
      generated.add(
        buildOrMerge(
          category: TaxCategory.personalIncomeTax,
          type: TaxPaymentType.finalReturn,
          periodLabel: '$fiscalYear年分 所得税確定申告',
          rawDueDate: DateTime(fiscalYear + 1, 3, 15),
          closingDate: DateTime(fiscalYear, 12, 31),
          defaultApplicable: true,
          estimatedAmount: calcPersonalIncomeTax(
            businessProfit: taxableIncome,
            settings: settings,
          ),
        ),
      );

      final prevCons = prevConfirmed(TaxCategory.consumptionTax);
      final hasConsInterim = isEffectiveTaxable && prevCons > 480000.0;
      final estConsInterim = hasConsInterim
          ? TaxRoundingHelper.floorToUnit(prevCons / 2.0, 100)
          : 0.0;

      generated.add(
        buildOrMerge(
          category: TaxCategory.consumptionTax,
          type: TaxPaymentType.interim,
          periodLabel: '$fiscalYear年分 消費税中間納付',
          rawDueDate: DateTime(fiscalYear, 8, 31),
          defaultApplicable: hasConsInterim,
          estimatedAmount: estConsInterim,
        ),
      );
      generated.add(
        buildOrMerge(
          category: TaxCategory.consumptionTax,
          type: TaxPaymentType.finalReturn,
          periodLabel: '$fiscalYear年分 消費税確定申告',
          rawDueDate: DateTime(fiscalYear + 1, 3, 31),
          closingDate: DateTime(fiscalYear, 12, 31),
          defaultApplicable: isEffectiveTaxable,
          estimatedAmount: estConsumptionTax,
        ),
      );

      final residentMonths = [
        (y: fiscalYear, m: 6, label: '第1期'),
        (y: fiscalYear, m: 8, label: '第2期'),
        (y: fiscalYear, m: 10, label: '第3期'),
        (y: fiscalYear + 1, m: 1, label: '第4期'),
      ];
      for (final rm in residentMonths) {
        generated.add(
          buildOrMerge(
            category: TaxCategory.personalInhabitantTax,
            type: TaxPaymentType.periodic,
            periodLabel: '$fiscalYear年度 個人住民税 ${rm.label}',
            rawDueDate: DateTime(rm.y, rm.m + 1, 0),
            defaultApplicable: true,
            estimatedAmount: 0.0,
          ),
        );
      }

      final estBizTaxTotal = calcPersonalBusinessTax(
        businessProfit: taxableIncome,
        settings: settings,
      );
      final halfBizTax = TaxRoundingHelper.floorToUnit(
        estBizTaxTotal / 2.0,
        100,
      );
      generated.add(
        buildOrMerge(
          category: TaxCategory.personalBusinessTax,
          type: TaxPaymentType.periodic,
          periodLabel: '$fiscalYear年分 個人事業税 第1期',
          rawDueDate: DateTime(fiscalYear, 8, 31),
          defaultApplicable: estBizTaxTotal > 0,
          estimatedAmount: halfBizTax,
        ),
      );
      generated.add(
        buildOrMerge(
          category: TaxCategory.personalBusinessTax,
          type: TaxPaymentType.periodic,
          periodLabel: '$fiscalYear年分 個人事業税 第2期',
          rawDueDate: DateTime(fiscalYear, 11, 30),
          defaultApplicable: estBizTaxTotal > 0,
          estimatedAmount: estBizTaxTotal - halfBizTax,
        ),
      );
    }

    generated.sort((a, b) => a.dueDate.compareTo(b.dueDate));
    return generated;
  }
}
