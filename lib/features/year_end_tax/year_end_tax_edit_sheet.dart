// ==========================================
// FILE: lib/features/year_end_tax/year_end_tax_edit_sheet.dart (1/8)
// ==========================================
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/theme/soho_theme_extension.dart';
import '../../core/utils/soho_domain_guard.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/record_helper.dart';
import '../../core/vault/receipt_storage_repository.dart';
import '../../core/widgets/soho_confirm_delete_dialog.dart';
import '../../core/widgets/soho_responsive_widgets.dart';
import '../settings/settings_provider.dart';
import 'year_end_tax_detail_page.dart';
import 'year_end_tax_model.dart';
import 'year_end_tax_provider.dart';

class YearEndTaxEditSheet extends ConsumerStatefulWidget {
  final YearEndTaxRecord record;
  final bool forceReadOnly;

  const YearEndTaxEditSheet({
    super.key,
    required this.record,
    this.forceReadOnly = false,
  });

  @override
  ConsumerState<YearEndTaxEditSheet> createState() =>
      _YearEndTaxEditSheetState();
}

class _YearEndTaxEditSheetState extends ConsumerState<YearEndTaxEditSheet> {
  final _picker = ImagePicker();

  late final TextEditingController _nameCtrl;
  late final TextEditingController _prevGrossCtrl;
  late final TextEditingController _prevSocialCtrl;
  late final TextEditingController _prevTaxCtrl;
  late final TextEditingController _prevPayerCtrl;

  late final TextEditingController _lifeGeneralNewCtrl;
  late final TextEditingController _lifeGeneralOldCtrl;
  late final TextEditingController _lifeMedicalCtrl;
  late final TextEditingController _lifePensionNewCtrl;
  late final TextEditingController _lifePensionOldCtrl;
  late final TextEditingController _earthquakeCtrl;
  late final TextEditingController _oldLongTermCtrl;
  late final TextEditingController _idecoCtrl;
  late final TextEditingController _otherSocialCtrl;

  late final TextEditingController _spouseIncomeCtrl;
  late final TextEditingController _specialRelIncomeCtrl;
  late final TextEditingController _housingBalanceCtrl;
  late final TextEditingController _housingLimitCtrl;
  late final TextEditingController _housingCreditCtrl;

  late bool _hasSpouse;
  late bool _isElderlySpouse;
  late DisabilityCategory _spouseDisability;
  late int _generalDepCount;
  late int _specificDepCount;
  late int _cohabitingElderlyDepCount;
  late int _otherElderlyDepCount;
  late int _under16DepCount;
  late int _specialRelCount;

  late DisabilityCategory _selfDisability;
  late bool _isSingleParent;
  late bool _isWidow;
  late bool _isWorkingStudent;
  late int _generalDisabledDepCount;
  late int _specialDisabledDepCount;
  late int _cohabitingSpecialDisabledDepCount;

  late HousingLoanCategory _housingLoanCategory;
  late List<String> _imageIds;

