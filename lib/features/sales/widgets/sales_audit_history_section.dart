import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/presentation/soho_document_preview_page.dart';
import '../../../core/theme/app_colors.dart';
import '../../settings/settings_provider.dart';
import '../sales_model.dart';
import '../sales_provider.dart';

/// 🔒 電子帳簿保存法・改訂履歴セクション (SalesAuditHistorySection)
class SalesAuditHistorySection extends ConsumerWidget {
  final SalesRecord currentRecord;
  final AppThemePalette palette;

  const SalesAuditHistorySection({
    super.key,
    required this.currentRecord,
    required this.palette,
  });

  String _actionLabel(String action) {
    switch (action) {
      case 'confirmBill':
        return '請求確定';
      case 'update':
        return '内容訂正';
      case 'paymentEntry':
        return '一部入金消込';
      case 'statusChange':
        return '入金完了消込';
      case 'cancel':
        return '売上取消（赤伝）';
      case 'badDebt':
        return '貸倒処理';
      default:
        return '変更記録';
    }
  }

  /// 内部UIDをユーザー表示名へ変換（UID完全非表示・未設定時は「管理者」）
  String _resolveOperatorDisplayName(AppSettings settings) {
    final fallbackName = settings.employeeName.trim();
    return fallbackName.isNotEmpty ? fallbackName : '管理者';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final logs = currentRecord.auditLogs;
    if (logs.isEmpty) return const SizedBox.shrink();

    final appSettings = ref.watch(settingsProvider);
    final totalVersions = logs.length + 1;
    final operatorName = _resolveOperatorDisplayName(appSettings);

    return Container(
      decoration: BoxDecoration(
        color: palette.background.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 12),
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          leading: const Icon(
            Icons.history_edu_rounded,
            color: AppColors.flightOrange,
            size: 18,
          ),
          title: Text(
            '電子帳簿保存法・改訂履歴（現行: 第$totalVersions版 / 過去${logs.length}件）',
            style: TextStyle(
              color: palette.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
          children: [
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: AppColors.flightOrange.withValues(alpha: 0.5),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.flightOrange,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      '第$totalVersions版 (現行)',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'Monospace',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '最終更新: ${DateFormat('yyyy/MM/dd HH:mm').format(currentRecord.updatedAt)}',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 11,
                        fontFamily: 'Monospace',
                      ),
                    ),
                  ),
                ],
              ),
            ),
            ...logs.asMap().entries.toList().reversed.map((entry) {
              final idx = entry.key;
              final log = entry.value;
              final versionNum = idx + 1;

              return Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: palette.card,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: palette.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: palette.textSecondary.withValues(
                                  alpha: 0.15,
                                ),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                '第$versionNum版',
                                style: TextStyle(
                                  color: palette.textPrimary,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: 'Monospace',
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _actionLabel(log.action),
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          icon: const Icon(
                            Icons.picture_as_pdf_rounded,
                            size: 13,
                            color: AppColors.flightOrange,
                          ),
                          label: Text(
                            '第$versionNum版再現',
                            style: const TextStyle(fontSize: 10),
                          ),
                          onPressed: () {
                            final pastRecord = SalesRecord.fromJson(
                              log.snapshotBefore,
                            );
                            final docTitle = pastRecord.isEstimateRecord
                                ? '御見積書'
                                : '適格請求書';
                            Navigator.push(
                              context,
                              CupertinoPageRoute(
                                builder: (_) => SohoDocumentPreviewPage(
                                  title:
                                      '$docTitle (${pastRecord.displayCode} / 第$versionNum版)',
                                  pdfFileName:
                                      '${pastRecord.displayCode}_v$versionNum.pdf',
                                  buildPdf: (_) => ref
                                      .read(salesPdfGeneratorProvider)
                                      .generateDocumentPdf(
                                        record: pastRecord,
                                        currentSettings: ref.read(
                                          settingsProvider,
                                        ),
                                      ),
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${DateFormat('yyyy/MM/dd HH:mm').format(log.timestamp)}  (操作者: $operatorName)',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 10,
                        fontFamily: 'Monospace',
                      ),
                    ),
                    if (log.reason != null &&
                        log.reason!.trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        '理由: ${log.reason}',
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}
