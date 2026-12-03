import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../settings/settings_provider.dart';
import 'sales_model.dart';
import 'sales_provider.dart';

/// ⚙️ 販売・売上管理 専用設定セクション UI (SalesSettingsSection)
/// 自社発行者情報・印影は共通基盤設定（グループA: IssuerSealSection）へ一本化済。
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

  void _savePrefixSettings() {
    final current = ref.read(salesSettingsProvider);
    final updated = current.copyWith(
      autoPrefixEstimate: _estPrefixController.text.trim(),
      autoPrefixInvoice: _invPrefixController.text.trim(),
    );
    ref.read(salesSettingsProvider.notifier).saveSettings(updated);
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('自動採番プレフィックスを保存しました')));
  }

  void _showClientDialog([ClientPreset? editPreset]) {
    final palette = AppThemePalette.fromMode(
      ref.read(settingsProvider.select((s) => s.themeMode)),
    );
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

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            backgroundColor: palette.card,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Text(
              editPreset != null ? '🏢 取引先マスタ編集' : '🏢 取引先マスタ新規登録',
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: '取引先名称 (会社名/屋号) *',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: deptCtrl,
                          decoration: const InputDecoration(
                            labelText: '部署名',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: contactCtrl,
                          decoration: const InputDecoration(
                            labelText: '担当者名',
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: emailCtrl,
                          decoration: const InputDecoration(
                            labelText: 'メールアドレス',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 80,
                        child: TextField(
                          controller: honorificCtrl,
                          decoration: const InputDecoration(
                            labelText: '敬称',
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'デフォルト支払サイト',
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 11,
                    ),
                  ),
                  TextField(
                    controller: payTermsCtrl,
                    decoration: const InputDecoration(
                      hintText: '例: 当月末締め翌月末払い',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 4),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children:
                          [
                            '当月末締め翌月末払い',
                            '当月末締め翌月10日払い',
                            '翌月末払い',
                            '当月25日払い',
                          ].map((term) {
                            return Padding(
                              padding: const EdgeInsets.only(right: 4),
                              child: ActionChip(
                                label: Text(
                                  term,
                                  style: const TextStyle(fontSize: 10),
                                ),
                                onPressed: () {
                                  setDialogState(
                                    () => payTermsCtrl.text = term,
                                  );
                                },
                              ),
                            );
                          }).toList(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Checkbox(
                        value: withholding,
                        onChanged: (val) {
                          setDialogState(() => withholding = val ?? true);
                        },
                      ),
                      const Text(
                        'デフォルトで源泉徴収あり',
                        style: TextStyle(fontSize: 11),
                      ),
                    ],
                  ),
                  if (withholding)
                    Row(
                      children: [
                        Checkbox(
                          value: withholdingBaseInc,
                          onChanged: (val) {
                            setDialogState(
                              () => withholdingBaseInc = val ?? false,
                            );
                          },
                        ),
                        const Expanded(
                          child: Text(
                            '税込額ベースで源泉算定 (例外)',
                            style: TextStyle(fontSize: 10),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(
                  'キャンセル',
                  style: TextStyle(color: palette.textSecondary),
                ),
              ),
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
                        'CLI-${DateTime.now().millisecondsSinceEpoch}',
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
                  if (context.mounted) Navigator.pop(context);
                },
                child: const Text('保存'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showDeleteClientConfirmDialog(ClientPreset preset) {
    final palette = AppThemePalette.fromMode(
      ref.read(settingsProvider.select((s) => s.themeMode)),
    );

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: palette.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          '取引先マスタ削除の確認',
          style: TextStyle(
            color: palette.textPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 14,
          ),
        ),
        content: Text(
          '取引先「${preset.name}」を削除してもよろしいですか？',
          style: TextStyle(color: palette.textSecondary, fontSize: 12),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'キャンセル',
              style: TextStyle(color: palette.textSecondary),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              Navigator.pop(context);
              await ref
                  .read(salesSettingsProvider.notifier)
                  .deleteClientPreset(preset.id);
            },
            child: const Text('削除する'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settingsState = ref.watch(settingsProvider);
    final palette = AppThemePalette.fromMode(settingsState.themeMode);
    final salesSettings = ref.watch(salesSettingsProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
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
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _estPrefixController,
                      decoration: const InputDecoration(
                        labelText: '見積書 (初期値 EST-)',
                        isDense: true,
                      ),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _invPrefixController,
                      decoration: const InputDecoration(
                        labelText: '請求書 (初期値 INV-)',
                        isDense: true,
                      ),
                      style: const TextStyle(fontSize: 12),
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

        // 2. 取引先マスタ管理（自社発行者情報・印影はグループA共通設定へ統合済）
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
                    onPressed: () => _showClientDialog(),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ...salesSettings.clientPresets.map((preset) {
                return Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: palette.background.withOpacity(0.5),
                    borderRadius: BorderRadius.circular(8),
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
                            Text(
                              '支払サイト: ${preset.defaultPaymentTerm} / 源泉徴収: ${preset.defaultWithholdingTax ? "あり" : "なし"}',
                              style: TextStyle(
                                color: palette.textSecondary,
                                fontSize: 10,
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
                            onPressed: () => _showClientDialog(preset),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 16,
                              color: Colors.red,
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
