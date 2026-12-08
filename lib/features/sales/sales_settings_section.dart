import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/record_helper.dart';
import '../../core/widgets/soho_confirm_delete_dialog.dart';
import '../../core/widgets/soho_responsive_widgets.dart';
import '../settings/settings_provider.dart';
import 'sales_model.dart';
import 'sales_provider.dart';

/// ⚙️ 販売・売上入金管理 専用設定セクション UI (SalesSettingsSection)
class SalesSettingsSection extends ConsumerStatefulWidget {
  const SalesSettingsSection({super.key});

  @override
  ConsumerState<SalesSettingsSection> createState() =>
      _SalesSettingsSectionState();
}

class _SalesSettingsSectionState extends ConsumerState<SalesSettingsSection> {
  late TextEditingController _estPrefixController;
  late TextEditingController _invPrefixController;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(salesSettingsProvider);
    _estPrefixController = TextEditingController(
      text: settings.autoPrefixEstimate,
    );
    _invPrefixController = TextEditingController(
      text: settings.autoPrefixInvoice,
    );
  }

  @override
  void dispose() {
    _estPrefixController.dispose();
    _invPrefixController.dispose();
    super.dispose();
  }

  InputDecoration _buildInputDecoration(
    AppThemePalette palette, {
    String? labelText,
    String? hintText,
  }) {
    return InputDecoration(
      labelText: labelText,
      labelStyle: TextStyle(color: palette.textSecondary, fontSize: 12),
      hintText: hintText,
      hintStyle: TextStyle(color: palette.textSecondary.withValues(alpha: 0.7)),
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

  void _savePrefixSettings() {
    final current = ref.read(salesSettingsProvider);
    final updated = current.copyWith(
      autoPrefixEstimate: _estPrefixController.text.trim(),
      autoPrefixInvoice: _invPrefixController.text.trim(),
    );
    ref.read(salesSettingsProvider.notifier).saveSettings(updated);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('自動採番プレフィックスを保存しました'),
        backgroundColor: AppColors.successGreen,
      ),
    );
  }

  void _showClientSheet(AppThemePalette palette, [ClientPreset? editPreset]) {
    final nameCtrl = TextEditingController(text: editPreset?.name ?? '');
    final deptCtrl = TextEditingController(
      text: editPreset?.departmentName ?? '',
    );
    final contactCtrl = TextEditingController(
      text: editPreset?.contactPerson ?? '',
    );
    final honorificCtrl = TextEditingController(
      text: editPreset?.honorific ?? '御中',
    );
    final postalCtrl = TextEditingController(
      text: editPreset?.postalCode ?? '',
    );
    final addressCtrl = TextEditingController(text: editPreset?.address ?? '');
    final emailCtrl = TextEditingController(text: editPreset?.email ?? '');
    final payTermsCtrl = TextEditingController(
      text: editPreset?.defaultPaymentTerm ?? '当月末締め翌月末払い',
    );
    bool withholding = editPreset?.defaultWithholdingTax ?? true;
    bool withholdingBaseInc = editPreset?.isWithholdingTaxIncludedBase ?? false;

    showSohoAdaptiveSheet<void>(
      context: context,
      palette: palette,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  editPreset != null ? '🏢 取引先マスタ編集' : '🏢 取引先マスタ新規登録',
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: nameCtrl,
                  style: TextStyle(color: palette.textPrimary, fontSize: 13),
                  decoration: _buildInputDecoration(
                    palette,
                    labelText: '取引先名称 (会社名/屋号) *',
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: deptCtrl,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 13,
                        ),
                        decoration: _buildInputDecoration(
                          palette,
                          labelText: '部署名',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: contactCtrl,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 13,
                        ),
                        decoration: _buildInputDecoration(
                          palette,
                          labelText: '担当者名',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: emailCtrl,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 13,
                        ),
                        decoration: _buildInputDecoration(
                          palette,
                          labelText: 'メールアドレス',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 84,
                      child: TextField(
                        controller: honorificCtrl,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 13,
                        ),
                        decoration: _buildInputDecoration(
                          palette,
                          labelText: '敬称',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'デフォルト支払サイト',
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                TextField(
                  controller: payTermsCtrl,
                  style: TextStyle(color: palette.textPrimary, fontSize: 13),
                  decoration: _buildInputDecoration(
                    palette,
                    hintText: '例: 当月末締め翌月末払い',
                  ),
                ),
                const SizedBox(height: 6),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: ['当月末締め翌月末払い', '当月末締め翌月10日払い', '翌月末払い', '当月25日払い']
                        .map((term) {
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ActionChip(
                              backgroundColor: palette.background,
                              side: BorderSide(color: palette.border),
                              label: Text(
                                term,
                                style: TextStyle(
                                  fontSize: 10,
                                  color: palette.textPrimary,
                                ),
                              ),
                              onPressed: () {
                                setSheetState(() => payTermsCtrl.text = term);
                              },
                            ),
                          );
                        })
                        .toList(),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Checkbox(
                      value: withholding,
                      activeColor: AppColors.flightOrange,
                      onChanged: (val) {
                        setSheetState(() => withholding = val ?? true);
                      },
                    ),
                    Text(
                      'デフォルトで源泉徴収あり',
                      style: TextStyle(
                        fontSize: 12,
                        color: palette.textPrimary,
                      ),
                    ),
                  ],
                ),
                if (withholding)
                  Row(
                    children: [
                      Checkbox(
                        value: withholdingBaseInc,
                        activeColor: AppColors.flightOrange,
                        onChanged: (val) {
                          setSheetState(
                            () => withholdingBaseInc = val ?? false,
                          );
                        },
                      ),
                      Expanded(
                        child: Text(
                          '税込額ベースで源泉算定 (例外)',
                          style: TextStyle(
                            fontSize: 11,
                            color: palette.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(sheetCtx),
                      child: Text(
                        'キャンセル',
                        style: TextStyle(color: palette.textSecondary),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.flightOrange,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () async {
                        if (nameCtrl.text.trim().isEmpty) return;
                        final newPreset = ClientPreset(
                          id:
                              editPreset?.id ??
                              RecordHelper.generateRecordId('cli'),
                          name: nameCtrl.text.trim(),
                          departmentName: deptCtrl.text.trim(),
                          contactPerson: contactCtrl.text.trim(),
                          honorific: honorificCtrl.text.trim().isEmpty
                              ? '御中'
                              : honorificCtrl.text.trim(),
                          postalCode: postalCtrl.text.trim(),
                          address: addressCtrl.text.trim(),
                          email: emailCtrl.text.trim(),
                          defaultPaymentTerm: payTermsCtrl.text.trim(),
                          defaultWithholdingTax: withholding,
                          isWithholdingTaxIncludedBase: withholdingBaseInc,
                        );

                        if (editPreset != null) {
                          await ref
                              .read(salesSettingsProvider.notifier)
                              .updateClientPreset(newPreset);
                        } else {
                          await ref
                              .read(salesSettingsProvider.notifier)
                              .addClientPreset(newPreset);
                        }
                        if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                      },
                      child: const Text('保存'),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _showDeleteClientConfirmDialog(ClientPreset preset) async {
    final confirmed = await SohoConfirmDeleteDialog.show(
      context,
      title: '取引先マスタ削除の確認',
      itemName: preset.name,
      message: 'この取引先マスタを削除してもよろしいですか？（過去の伝票スナップショットには影響しません）',
    );
    if (confirmed) {
      await ref
          .read(salesSettingsProvider.notifier)
          .deleteClientPreset(preset.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settingsState = ref.watch(settingsProvider);
    final palette = AppThemePalette.of(context, settingsState.themeMode);
    final salesSettings = ref.watch(salesSettingsProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Text(
          '💰 販売・売上入金管理 詳細設定',
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 14,
            fontWeight: FontWeight.bold,
            fontFamily: 'Monospace',
          ),
        ),
        const SizedBox(height: 12),
        // 1. 自動採番プレフィックス設定 (見積 / 請求)
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: palette.card,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: palette.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '自動採番キープレフィックス',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _estPrefixController,
                      decoration: _buildInputDecoration(
                        palette,
                        labelText: '見積書 (初期値 EST-)',
                      ),
                      style: TextStyle(
                        fontSize: 12,
                        fontFamily: 'Monospace',
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _invPrefixController,
                      decoration: _buildInputDecoration(
                        palette,
                        labelText: '請求書 (初期値 INV-)',
                      ),
                      style: TextStyle(
                        fontSize: 12,
                        fontFamily: 'Monospace',
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.flightOrange,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: _savePrefixSettings,
                  icon: const Icon(Icons.save_rounded, size: 16),
                  label: const Text('採番設定を保存', style: TextStyle(fontSize: 12)),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // 2. 取引先マスタ管理
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: palette.card,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: palette.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '🏢 取引先マスタ一覧 (${salesSettings.clientPresets.length}件)',
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.add_circle_outline_rounded,
                      color: AppColors.flightOrange,
                      size: 20,
                    ),
                    onPressed: () => _showClientSheet(palette),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (salesSettings.clientPresets.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    '登録済みの取引先はありません。[＋] から追加できます。',
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                )
              else
                ...salesSettings.clientPresets.map((preset) {
                  return Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: palette.background,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: palette.border),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                preset.name,
                                style: TextStyle(
                                  color: palette.textPrimary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '支払サイト: ${preset.defaultPaymentTerm} / 源泉徴収: ${preset.defaultWithholdingTax ? "あり" : "なし"}',
                                style: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: 10.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Row(
                          children: [
                            IconButton(
                              icon: const Icon(
                                Icons.edit_rounded,
                                size: 16,
                                color: AppColors.flightOrange,
                              ),
                              onPressed: () =>
                                  _showClientSheet(palette, preset),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                size: 16,
                                color: AppColors.errorRed,
                              ),
                              onPressed: () =>
                                  _showDeleteClientConfirmDialog(preset),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                }),
            ],
          ),
        ),
      ],
    );
  }
}