  // ==========================================
  // FILE: lib/features/year_end_tax/year_end_tax_edit_sheet.dart (2/8)
  // ==========================================
  @override
  void initState() {
    super.initState();
    final r = widget.record;
    _nameCtrl = TextEditingController(text: r.employeeName);
    _prevGrossCtrl = TextEditingController(
      text: r.previousJobGrossIncome.round().toString(),
    );
    _prevSocialCtrl = TextEditingController(
      text: r.previousJobSocialInsurance.round().toString(),
    );
    _prevTaxCtrl = TextEditingController(
      text: r.previousJobWithheldTax.round().toString(),
    );
    _prevPayerCtrl = TextEditingController(text: r.previousJobPayerName ?? '');

    _lifeGeneralNewCtrl = TextEditingController(
      text: r.generalLifeInsurancePaid.round().toString(),
    );
    _lifeGeneralOldCtrl = TextEditingController(
      text: r.oldGeneralLifeInsurancePaid.round().toString(),
    );
    _lifeMedicalCtrl = TextEditingController(
      text: r.medicalCareInsurancePaid.round().toString(),
    );
    _lifePensionNewCtrl = TextEditingController(
      text: r.pensionInsurancePaid.round().toString(),
    );
    _lifePensionOldCtrl = TextEditingController(
      text: r.oldPensionInsurancePaid.round().toString(),
    );
    _earthquakeCtrl = TextEditingController(
      text: r.earthquakeInsurancePaid.round().toString(),
    );
    _oldLongTermCtrl = TextEditingController(
      text: r.oldLongTermDamageInsurancePaid.round().toString(),
    );
    _idecoCtrl = TextEditingController(text: r.idecoPaid.round().toString());
    _otherSocialCtrl = TextEditingController(
      text: r.otherSocialInsurancePaid.round().toString(),
    );

    _spouseIncomeCtrl = TextEditingController(
      text: r.spouseEstimatedIncome.round().toString(),
    );
    _specialRelIncomeCtrl = TextEditingController(
      text: r.specialRelativeTotalIncome.round().toString(),
    );
    _housingBalanceCtrl = TextEditingController(
      text: r.housingLoanYearEndBalance.round().toString(),
    );
    _housingLimitCtrl = TextEditingController(
      text: r.housingLoanDeductionLimit.round().toString(),
    );
    _housingCreditCtrl = TextEditingController(
      text: r.housingLoanTaxCredit.round().toString(),
    );

    _hasSpouse = r.hasSpouse;
    _isElderlySpouse = r.isElderlySpouse;
    _spouseDisability = r.spouseDisability;
    _generalDepCount = r.generalDependentsCount;
    _specificDepCount = r.specificDependentsCount;
    _cohabitingElderlyDepCount = r.cohabitingElderlyDependentsCount;
    _otherElderlyDepCount = r.otherElderlyDependentsCount;
    _under16DepCount = r.under16DependentsCount;
    _specialRelCount = r.specialRelativeCount;

    _selfDisability = r.selfDisability;
    _isSingleParent = r.isSingleParent;
    _isWidow = r.isWidow;
    _isWorkingStudent = r.isWorkingStudent;
    _generalDisabledDepCount = r.generalDisabledDependentsCount;
    _specialDisabledDepCount = r.specialDisabledDependentsCount;
    _cohabitingSpecialDisabledDepCount =
        r.cohabitingSpecialDisabledDependentsCount;

    _housingLoanCategory = r.housingLoanCategory;
    _imageIds = [...r.certificateImageIds];
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _prevGrossCtrl.dispose();
    _prevSocialCtrl.dispose();
    _prevTaxCtrl.dispose();
    _prevPayerCtrl.dispose();
    _lifeGeneralNewCtrl.dispose();
    _lifeGeneralOldCtrl.dispose();
    _lifeMedicalCtrl.dispose();
    _lifePensionNewCtrl.dispose();
    _lifePensionOldCtrl.dispose();
    _earthquakeCtrl.dispose();
    _oldLongTermCtrl.dispose();
    _idecoCtrl.dispose();
    _otherSocialCtrl.dispose();
    _spouseIncomeCtrl.dispose();
    _specialRelIncomeCtrl.dispose();
    _housingBalanceCtrl.dispose();
    _housingLimitCtrl.dispose();
    _housingCreditCtrl.dispose();
    super.dispose();
  }

