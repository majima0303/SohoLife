import 'package:image_picker/image_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/vault/receipt_storage_repository.dart';
import '../../core/widgets/soho_common_widgets.dart';
import '../settings/settings_provider.dart';
import 'year_end_tax_calculator.dart';
import 'year_end_tax_model.dart';
import 'year_end_tax_provider.dart';

/// 📑 年末調整 源泉徴収簿・控除証明書入力シート (`YearEndTaxEditSheet`)
class YearEndTaxEditSheet extends ConsumerStatefulWidget {
  final YearEndTaxRecord record;
  const YearEndTaxEditSheet({super.key, required this.record});

  @override
  ConsumerState<YearEndTaxEditSheet> createState() =>
      _YearEndTaxEditSheetState();
}

class _YearEndTaxEditSheetState extends ConsumerState<YearEndTaxEditSheet> {
  late YearEndTaxRecord _draft;

  late final TextEditingController _otherIncomeCtrl;
  late final TextEditingController _spouseIncomeCtrl;
  late final TextEditingController _specialRelIncomeCtrl;
  late final TextEditingController _otherSocialCtrl;
  late final TextEditingController _idecoCtrl;
  late final TextEditingController _newGenLifeCtrl;
  late final TextEditingController _oldGenLifeCtrl;
  late final TextEditingController _medLifeCtrl;
  late final TextEditingController _newPenLifeCtrl;
  late final TextEditingController _oldPenLifeCtrl;
  late final TextEditingController _eqInsCtrl;
  late final TextEditingController _oldLongInsCtrl;
  late final TextEditingController _loanBalanceCtrl;
  late final TextEditingController _loanLimitCtrl;
  late final TextEditingController _prevPayerCtrl;
  late final TextEditingController _prevGrossCtrl;
  late final TextEditingController _prevSocialCtrl;
  late final TextEditingController _prevTaxCtrl;
  late final TextEditingController _memoCtrl;

  @override
  void initState() {
    super.initState();
    _draft = widget.record;
    _otherIncomeCtrl = _numCtrl(_draft.otherIncomeEstimate);
    _spouseIncomeCtrl = _numCtrl(_draft.spouseEstimatedIncome);
    _specialRelIncomeCtrl = _numCtrl(_draft.specialRelativeTotalIncome);
    _otherSocialCtrl = _numCtrl(_draft.otherSocialInsurancePaid);
    _idecoCtrl = _numCtrl(_draft.idecoPaid);
    _newGenLifeCtrl = _numCtrl(_draft.generalLifeInsurancePaid);
    _oldGenLifeCtrl = _numCtrl(_draft.oldGeneralLifeInsurancePaid);
    _medLifeCtrl = _numCtrl(_draft.medicalCareInsurancePaid);
    _newPenLifeCtrl = _numCtrl(_draft.pensionInsurancePaid);
    _oldPenLifeCtrl = _numCtrl(_draft.oldPensionInsurancePaid);
    _eqInsCtrl = _numCtrl(_draft.earthquakeInsurancePaid);
    _oldLongInsCtrl = _numCtrl(_draft.oldLongTermDamageInsurancePaid);
    _loanBalanceCtrl = _numCtrl(_draft.housingLoanYearEndBalance);
    _loanLimitCtrl = _numCtrl(_draft.housingLoanDeductionLimit);
    _prevPayerCtrl = TextEditingController(
      text: _draft.previousJobPayerName ?? '',
    );
    _prevGrossCtrl = _numCtrl(_draft.previousJobGrossIncome);
    _prevSocialCtrl = _numCtrl(_draft.previousJobSocialInsurance);
    _prevTaxCtrl = _numCtrl(_draft.previousJobWithheldTax);
    _memoCtrl = TextEditingController(text: _draft.memo ?? '');
  }

  TextEditingController _numCtrl(double val) =>
      TextEditingController(text: val > 0 ? CurrencyFormatter.format(val) : '');

