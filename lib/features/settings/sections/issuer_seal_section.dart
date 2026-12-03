import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/soho_confirm_delete_dialog.dart';
import '../settings_provider.dart';

/// 🏢 グループA-2：帳票発行者情報 ＆ 自社印影登録セクション (見積書・適格請求書共通基盤)
class IssuerSealSection extends ConsumerStatefulWidget {
  const IssuerSealSection({super.key});

  @override
  ConsumerState<IssuerSealSection> createState() => _IssuerSealSectionState();
}

class _IssuerSealSectionState extends ConsumerState<IssuerSealSection> {
  final ImagePicker _picker = ImagePicker();
  bool _isExpanded = false;

  Future<void> _pickAndSaveSealImage(SettingsNotifier notifier) async {
    try {
      final XFile? picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 90,
      );
      if (picked == null) return;

      final Uint8List bytes = await picked.readAsBytes();
      await notifier.updateCompanySeal(bytes);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('自社印影を登録しました（帳票PDF出力に反映されます）'),
            backgroundColor: AppColors.successGreen,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('画像の読み込みに失敗しました: $e'),
            backgroundColor: AppColors.errorRed,
          ),
        );
      }
    }
  }

  Future<void> _confirmAndRemoveSeal(SettingsNotifier notifier) async {
    final confirmed = await SohoConfirmDeleteDialog.show(
      context,
      title: '自社印影の削除',
      itemName: '登録済み自社印影画像',
      message:
          '登録中の印影画像を削除します。\n※確定済みの過去帳票スナップショットには影響しませんが、新規発行帳票は印影枠非表示となります。',
      confirmLabel: '削除する',
      confirmColor: AppColors.warningOrange,
    );
    if (!confirmed) return;

    await notifier.removeCompanySeal();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('自社印影を削除しました'),
          backgroundColor: AppColors.warningOrange,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final hasSeal = s.companySealId != null && s.companySealId!.isNotEmpty;

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: _isExpanded ? AppColors.flightOrange : AppColors.borderNavy,
          width: _isExpanded ? 1.2 : 1.0,
        ),
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => setState(() => _isExpanded = !_isExpanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  const Icon(
                    Icons.verified_user_outlined,
                    size: 18,
                    color: AppColors.flightOrange,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      '帳票発行者情報・自社印影設定',
                      style: TextStyle(
                        fontFamily: 'Monospace',
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: hasSeal
                          ? AppColors.successGreen.withOpacity(0.18)
                          : Colors.grey.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      hasSeal ? '印影登録済' : '印影未登録',
                      style: TextStyle(
                        fontFamily: 'Monospace',
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: hasSeal ? AppColors.successGreen : Colors.grey,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    _isExpanded ? Icons.expand_less : Icons.expand_more,
                    size: 20,
                  ),
                ],
              ),
            ),
          ),
          if (_isExpanded) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '適格請求書（インボイス登録番号 T+13桁）',
                    style: TextStyle(fontSize: 11, fontFamily: 'Monospace'),
                  ),
                  const SizedBox(height: 4),
                  TextFormField(
                    initialValue: s.invoiceNumber,
                    style: const TextStyle(
                      fontFamily: 'Monospace',
                      fontSize: 13,
                    ),
                    decoration: InputDecoration(
                      hintText: 'T1234567890123',
                      filled: true,
                      border: const OutlineInputBorder(),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      errorText: s.isValidInvoiceNumber
                          ? null
                          : 'T + 13桁の半角数字で入力してください',
                    ),
                    onChanged: (val) =>
                        notifier.updateIssuerDetails(invoiceNumber: val),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              '郵便番号',
                              style: TextStyle(
                                fontSize: 11,
                                fontFamily: 'Monospace',
                              ),
                            ),
                            const SizedBox(height: 4),
                            TextFormField(
                              initialValue: s.postalCode,
                              style: const TextStyle(
                                fontFamily: 'Monospace',
                                fontSize: 13,
                              ),
                              decoration: const InputDecoration(
                                hintText: '100-0001',
                                filled: true,
                                border: OutlineInputBorder(),
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                              ),
                              onChanged: (val) =>
                                  notifier.updateIssuerDetails(postalCode: val),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 3,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              '電話番号',
                              style: TextStyle(
                                fontSize: 11,
                                fontFamily: 'Monospace',
                              ),
                            ),
                            const SizedBox(height: 4),
                            TextFormField(
                              initialValue: s.phoneNumber,
                              style: const TextStyle(
                                fontFamily: 'Monospace',
                                fontSize: 13,
                              ),
                              decoration: const InputDecoration(
                                hintText: '03-0000-0000',
                                filled: true,
                                border: OutlineInputBorder(),
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                              ),
                              onChanged: (val) => notifier.updateIssuerDetails(
                                phoneNumber: val,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    '所在地（住所）',
                    style: TextStyle(fontSize: 11, fontFamily: 'Monospace'),
                  ),
                  const SizedBox(height: 4),
                  TextFormField(
                    initialValue: s.address,
                    style: const TextStyle(fontSize: 13),
                    decoration: const InputDecoration(
                      hintText: '東京都千代田区千代田1-1',
                      filled: true,
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                    ),
                    onChanged: (val) =>
                        notifier.updateIssuerDetails(address: val),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    '振込先口座情報（請求書印字用）',
                    style: TextStyle(fontSize: 11, fontFamily: 'Monospace'),
                  ),
                  const SizedBox(height: 4),
                  TextFormField(
                    initialValue: s.bankAccountInfo,
                    maxLines: 2,
                    style: const TextStyle(
                      fontFamily: 'Monospace',
                      fontSize: 12,
                    ),
                    decoration: const InputDecoration(
                      hintText: '〇〇銀行 〇〇支店 普通 1234567 カ）ソーホーライフ',
                      filled: true,
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                    ),
                    onChanged: (val) =>
                        notifier.updateIssuerDetails(bankAccountInfo: val),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    '自社印影（透過PNG推奨 / 未登録時は帳票枠非表示）',
                    style: TextStyle(fontSize: 11, fontFamily: 'Monospace'),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppColors.borderNavy),
                        ),
                        child: FutureBuilder<Uint8List?>(
                          future: notifier.loadCurrentCompanySealBytes(),
                          builder: (context, snapshot) {
                            final bytes = snapshot.data;
                            if (bytes == null) {
                              return const Center(
                                child: Text(
                                  '未登録',
                                  style: TextStyle(
                                    color: Colors.grey,
                                    fontSize: 10,
                                    fontFamily: 'Monospace',
                                  ),
                                ),
                              );
                            }
                            return Padding(
                              padding: const EdgeInsets.all(4),
                              child: Image.memory(bytes, fit: BoxFit.contain),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              icon: const Icon(Icons.upload_file, size: 16),
                              label: Text(
                                hasSeal ? '印影を変更' : '印影画像を選択',
                                style: const TextStyle(fontSize: 12),
                              ),
                              onPressed: () => _pickAndSaveSealImage(notifier),
                            ),
                            if (hasSeal)
                              OutlinedButton.icon(
                                icon: const Icon(
                                  Icons.delete_outline,
                                  size: 16,
                                  color: AppColors.warningOrange,
                                ),
                                label: const Text(
                                  '削除',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AppColors.warningOrange,
                                  ),
                                ),
                                onPressed: () =>
                                    _confirmAndRemoveSeal(notifier),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
