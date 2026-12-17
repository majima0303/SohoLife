import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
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
    AppThemePalette palette,
    SohoTypography typo, {
    String? labelText,
    String? hintText,
  }) {
    return InputDecoration(
      labelText: labelText,
      labelStyle: typo.bodySmall.copyWith(color: palette.textSecondary),
      hintText: hintText,
      hintStyle: typo.bodySmall.copyWith(
        color: palette.textSecondary.withValues(alpha: 0.7),
      ),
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
        borderSide: BorderSide(color: palette.primary, width: 1.6),
      ),
    );
  }

  void _savePrefixSettings() {
    final settingsState = ref.read(settingsProvider);
    final palette = AppThemePalette.of(
      context,
      settingsState.themeMode,
      colorTheme: settingsState.colorTheme,
    );
    final current = ref.read(salesSettingsProvider);
    final updated = current.copyWith(
      autoPrefixEstimate: _estPrefixController.text.trim(),
      autoPrefixInvoice: _invPrefixController.text.trim(),
    );
    ref.read(salesSettingsProvider.notifier).saveSettings(updated);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('自動採番プレフィックスを保存しました'),
        backgroundColor: palette.success,
      ),
    );
  }

  void _showClientSheet(
    AppThemePalette palette,
    SohoTypography typo, [
    ClientPreset? editPreset,
  ]) {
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
                  style: typo.titleMedium.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: nameCtrl,
                  style: typo.bodySmall.copyWith(color: palette.textPrimary),
                  decoration: _buildInputDecoration(
                    palette,
                    typo,
                    labelText: '取引先名称 (会社名/屋号) *',
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: deptCtrl,
                        style: typo.bodySmall.copyWith(
                          color: palette.textPrimary,
                        ),
                        decoration: _buildInputDecoration(
                          palette,
                          typo,
                          labelText: '部署名',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: contactCtrl,
                        style: typo.bodySmall.copyWith(
                          color: palette.textPrimary,
                        ),
                        decoration: _buildInputDecoration(
                          palette,
                          typo,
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
                        style: typo.bodySmall.copyWith(
                          color: palette.textPrimary,
                        ),
                        decoration: _buildInputDecoration(
                          palette,
                          typo,
                          labelText: 'メールアドレス',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 84,
                      child: TextField(
                        controller: honorificCtrl,
                        style: typo.bodySmall.copyWith(
                          color: palette.textPrimary,
                        ),
                        decoration: _buildInputDecoration(
                          palette,
                          typo,
                          labelText: '敬称',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'デフォルト支払サイト',
                  style: typo.caption.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                TextField(
                  controller: payTermsCtrl,
                  style: typo.bodySmall.copyWith(color: palette.textPrimary),
                  decoration: _buildInputDecoration(
                    palette,
                    typo,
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
                                style: typo.caption.copyWith(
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
                      activeColor: palette.primary,
                      onChanged: (val) {
                        setSheetState(() => withholding = val ?? true);
                      },
                    ),
                    Text(
                      'デフォルトで源泉徴収あり',
                      style: typo.bodySmall.copyWith(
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
                        activeColor: palette.primary,
                        onChanged: (val) {
                          setSheetState(
                            () => withholdingBaseInc = val ?? false,
                          );
                        },
                      ),
                      Expanded(
                        child: Text('税込額ベースで源泉算定 (例外)', style: typo.caption),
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
                        style: typo.bodySmall.copyWith(
                          color: palette.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: palette.primary,
                        foregroundColor: palette.onPrimary,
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
                      child: Text(
                        '保存',
                        style: typo.bodySmall.copyWith(
                          color: palette.onPrimary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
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

  Future _showDeleteClientConfirmDialog(ClientPreset preset) async {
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
    final palette = AppThemePalette.of(
      context,
      settingsState.themeMode,
      colorTheme: settingsState.colorTheme,
    );
    final typo = SohoTypography(
      palette: palette,
      scale: settingsState.fontScale,
    );
    final salesSettings = ref.watch(salesSettingsProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Text(
          '💰 販売・売上入金管理 詳細設定',
          style: typo.titleMedium.copyWith(fontFamily: 'Monospace'),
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
                style: typo.bodyMedium.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _estPrefixController,
                      decoration: _buildInputDecoration(
                        palette,
                        typo,
                        labelText: '見積書 (初期値 EST-)',
                      ),
                      style: typo.bodySmall.copyWith(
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
                        typo,
                        labelText: '請求書 (初期値 INV-)',
                      ),
                      style: typo.bodySmall.copyWith(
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
                    backgroundColor: palette.primary,
                    foregroundColor: palette.onPrimary,
                  ),
                  onPressed: _savePrefixSettings,
                  icon: const Icon(Icons.save_rounded, size: 16),
                  label: Text(
                    '採番設定を保存',
                    style: typo.bodySmall.copyWith(
                      color: palette.onPrimary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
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
                    style: typo.bodyMedium.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      Icons.add_circle_outline_rounded,
                      color: palette.primary,
                      size: 20,
                    ),
                    onPressed: () => _showClientSheet(palette, typo),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (salesSettings.clientPresets.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    '登録済みの取引先はありません。[＋] から追加できます。',
                    style: typo.bodySmall,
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
                                style: typo.bodySmall.copyWith(
                                  color: palette.textPrimary,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '支払サイト: ${preset.defaultPaymentTerm} / 源泉徴収: ${preset.defaultWithholdingTax ? "あり" : "なし"}',
                                style: typo.caption,
                              ),
                            ],
                          ),
                        ),
                        Row(
                          children: [
                            IconButton(
                              icon: Icon(
                                Icons.edit_rounded,
                                size: 16,
                                color: palette.primary,
                              ),
                              onPressed: () =>
                                  _showClientSheet(palette, typo, preset),
                            ),
                            IconButton(
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                size: 16,
                                color: palette.critical,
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