  void _recalculate() {
    setState(() {
      _draft = YearEndTaxCalculator.calculate(
        _draft.copyWith(
          otherIncomeEstimate: CurrencyFormatter.parse(_otherIncomeCtrl.text),
          spouseEstimatedIncome: CurrencyFormatter.parse(
            _spouseIncomeCtrl.text,
          ),
          specialRelativeTotalIncome: CurrencyFormatter.parse(
            _specialRelIncomeCtrl.text,
          ),
          otherSocialInsurancePaid: CurrencyFormatter.parse(
            _otherSocialCtrl.text,
          ),
          idecoPaid: CurrencyFormatter.parse(_idecoCtrl.text),
          generalLifeInsurancePaid: CurrencyFormatter.parse(
            _newGenLifeCtrl.text,
          ),
          oldGeneralLifeInsurancePaid: CurrencyFormatter.parse(
            _oldGenLifeCtrl.text,
          ),
          medicalCareInsurancePaid: CurrencyFormatter.parse(_medLifeCtrl.text),
          pensionInsurancePaid: CurrencyFormatter.parse(_newPenLifeCtrl.text),
          oldPensionInsurancePaid: CurrencyFormatter.parse(
            _oldPenLifeCtrl.text,
          ),
          earthquakeInsurancePaid: CurrencyFormatter.parse(_eqInsCtrl.text),
          oldLongTermDamageInsurancePaid: CurrencyFormatter.parse(
            _oldLongInsCtrl.text,
          ),
          housingLoanYearEndBalance: CurrencyFormatter.parse(
            _loanBalanceCtrl.text,
          ),
          housingLoanDeductionLimit: CurrencyFormatter.parse(
            _loanLimitCtrl.text,
          ),
          previousJobPayerName: _prevPayerCtrl.text.trim(),
          previousJobGrossIncome: CurrencyFormatter.parse(_prevGrossCtrl.text),
          previousJobSocialInsurance: CurrencyFormatter.parse(
            _prevSocialCtrl.text,
          ),
          previousJobWithheldTax: CurrencyFormatter.parse(_prevTaxCtrl.text),
          memo: _memoCtrl.text.trim(),
        ),
      );
    });
  }