  // ==========================================
  // FILE: lib/features/year_end_tax/year_end_tax_edit_sheet.dart (3/8)
  // ==========================================
  YearEndTaxRecord _buildEditedRecord() {
    return widget.record.copyWith(
      employeeName: _nameCtrl.text.trim(),
      previousJobGrossIncome: CurrencyFormatter.parse(_prevGrossCtrl.text),
      previousJobSocialInsurance: CurrencyFormatter.parse(_prevSocialCtrl.text),
      previousJobWithheldTax: CurrencyFormatter.parse(_prevTaxCtrl.text),
      previousJobPayerName: _prevPayerCtrl.text.trim().isEmpty
          ? null
          : _prevPayerCtrl.text.trim(),
      generalLifeInsurancePaid: CurrencyFormatter.parse(
        _lifeGeneralNewCtrl.text,
      ),
      oldGeneralLifeInsurancePaid: CurrencyFormatter.parse(
        _lifeGeneralOldCtrl.text,
      ),
      medicalCareInsurancePaid: CurrencyFormatter.parse(_lifeMedicalCtrl.text),
      pensionInsurancePaid: CurrencyFormatter.parse(_lifePensionNewCtrl.text),
      oldPensionInsurancePaid: CurrencyFormatter.parse(
        _lifePensionOldCtrl.text,
      ),
      earthquakeInsurancePaid: CurrencyFormatter.parse(_earthquakeCtrl.text),
      oldLongTermDamageInsurancePaid: CurrencyFormatter.parse(
        _oldLongTermCtrl.text,
      ),
      idecoPaid: CurrencyFormatter.parse(_idecoCtrl.text),
      otherSocialInsurancePaid: CurrencyFormatter.parse(_otherSocialCtrl.text),
      hasSpouse: _hasSpouse,
      spouseEstimatedIncome: CurrencyFormatter.parse(_spouseIncomeCtrl.text),
      isElderlySpouse: _isElderlySpouse,
      spouseDisability: _spouseDisability,
      generalDependentsCount: _generalDepCount,
      specificDependentsCount: _specificDepCount,
      cohabitingElderlyDependentsCount: _cohabitingElderlyDepCount,
      otherElderlyDependentsCount: _otherElderlyDepCount,
      under16DependentsCount: _under16DepCount,
      specialRelativeCount: _specialRelCount,
      specialRelativeTotalIncome: CurrencyFormatter.parse(
        _specialRelIncomeCtrl.text,
      ),
      selfDisability: _selfDisability,
      isSingleParent: _isSingleParent,
      isWidow: _isWidow,
      isWorkingStudent: _isWorkingStudent,
      generalDisabledDependentsCount: _generalDisabledDepCount,
      specialDisabledDependentsCount: _specialDisabledDepCount,
      cohabitingSpecialDisabledDependentsCount:
          _cohabitingSpecialDisabledDepCount,
      housingLoanCategory: _housingLoanCategory,
      housingLoanYearEndBalance: CurrencyFormatter.parse(
        _housingBalanceCtrl.text,
      ),
      housingLoanDeductionLimit: CurrencyFormatter.parse(
        _housingLimitCtrl.text,
      ),
      housingLoanTaxCredit: CurrencyFormatter.parse(_housingCreditCtrl.text),
      certificateImageIds: _imageIds,
    );
  }

