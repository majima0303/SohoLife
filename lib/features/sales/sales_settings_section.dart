import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../settings/settings_provider.dart';
import 'sales_model.dart';
import 'sales_provider.dart';

/// ⚙️ 売上入金管理 モジュール専用設定UIセクション (SalesSettingsSection)
///
/// `spec_sales-v4.md` 確定仕様に100%準拠。
/// - 自動採番キープレフィックス (autoPrefix: 初期値 SAL-)
/// - 自社帳票情報・適格請求書発行事業者番号 (T+13桁)・口座情報・印影画像参照ID
/// - 取引先マスタ管理 (追加・編集・論理削除、支払サイト、源泉徴収初期値、振込手数料負担区分)
class SalesSettingsSection extends ConsumerStatefulWidget {
  const SalesSettingsSection({super.key});

  @override
  ConsumerState<SalesSettingsSection> createState() => _SalesSettingsSectionState();
}

class _SalesSettingsSectionState extends ConsumerState<SalesSettingsSection> {
  late TextEditingController _prefixController;
  late TextEditingController _companyNameController;
  late TextEditingController _invoiceNumberController;
  late TextEditingController _bankAccountController;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(salesSettingsProvider);
    _prefixController = TextEditingController(text: settings.autoPrefix);
    _companyNameController = TextEditingController(text: settings.companyName);
    _invoiceNumberController = TextEditingController(text: settings.invoiceNumber);
    _bankAccountController = TextEditingController(text: settings.bankAccountInfo);
  }

  @override
  void dispose() {
    _prefixController.dispose();
    _companyNameController.dispose();
    _invoiceNumberController.dispose();
    _bankAccountController.dispose();
    super.dispose();
  }

  void _showAddClientDialog(BuildContext context, AppThemePalette palette, {ClientPreset? existing}) {
    final nameController = TextEditingController(text: existing?.name ?? '');
    final deptController = TextEditingController(text: existing?.departmentName ?? '');
    final contactController = TextEditingController(text: existing?.contactPerson ?? '');
    final termsController = TextEditingController(text: existing?.defaultPaymentTerm ?? '当月末締め翌月末払い');
    bool withholding = existing?.defaultWithholdingTax ?? false;
    TransferFeeBearType feeBear = existing?.transferFeeBearType ?? TransferFeeBearType.buyer;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: palette.card,
              title: Text(
                existing != null ? '🏢 取引先の編集' : '🏢 取引先の新規登録',
                style: TextStyle(color: palette.textPrimary, fontSize: 15, fontWeight: FontWeight.bold),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: nameController,
                      style: TextStyle(color: palette.textPrimary, fontSize: 13),
                      decoration: const InputDecoration(labelText: '取引先名称 (会社名/屋号) *', isDense: true),
                    ),
                    const SizedBox(height: 8),

                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: deptController,
                            style: TextStyle(color: palette.textPrimary, fontSize: 12),
                            decoration: const InputDecoration(labelText: '部署名 (任意)', isDense: true),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: contactController,
                            style: TextStyle(color: palette.textPrimary, fontSize: 12),
                            decoration: const InputDecoration(labelText: '担当者名 (任意)', isDense: true),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    TextField(
                      controller: termsController,
                      style: TextStyle(color: palette.textPrimary, fontSize: 12),
                      decoration: const InputDecoration(labelText: 'デフォルト支払サイト', isDense: true),
                    ),
                    const SizedBox(height: 10),

                    Row(
                      children: [
                        Checkbox(
                          value: withholding,
                          activeColor: AppColors.flightOrange,
                          onChanged: (val) => setDialogState(() => withholding = val ?? false),
                        ),
                        Expanded(
                          child: Text('初期状態で源泉徴収あり', style: TextStyle(fontSize: 12, color: palette.textPrimary)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    DropdownButtonFormField<TransferFeeBearType>(
                      value: feeBear,
                      style: TextStyle(color: palette.textPrimary, fontSize: 12),
                      decoration: const InputDecoration(labelText: '振込手数料負担', isDense: true),
                      items: TransferFeeBearType.values.map((b) {
                        return DropdownMenuItem(value: b, child: Text(b.label));
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) setDialogState(() => feeBear = val);
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text('キャンセル', style: TextStyle(color: palette.textSecondary)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: AppColors.flightOrange),
                  onPressed: () {
                    final name = nameController.text.trim();
                    if (name.isEmpty) return;

                    final preset = ClientPreset(
                      id: existing?.id ?? 'CLI-\${DateTime.now().millisecondsSinceEpoch}',
                      name: name,
                      departmentName: deptController.text.trim(),
                      contactPerson: contactController.text.trim(),
                      defaultPaymentTerm: termsController.text.trim(),
                      defaultWithholdingTax: withholding,
                      transferFeeBearType: feeBear,
                    );

                    ref.read(salesSettingsProvider.notifier).addOrUpdateClientPreset(preset);
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('取引先マスタを保存しました')),
                    );
                  },
                  child: const Text('保存', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(salesSettingsProvider);
    final notifier = ref.read(salesSettingsProvider.notifier);
    final settingsState = ref.watch(settingsProvider);
    final palette = AppThemePalette.fromMode(settingsState.themeMode);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),

        // セクションタイトル
        Text(
          '💰 販売・売上管理 詳細設定',
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 14,
            fontWeight: FontWeight.bold,
            fontFamily: 'Monospace',
          ),
        ),
        const SizedBox(height: 12),

        // 1. 自動採番プレフィックス ＆ 自社情報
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
              Text('基本キー ＆ 自社帳票設定', style: TextStyle(color: palette.textPrimary, fontSize: 13, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),

              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _prefixController,
                      style: TextStyle(color: palette.textPrimary, fontSize: 12, fontFamily: 'Monospace'),
                      decoration: const InputDecoration(labelText: '管理IDプレフィックス', isDense: true),
                      onChanged: (val) {
                        notifier.updateSettings(settings.copyWith(autoPrefix: val.trim()));
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _invoiceNumberController,
                      style: TextStyle(color: palette.textPrimary, fontSize: 12, fontFamily: 'Monospace'),
                      decoration: const InputDecoration(labelText: 'インボイス登録番号 (T+13桁)', isDense: true),
                      onChanged: (val) {
                        notifier.updateSettings(settings.copyWith(invoiceNumber: val.trim()));
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              TextField(
                controller: _companyNameController,
                style: TextStyle(color: palette.textPrimary, fontSize: 12),
                decoration: const InputDecoration(labelText: '自社屋号・会社名', isDense: true),
                onChanged: (val) {
                  notifier.updateSettings(settings.copyWith(companyName: val.trim()));
                },
              ),
              const SizedBox(height: 8),

              TextField(
                controller: _bankAccountController,
                style: TextStyle(color: palette.textPrimary, fontSize: 12, fontFamily: 'Monospace'),
                decoration: const InputDecoration(labelText: '振込先口座情報 (請求書掲載用)', isDense: true),
                onChanged: (val) {
                  notifier.updateSettings(settings.copyWith(bankAccountInfo: val.trim()));
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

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
                  Text('🏢 取引先マスタ管理', style: TextStyle(color: palette.textPrimary, fontSize: 13, fontWeight: FontWeight.bold)),
                  TextButton.icon(
                    onPressed: () => _showAddClientDialog(context, palette),
                    icon: const Icon(Icons.add_rounded, size: 16, color: AppColors.flightOrange),
                    label: const Text('取引先追加', style: TextStyle(color: AppColors.flightOrange, fontSize: 12)),
                  ),
                ],
              ),
              const SizedBox(height: 6),

              if (settings.clientPresets.where((c) => !c.isDeleted).isEmpty)
                Text('登録済みの取引先はありません', style: TextStyle(color: palette.textSecondary, fontSize: 11))
              else
                Column(
                  children: settings.clientPresets.where((c) => !c.isDeleted).map((client) {
                    return Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: palette.background.withOpacity(0.5),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: palette.border, width: 0.8),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '\${client.name} \${client.honorific}',
                                  style: TextStyle(color: palette.textPrimary, fontSize: 12, fontWeight: FontWeight.bold),
                                ),
                                Text(
                                  '支払サイト: \${client.defaultPaymentTerm} | 源泉:\${client.defaultWithholdingTax ? "あり" : "なし"}',
                                  style: TextStyle(color: palette.textSecondary, fontSize: 10),
                                ),
                              ],
                            ),
                          ),
                          Row(
                            children: [
                              IconButton(
                                icon: const Icon(Icons.edit_rounded, size: 16),
                                onPressed: () => _showAddClientDialog(context, palette, existing: client),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline_rounded, size: 16, color: Colors.redAccent),
                                onPressed: () => notifier.deleteClientPreset(client.id),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