  @override
  void dispose() {
    for (final c in [
      _otherIncomeCtrl,
      _spouseIncomeCtrl,
      _specialRelIncomeCtrl,
      _otherSocialCtrl,
      _idecoCtrl,
      _newGenLifeCtrl,
      _oldGenLifeCtrl,
      _medLifeCtrl,
      _newPenLifeCtrl,
      _oldPenLifeCtrl,
      _eqInsCtrl,
      _oldLongInsCtrl,
      _loanBalanceCtrl,
      _loanLimitCtrl,
      _prevPayerCtrl,
      _prevGrossCtrl,
      _prevSocialCtrl,
      _prevTaxCtrl,
      _memoCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _attachCertificate() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();

    final appSettings = ref.read(settingsProvider);
    final repo = ref.read(receiptStorageRepositoryProvider);
    final blobId =
        'yet_${_draft.yearKey}_${DateTime.now().millisecondsSinceEpoch}_${picked.name}';
    await repo.saveBinary(
      tenantId: appSettings.tenantId,
      blobId: blobId,
      bytes: bytes,
    );
    if (!mounted) return;
    setState(() {
      _draft = _draft.copyWith(
        certificateImageIds: [..._draft.certificateImageIds, blobId],
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final appSettings = ref.watch(settingsProvider);
    final palette = AppThemePalette.of(context, appSettings.themeMode);
    final isRefund = _draft.adjustmentAmount >= 0;

    return SohoGlassBottomSheet(
      palette: palette,
      title: '${_draft.yearKey}年分 源泉徴収簿・控除入力',
      bottomBar: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () async {
                await ref.read(yearEndTaxProvider.notifier).saveDraft(_draft);
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text(
                '下書き保存',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.flightOrange,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: const Icon(Icons.check_circle_outline, size: 18),
              label: const Text(
                '入力完了・提出（承認待ちへ）',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              onPressed: () async {
                await ref
                    .read(yearEndTaxProvider.notifier)
                    .submitForApproval(_draft);
                if (context.mounted) Navigator.pop(context);
              },
            ),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // リアルタイム試算カード
          SohoGroupedCard(
            palette: palette,
            borderColor: AppColors.flightOrange,
            borderWidth: 1.2,
            child: Column(
              children: [
                SohoKeyValueRow(
                  palette: palette,
                  label: '年調年税額（適用税制 ${_draft.appliedTaxRuleVersion}）',
                  amount: _draft.calculatedAnnualTax,
                ),
                SohoKeyValueRow(
                  palette: palette,
                  label: isRefund ? '源泉徴収 超過還付見込' : '源泉徴収 不足追加徴収見込',
                  amount: _draft.adjustmentAmount,
                  isEmphasized: true,
                  showPlusSign: true,
                  valueColor: isRefund
                      ? AppColors.successGreen
                      : AppColors.errorRed,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SohoSectionHeader(
            palette: palette,
            title: '1. 本人属性・配偶者・扶養親族（源泉徴収簿欄）',
          ),
          SohoGroupedCard(
            palette: palette,
            child: Column(
              children: [
                if (appSettings.dependentsCount !=
                    _draft.calculatedTaxDependentsCount)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: SohoLockBanner(
                      message:
                          '給与設定の扶養親族数（${appSettings.dependentsCount}人）と源泉徴収簿集計（${_draft.calculatedTaxDependentsCount}人）に差異があります。',
                    ),
                  ),
                _dropdownRow<DisabilityCategory>(
                  palette: palette,
                  label: '本人の障害者区分',
                  value: _draft.selfDisability,
                  items: DisabilityCategory.values,
                  itemLabel: (e) => e.label,
                  onChanged: (v) {
                    if (v != null) {
                      _draft = _draft.copyWith(selfDisability: v);
                      _recalculate();
                    }
                  },
                ),
                _switchRow(
                  palette: palette,
                  label: 'ひとり親に該当（控除35万円）',
                  value: _draft.isSingleParent,
                  onChanged: (v) {
                    _draft = _draft.copyWith(
                      isSingleParent: v,
                      isWidow: v ? false : _draft.isWidow,
                    );
                    _recalculate();
                  },
                ),
                _switchRow(
                  palette: palette,
                  label: '寡婦に該当（控除27万円）',
                  value: _draft.isWidow,
                  onChanged: (v) {
                    _draft = _draft.copyWith(
                      isWidow: v,
                      isSingleParent: v ? false : _draft.isSingleParent,
                    );
                    _recalculate();
                  },
                ),
                _switchRow(
                  palette: palette,
                  label: '勤労学生に該当（控除27万円）',
                  value: _draft.isWorkingStudent,
                  onChanged: (v) {
                    _draft = _draft.copyWith(isWorkingStudent: v);
                    _recalculate();
                  },
                ),
                Divider(color: palette.border, height: 14),
                _switchRow(
                  palette: palette,
                  label: '配偶者あり',
                  value: _draft.hasSpouse,
                  onChanged: (v) {
                    _draft = _draft.copyWith(hasSpouse: v);
                    _recalculate();
                  },
                ),
                if (_draft.hasSpouse) ...[
                  _yenField(palette, '配偶者の合計所得見積額', _spouseIncomeCtrl),
                  _switchRow(
                    palette: palette,
                    label: '老人控除対象配偶者（70歳以上）',
                    value: _draft.isElderlySpouse,
                    onChanged: (v) {
                      _draft = _draft.copyWith(isElderlySpouse: v);
                      _recalculate();
                    },
                  ),
                  _dropdownRow<DisabilityCategory>(
                    palette: palette,
                    label: '配偶者の障害者区分',
                    value: _draft.spouseDisability,
                    items: DisabilityCategory.values,
                    itemLabel: (e) => e.label,
                    onChanged: (v) {
                      if (v != null) {
                        _draft = _draft.copyWith(spouseDisability: v);
                        _recalculate();
                      }
                    },
                  ),
                ],
                Divider(color: palette.border, height: 14),
                _stepperRow(
                  palette,
                  '一般扶養親族（16〜18歳 / 23〜69歳）',
                  _draft.generalDependentsCount,
                  (v) => _updateCount(
                    () => _draft = _draft.copyWith(generalDependentsCount: v),
                  ),
                ),
                _stepperRow(
                  palette,
                  '特定扶養親族（19〜22歳・所得58万以下）',
                  _draft.specificDependentsCount,
                  (v) => _updateCount(
                    () => _draft = _draft.copyWith(specificDependentsCount: v),
                  ),
                ),
                _stepperRow(
                  palette,
                  '老人扶養親族（同居老親等・70歳以上）',
                  _draft.cohabitingElderlyDependentsCount,
                  (v) => _updateCount(
                    () => _draft = _draft.copyWith(
                      cohabitingElderlyDependentsCount: v,
                    ),
                  ),
                ),
                _stepperRow(
                  palette,
                  '老人扶養親族（別居その他・70歳以上）',
                  _draft.otherElderlyDependentsCount,
                  (v) => _updateCount(
                    () => _draft = _draft.copyWith(
                      otherElderlyDependentsCount: v,
                    ),
                  ),
                ),
                _stepperRow(
                  palette,
                  '16歳未満年少扶養親族（徴収簿記載用）',
                  _draft.under16DependentsCount,
                  (v) => _updateCount(
                    () => _draft = _draft.copyWith(under16DependentsCount: v),
                  ),
                ),
                _stepperRow(
                  palette,
                  '特定親族特別控除（19〜22歳・58万超〜123万）',
                  _draft.specialRelativeCount,
                  (v) => _updateCount(
                    () => _draft = _draft.copyWith(specialRelativeCount: v),
                  ),
                ),
                if (_draft.specialRelativeCount > 0)
                  _yenField(
                    palette,
                    '特定親族の合計所得見積額（対象者合計）',
                    _specialRelIncomeCtrl,
                  ),
                _stepperRow(
                  palette,
                  '扶養親族の障害者（一般）',
                  _draft.generalDisabledDependentsCount,
                  (v) => _updateCount(
                    () => _draft = _draft.copyWith(
                      generalDisabledDependentsCount: v,
                    ),
                  ),
                ),
                _stepperRow(
                  palette,
                  '扶養親族の障害者（特別）',
                  _draft.specialDisabledDependentsCount,
                  (v) => _updateCount(
                    () => _draft = _draft.copyWith(
                      specialDisabledDependentsCount: v,
                    ),
                  ),
                ),
                _stepperRow(
                  palette,
                  '扶養親族の障害者（同居特別）',
                  _draft.cohabitingSpecialDisabledDependentsCount,
                  (v) => _updateCount(
                    () => _draft = _draft.copyWith(
                      cohabitingSpecialDisabledDependentsCount: v,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SohoSectionHeader(palette: palette, title: '2. 保険料控除・iDeCo・給与外社会保険料'),
          SohoGroupedCard(
            palette: palette,
            child: Column(
              children: [
                _yenField(palette, '給与外社会保険料（国民年金・国保等）', _otherSocialCtrl),
                _yenField(palette, '小規模企業共済等掛金（iDeCo等）', _idecoCtrl),
                Divider(color: palette.border, height: 14),
                _yenField(palette, '一般生命保険料（新契約）', _newGenLifeCtrl),
                _yenField(palette, '一般生命保険料（旧契約）', _oldGenLifeCtrl),
                _yenField(palette, '介護医療保険料（新契約）', _medLifeCtrl),
                _yenField(palette, '個人年金保険料（新契約）', _newPenLifeCtrl),
                _yenField(palette, '個人年金保険料（旧契約）', _oldPenLifeCtrl),
                _yenField(palette, '地震保険料', _eqInsCtrl),
                _yenField(palette, '旧長期損害保険料', _oldLongInsCtrl),
              ],
            ),
          ),
          const SizedBox(height: 14),

          SohoSectionHeader(palette: palette, title: '3. 住宅ローン控除 ＆ 前職分源泉徴収票'),
          SohoGroupedCard(
            palette: palette,
            child: Column(
              children: [
                _dropdownRow<HousingLoanCategory>(
                  palette: palette,
                  label: '住宅借入金等特別控除区分',
                  value: _draft.housingLoanCategory,
                  items: HousingLoanCategory.values,
                  itemLabel: (e) => e.label,
                  onChanged: (v) {
                    if (v != null) {
                      _draft = _draft.copyWith(housingLoanCategory: v);
                      _recalculate();
                    }
                  },
                ),
                _yenField(palette, '住宅ローン年末残高', _loanBalanceCtrl),
                _yenField(palette, '住宅ローン控除可能額', _loanLimitCtrl),
                Divider(color: palette.border, height: 14),
                TextField(
                  controller: _prevPayerCtrl,
                  style: TextStyle(color: palette.textPrimary, fontSize: 13),
                  decoration: InputDecoration(
                    labelText: '前職の給与支払者名称（中途入社時のみ）',
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onChanged: (_) => _recalculate(),
                ),
                const SizedBox(height: 8),
                _yenField(palette, '前職 支払金額（税込収入）', _prevGrossCtrl),
                _yenField(palette, '前職 社会保険料等の金額', _prevSocialCtrl),
                _yenField(palette, '前職 源泉徴収税額', _prevTaxCtrl),
                _yenField(palette, '給与以外の合計所得見積額', _otherIncomeCtrl),
                TextField(
                  controller: _memoCtrl,
                  style: TextStyle(color: palette.textPrimary, fontSize: 13),
                  decoration: InputDecoration(
                    labelText: '備考・摘要メモ',
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onChanged: (_) => _recalculate(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          SohoSectionHeader(
            palette: palette,
            title: '4. 控除証明書・前職源泉徴収票の添付（${_draft.certificateImageIds.length}件）',
          ),
          SohoGroupedCard(
            palette: palette,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                OutlinedButton.icon(
                  onPressed: _attachCertificate,
                  icon: const Icon(Icons.upload_file_rounded, size: 18),
                  label: const Text('控除証明書・源泉徴収票を追加（PDF / 画像）'),
                ),
                if (_draft.certificateImageIds.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _draft.certificateImageIds.map((id) {
                      return Chip(
                        label: Text(id, style: const TextStyle(fontSize: 10)),
                        onDeleted: () {
                          setState(() {
                            _draft = _draft.copyWith(
                              certificateImageIds: _draft.certificateImageIds
                                  .where((e) => e != id)
                                  .toList(),
                            );
                          });
                        },
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  void _updateCount(VoidCallback fn) {
    fn();
    _recalculate();
  }

  Widget _switchRow({
    required AppThemePalette palette,
    required String label,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: palette.textPrimary, fontSize: 12.5),
            ),
          ),
          CupertinoSwitch(
            value: value,
            activeTrackColor: AppColors.flightOrange,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  Widget _yenField(
    AppThemePalette palette,
    String label,
    TextEditingController controller,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: palette.textSecondary, fontSize: 12),
            ),
          ),
          SizedBox(
            width: 140,
            child: TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              inputFormatters: [CurrencyFormatter.inputFormatter()],
              textAlign: TextAlign.right,
              style: TextStyle(
                color: palette.textPrimary,
                fontFamily: 'Monospace',
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
              decoration: InputDecoration(
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 7,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onChanged: (_) => _recalculate(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _stepperRow(
    AppThemePalette palette,
    String label,
    int value,
    ValueChanged<int> onChanged,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: palette.textPrimary, fontSize: 12),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.remove_circle_outline, size: 19),
            onPressed: value > 0 ? () => onChanged(value - 1) : null,
          ),
          SizedBox(
            width: 24,
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: palette.textPrimary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.add_circle_outline, size: 19),
            onPressed: () => onChanged(value + 1),
          ),
        ],
      ),
    );
  }

  Widget _dropdownRow<T>({
    required AppThemePalette palette,
    required String label,
    required T value,
    required List<T> items,
    required String Function(T) itemLabel,
    required ValueChanged<T?> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: DropdownButtonFormField<T>(
        value: value,
        dropdownColor: palette.card,
        style: TextStyle(color: palette.textPrimary, fontSize: 12.5),
        decoration: InputDecoration(
          labelText: label,
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        ),
        items: items
            .map(
              (e) => DropdownMenuItem<T>(value: e, child: Text(itemLabel(e))),
            )
            .toList(),
        onChanged: onChanged,
      ),
    );
  }
}