  Future<void> _pickAndAttachCertificate() async {
    final picked = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();

    final appSettings = ref.read(settingsProvider);
    final storage = ref.read(receiptStorageRepositoryProvider);
    final blobId = RecordHelper.generateRecordId('cert');
    await storage.saveBinary(
      tenantId: appSettings.tenantId,
      blobId: blobId,
      bytes: bytes,
    );
    if (!mounted) return;
    setState(() {
      _imageIds.add(blobId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final (:palette, :typo, settings: appSettings) = ref.watchSohoTheme(
      context,
    );
    final notifier = ref.read(yearEndTaxProvider.notifier);
    final int? parsedYear = int.tryParse(widget.record.yearKey);
    final bool isClosedYear =
        parsedYear != null && ref.watchIsFiscalYearClosed(parsedYear);
    final bool canManage = ref.watchCanManageRecords;
    final bool isOtherMember = widget.record.userId != appSettings.userId;
    final bool isPending =
        widget.record.workflowStatus == YearEndTaxStatus.pendingApproval;
    final bool isReadOnly =
        widget.forceReadOnly ||
        isOtherMember ||
        isClosedYear ||
        widget.record.isCompleted ||
        isPending;
    final bool canApproveNow =
        canManage && !isClosedYear && !widget.record.isCompleted && isPending;

    // ==========================================
    // FILE: lib/features/year_end_tax/year_end_tax_edit_sheet.dart (4/8)
    // ==========================================
    return SohoGlassBottomSheet(
      palette: palette,
      title: isReadOnly
          ? '${widget.record.yearKey}年分 年末調整 控除申告内容（確認）'
          : '${widget.record.yearKey}年分 年末調整 控除申告入力',
      bottomBar: isReadOnly
          ? (canApproveNow
                ? Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: palette.critical,
                            side: BorderSide(color: palette.critical),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          icon: const Icon(Icons.undo_rounded, size: 17),
                          label: Text(
                            '差し戻し',
                            style: typo.bodyMedium.copyWith(
                              color: palette.critical,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          onPressed: () async {
                            final reasonCtrl = TextEditingController();
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (dCtx) => AlertDialog(
                                backgroundColor: palette.card,
                                title: Text(
                                  '年末調整の差し戻し',
                                  style: typo.titleMedium,
                                ),
                                content: TextField(
                                  controller: reasonCtrl,
                                  maxLines: 3,
                                  decoration: const InputDecoration(
                                    labelText: '差し戻し理由',
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(dCtx, false),
                                    child: const Text('キャンセル'),
                                  ),
                                  ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: palette.critical,
                                      foregroundColor: palette.onPrimary,
                                    ),
                                    onPressed: () => Navigator.pop(dCtx, true),
                                    child: const Text('差し戻す'),
                                  ),
                                ],
                              ),
                            );
                            if (ok == true &&
                                reasonCtrl.text.trim().isNotEmpty) {
                              await notifier.rejectRecord(
                                widget.record,
                                reasonCtrl.text.trim(),
                              );
                              if (context.mounted) Navigator.pop(context);
                            }
                            reasonCtrl.dispose();
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: palette.success,
                            foregroundColor: palette.onPrimary,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          icon: const Icon(
                            Icons.check_circle_outline_rounded,
                            size: 17,
                          ),
                          label: Text(
                            '承認・給与反映',
                            style: typo.bodyMedium.copyWith(
                              color: palette.onPrimary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          onPressed: () async {
                            await notifier.approveAndReflectToPayroll(
                              widget.record,
                            );
                            if (context.mounted) Navigator.pop(context);
                          },
                        ),
                      ),
                    ],
                  )
                : SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () => Navigator.pop(context),
                      child: Text('閉じる', style: typo.bodyMedium),
                    ),
                  ))
          : Row(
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
                      await notifier.saveDraft(_buildEditedRecord());
                      if (context.mounted) Navigator.pop(context);
                    },
                    child: Text('下書き保存', style: typo.bodyMedium),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: palette.primary,
                      foregroundColor: palette.onPrimary,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.send_rounded, size: 17),
                    label: Text(
                      '入力完了・提出する',
                      style: typo.bodyMedium.copyWith(
                        color: palette.onPrimary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    onPressed: () async {
                      await notifier.submitForApproval(_buildEditedRecord());
                      if (context.mounted) Navigator.pop(context);
                    },
                  ),
                ),
              ],
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isReadOnly)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: palette.primaryContainer.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: palette.primary.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.visibility_outlined,
                      size: 16,
                      color: palette.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        canApproveNow
                            ? '承認待ち確認モード（表示のみ）：内容を確認し、下部の「承認・給与反映」または「差し戻し」を実行してください。'
                            : (isOtherMember || widget.forceReadOnly
                                  ? 'チーム確認モード（表示のみ）：金額・控除内容の編集はできません。'
                                  : '確定済み・ロック中の年度のため閲覧専用（表示のみ）です。'),
                        style: typo.caption.copyWith(
                          color: palette.primary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // ==========================================
          // FILE: lib/features/year_end_tax/year_end_tax_edit_sheet.dart (5/8)
          // ==========================================
          // 1. 従業員氏名
          SohoSectionHeader(palette: palette, title: '1. 受給者情報'),
          SohoGroupedCard(
            palette: palette,
            child: TextField(
              controller: _nameCtrl,
              readOnly: isReadOnly,
              style: typo.bodyMedium,
              decoration: InputDecoration(
                labelText: '受給者氏名（源泉徴収票・源泉徴収簿印字）',
                labelStyle: typo.bodySmall.copyWith(
                  color: palette.textSecondary,
                ),
                isDense: true,
                border: const OutlineInputBorder(),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 2. 保険料控除（生命保険・地震保険・iDeCo）
          SohoSectionHeader(palette: palette, title: '2. 保険料・小規模企業共済等掛金控除'),
          SohoGroupedCard(
            palette: palette,
            child: Column(
              children: [
                _yenField(
                  palette,
                  typo,
                  '一般生命保険料（新契約）支払額',
                  _lifeGeneralNewCtrl,
                  readOnly: isReadOnly,
                ),
                const SizedBox(height: 8),
                _yenField(
                  palette,
                  typo,
                  '一般生命保険料（旧契約）支払額',
                  _lifeGeneralOldCtrl,
                  readOnly: isReadOnly,
                ),
                const SizedBox(height: 8),
                _yenField(
                  palette,
                  typo,
                  '介護医療保険料 支払額',
                  _lifeMedicalCtrl,
                  readOnly: isReadOnly,
                ),
                const SizedBox(height: 8),
                _yenField(
                  palette,
                  typo,
                  '個人年金保険料（新契約）支払額',
                  _lifePensionNewCtrl,
                  readOnly: isReadOnly,
                ),
                const SizedBox(height: 8),
                _yenField(
                  palette,
                  typo,
                  '個人年金保険料（旧契約）支払額',
                  _lifePensionOldCtrl,
                  readOnly: isReadOnly,
                ),
                const SizedBox(height: 8),
                _yenField(
                  palette,
                  typo,
                  '地震保険料 支払額',
                  _earthquakeCtrl,
                  readOnly: isReadOnly,
                ),
                const SizedBox(height: 8),
                _yenField(
                  palette,
                  typo,
                  '旧長期損害保険料 支払額',
                  _oldLongTermCtrl,
                  readOnly: isReadOnly,
                ),
                const SizedBox(height: 8),
                _yenField(
                  palette,
                  typo,
                  'iDeCo・小規模企業共済等掛金',
                  _idecoCtrl,
                  readOnly: isReadOnly,
                ),
                const SizedBox(height: 8),
                _yenField(
                  palette,
                  typo,
                  '給与天引外の国民年金・国民健康保険料',
                  _otherSocialCtrl,
                  readOnly: isReadOnly,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // ==========================================
          // FILE: lib/features/year_end_tax/year_end_tax_edit_sheet.dart (6/8)
          // ==========================================
          // 3. 配偶者・扶養親族・特定親族特別控除（令和7年税制改正対応）
          SohoSectionHeader(
            palette: palette,
            title: '3. 配偶者・扶養親族・特定親族（19〜22歳）',
          ),
          SohoGroupedCard(
            palette: palette,
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('控除対象配偶者の有無', style: typo.bodyMedium),
                    CupertinoSwitch(
                      value: _hasSpouse,
                      activeTrackColor: palette.primary,
                      onChanged: isReadOnly
                          ? null
                          : (v) => setState(() => _hasSpouse = v),
                    ),
                  ],
                ),
                if (_hasSpouse) ...[
                  const SizedBox(height: 8),
                  _yenField(
                    palette,
                    typo,
                    '配偶者の本年中の合計所得金額見積額',
                    _spouseIncomeCtrl,
                    readOnly: isReadOnly,
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '老人控除対象配偶者（70歳以上）',
                        style: typo.bodySmall.copyWith(
                          color: palette.textSecondary,
                        ),
                      ),
                      CupertinoSwitch(
                        value: _isElderlySpouse,
                        activeTrackColor: palette.primary,
                        onChanged: isReadOnly
                            ? null
                            : (v) => setState(() => _isElderlySpouse = v),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  DropdownButtonFormField<DisabilityCategory>(
                    key: ValueKey('spouse_dis_${_spouseDisability.code}'),
                    initialValue: _spouseDisability,
                    decoration: InputDecoration(
                      labelText: '配偶者の障害者区分',
                      labelStyle: typo.bodySmall.copyWith(
                        color: palette.textSecondary,
                      ),
                      isDense: true,
                      border: const OutlineInputBorder(),
                    ),
                    items: DisabilityCategory.values
                        .map(
                          (d) => DropdownMenuItem(
                            value: d,
                            child: Text(d.label, style: typo.bodySmall),
                          ),
                        )
                        .toList(),
                    onChanged: isReadOnly
                        ? null
                        : (val) {
                            if (val != null) {
                              setState(() => _spouseDisability = val);
                            }
                          },
                  ),
                ],
                Divider(color: palette.border, height: 16),
                _counterRow(
                  palette,
                  typo,
                  '一般の控除対象扶養親族（16歳以上）',
                  _generalDepCount,
                  (v) => setState(() => _generalDepCount = v),
                  readOnly: isReadOnly,
                ),
                _counterRow(
                  palette,
                  typo,
                  '特定扶養親族（19〜22歳・所得58万円以下）',
                  _specificDepCount,
                  (v) => setState(() => _specificDepCount = v),
                  readOnly: isReadOnly,
                ),
                _counterRow(
                  palette,
                  typo,
                  '特定親族特別控除対象（19〜22歳・所得58万超〜123万以下）',
                  _specialRelCount,
                  (v) => setState(() => _specialRelCount = v),
                  readOnly: isReadOnly,
                ),
                if (_specialRelCount > 0) ...[
                  const SizedBox(height: 6),
                  _yenField(
                    palette,
                    typo,
                    '特定親族の合計所得金額（合計）',
                    _specialRelIncomeCtrl,
                    readOnly: isReadOnly,
                  ),
                  const SizedBox(height: 6),
                ],
                _counterRow(
                  palette,
                  typo,
                  '同居老親等（70歳以上・同居）',
                  _cohabitingElderlyDepCount,
                  (v) => setState(() => _cohabitingElderlyDepCount = v),
                  readOnly: isReadOnly,
                ),
                _counterRow(
                  palette,
                  typo,
                  'その他老人扶養親族（70歳以上・別居）',
                  _otherElderlyDepCount,
                  (v) => setState(() => _otherElderlyDepCount = v),
                  readOnly: isReadOnly,
                ),
                _counterRow(
                  palette,
                  typo,
                  '16歳未満の年少扶養親族（住民税非課税枠用）',
                  _under16DepCount,
                  (v) => setState(() => _under16DepCount = v),
                  readOnly: isReadOnly,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // ==========================================
          // FILE: lib/features/year_end_tax/year_end_tax_edit_sheet.dart (7/8)
          // ==========================================
          // 4. 本人の人的控除（ひとり親・寡婦・勤労学生・障害者）
          SohoSectionHeader(palette: palette, title: '4. 本人・家族の人的控除'),
          SohoGroupedCard(
            palette: palette,
            child: Column(
              children: [
                DropdownButtonFormField<DisabilityCategory>(
                  key: ValueKey('self_dis_${_selfDisability.code}'),
                  initialValue: _selfDisability,
                  decoration: InputDecoration(
                    labelText: '本人の障害者区分',
                    labelStyle: typo.bodySmall.copyWith(
                      color: palette.textSecondary,
                    ),
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                  items: DisabilityCategory.values
                      .map(
                        (d) => DropdownMenuItem(
                          value: d,
                          child: Text(d.label, style: typo.bodySmall),
                        ),
                      )
                      .toList(),
                  onChanged: isReadOnly
                      ? null
                      : (val) {
                          if (val != null)
                            setState(() => _selfDisability = val);
                        },
                ),
                const SizedBox(height: 6),
                _switchRow(
                  palette,
                  typo,
                  'ひとり親に該当',
                  _isSingleParent,
                  (v) => setState(() => _isSingleParent = v),
                  readOnly: isReadOnly,
                ),
                _switchRow(
                  palette,
                  typo,
                  '寡婦に該当',
                  _isWidow,
                  (v) => setState(() => _isWidow = v),
                  readOnly: isReadOnly,
                ),
                _switchRow(
                  palette,
                  typo,
                  '勤労学生に該当',
                  _isWorkingStudent,
                  (v) => setState(() => _isWorkingStudent = v),
                  readOnly: isReadOnly,
                ),
                Divider(color: palette.border, height: 14),
                _counterRow(
                  palette,
                  typo,
                  '一般障害者（扶養親族）の人数',
                  _generalDisabledDepCount,
                  (v) => setState(() => _generalDisabledDepCount = v),
                  readOnly: isReadOnly,
                ),
                _counterRow(
                  palette,
                  typo,
                  '特別障害者（扶養親族）の人数',
                  _specialDisabledDepCount,
                  (v) => setState(() => _specialDisabledDepCount = v),
                  readOnly: isReadOnly,
                ),
                _counterRow(
                  palette,
                  typo,
                  '同居特別障害者（扶養親族）の人数',
                  _cohabitingSpecialDisabledDepCount,
                  (v) => setState(() => _cohabitingSpecialDisabledDepCount = v),
                  readOnly: isReadOnly,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 5. 住宅借入金等特別控除 ＆ 中途入社前職源泉徴収票合算
          SohoSectionHeader(palette: palette, title: '5. 住宅ローン控除・前職源泉徴収票合算'),
          SohoGroupedCard(
            palette: palette,
            child: Column(
              children: [
                DropdownButtonFormField<HousingLoanCategory>(
                  key: ValueKey('housing_cat_${_housingLoanCategory.code}'),
                  initialValue: _housingLoanCategory,
                  decoration: InputDecoration(
                    labelText: '住宅借入金等特別控除区分',
                    labelStyle: typo.bodySmall.copyWith(
                      color: palette.textSecondary,
                    ),
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                  items: HousingLoanCategory.values
                      .map(
                        (c) => DropdownMenuItem(
                          value: c,
                          child: Text(c.label, style: typo.bodySmall),
                        ),
                      )
                      .toList(),
                  onChanged: isReadOnly
                      ? null
                      : (val) {
                          if (val != null) {
                            setState(() => _housingLoanCategory = val);
                          }
                        },
                ),
                const SizedBox(height: 8),
                _yenField(
                  palette,
                  typo,
                  '住宅借入金等 年末残高',
                  _housingBalanceCtrl,
                  readOnly: isReadOnly,
                ),
                const SizedBox(height: 8),
                _yenField(
                  palette,
                  typo,
                  '住宅借入金等特別控除限度額',
                  _housingLimitCtrl,
                  readOnly: isReadOnly,
                ),
                const SizedBox(height: 8),
                _yenField(
                  palette,
                  typo,
                  '住宅借入金等特別控除額（2年目以降証明書額）',
                  _housingCreditCtrl,
                  readOnly: isReadOnly,
                ),
                Divider(color: palette.border, height: 16),
                TextField(
                  controller: _prevPayerCtrl,
                  readOnly: isReadOnly,
                  style: typo.bodyMedium,
                  decoration: InputDecoration(
                    labelText: '前職の会社名・支払者名称（中途入社時）',
                    labelStyle: typo.bodySmall.copyWith(
                      color: palette.textSecondary,
                    ),
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                _yenField(
                  palette,
                  typo,
                  '前職 支払金額（税込年収）',
                  _prevGrossCtrl,
                  readOnly: isReadOnly,
                ),
                const SizedBox(height: 8),
                _yenField(
                  palette,
                  typo,
                  '前職 社会保険料等の金額',
                  _prevSocialCtrl,
                  readOnly: isReadOnly,
                ),
                const SizedBox(height: 8),
                _yenField(
                  palette,
                  typo,
                  '前職 源泉徴収税額',
                  _prevTaxCtrl,
                  readOnly: isReadOnly,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // ==========================================
          // FILE: lib/features/year_end_tax/year_end_tax_edit_sheet.dart (8/8)
          // ==========================================
          // 6. 控除証明書・前職源泉徴収票の添付
          SohoSectionHeader(
            palette: palette,
            title: '6. 控除証明書・源泉徴収票の添付（${_imageIds.length}件）',
            trailing: isReadOnly
                ? null
                : TextButton.icon(
                    onPressed: _pickAndAttachCertificate,
                    icon: Icon(
                      Icons.attach_file_rounded,
                      size: 16,
                      color: palette.primary,
                    ),
                    label: Text(
                      '証明書を追加',
                      style: typo.caption.copyWith(
                        color: palette.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
          ),
          if (_imageIds.isNotEmpty)
            SohoGroupedCard(
              palette: palette,
              child: Column(
                children: _imageIds.asMap().entries.map((entry) {
                  final idx = entry.key;
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    onTap: () => showCertificatePreviewDialog(
                      context: context,
                      palette: palette,
                      tenantId: appSettings.tenantId,
                      imageIds: _imageIds,
                      initialIndex: idx,
                    ),
                    leading: Icon(
                      Icons.description_outlined,
                      color: palette.primary,
                    ),
                    title: Text(
                      '添付証明書 #${idx + 1}（タップで拡大確認）',
                      style: typo.bodySmall,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'プレビュー',
                          icon: Icon(
                            Icons.visibility_outlined,
                            color: palette.primary,
                            size: 18,
                          ),
                          onPressed: () => showCertificatePreviewDialog(
                            context: context,
                            palette: palette,
                            tenantId: appSettings.tenantId,
                            imageIds: _imageIds,
                            initialIndex: idx,
                          ),
                        ),
                        if (!isReadOnly)
                          IconButton(
                            tooltip: '削除',
                            icon: Icon(
                              Icons.delete_outline,
                              color: palette.critical,
                              size: 18,
                            ),
                            onPressed: () async {
                              final ok = await SohoConfirmDeleteDialog.show(
                                context,
                                title: '添付証明書の削除',
                                itemName: '添付証明書 #${idx + 1}',
                                message: 'この控除証明書の添付を解除しますか？',
                              );
                              if (ok) {
                                setState(() => _imageIds.removeAt(idx));
                              }
                            },
                          ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _yenField(
    AppThemePalette palette,
    SohoTypography typo,
    String label,
    TextEditingController ctrl, {
    bool readOnly = false,
  }) {
    return TextField(
      controller: ctrl,
      readOnly: readOnly,
      keyboardType: TextInputType.number,
      inputFormatters: [CurrencyFormatter.inputFormatter()],
      textAlign: TextAlign.right,
      onTap: readOnly
          ? null
          : () {
              ctrl.selection = TextSelection(
                baseOffset: 0,
                extentOffset: ctrl.text.length,
              );
            },
      style: typo.bodyMedium.copyWith(
        fontFamily: 'Monospace',
        fontWeight: FontWeight.bold,
        color: readOnly ? palette.textSecondary : palette.textPrimary,
      ),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: typo.bodySmall.copyWith(color: palette.textSecondary),
        suffixText: '円',
        isDense: true,
        border: const OutlineInputBorder(),
      ),
    );
  }

  Widget _switchRow(
    AppThemePalette palette,
    SohoTypography typo,
    String label,
    bool value,
    ValueChanged<bool> onChanged, {
    bool readOnly = false,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: typo.bodySmall),
        CupertinoSwitch(
          value: value,
          activeTrackColor: palette.primary,
          onChanged: readOnly ? null : onChanged,
        ),
      ],
    );
  }

  Widget _counterRow(
    AppThemePalette palette,
    SohoTypography typo,
    String label,
    int value,
    ValueChanged<int> onChanged, {
    bool readOnly = false,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(child: Text(label, style: typo.bodySmall)),
        Row(
          children: [
            IconButton(
              icon: const Icon(Icons.remove_circle_outline, size: 19),
              onPressed: (!readOnly && value > 0)
                  ? () => onChanged(value - 1)
                  : null,
            ),
            Text(
              '$value人',
              style: typo.bodyMedium.copyWith(
                fontWeight: FontWeight.bold,
                fontFamily: 'Monospace',
              ),
            ),
            IconButton(
              icon: const Icon(Icons.add_circle_outline, size: 19),
              onPressed: !readOnly ? () => onChanged(value + 1) : null,
            ),
          ],
        ),
      ],
    );
  }
}
