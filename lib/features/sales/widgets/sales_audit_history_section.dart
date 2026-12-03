import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../presentation/sales_document_preview_page.dart';
import '../sales_model.dart';

/// 🛡️ 電子帳簿保存法・監査履歴 ＆ 過去版PDF再出力セクション (`spec_sales-v4.md` 準拠)
///
/// SalesRecord に蓄積された全監査ログ（auditLogs）から、
/// 各版（第1版〜現行版）の操作日時・操作種別・理由・操作者IDを表示し、
/// 当時のスナップショットから帳票PDFを忠実に再現・再出力します。
class SalesAuditHistorySection extends StatefulWidget {
  final SalesRecord currentRecord;
  final AppThemePalette palette;

  const SalesAuditHistorySection({
    super.key,
    required this.currentRecord,
    required this.palette,
  });

  @override
  State<SalesAuditHistorySection> createState() =>
      _SalesAuditHistorySectionState();
}

class _SalesAuditHistorySectionState extends State<SalesAuditHistorySection> {
  bool _isExpanded = false;
  final DateFormat _dtFmt = DateFormat('yyyy/MM/dd HH:mm');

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
        return '売上取消 (赤伝)';
      case 'badDebt':
        return '貸倒処理';
      default:
        return action;
    }
  }

  @override
  Widget build(BuildContext context) {
    final logs = widget.currentRecord.auditLogs;
    if (logs.isEmpty) return const SizedBox.shrink();

    final palette = widget.palette;
    final currentVersion = logs.length + 1;

    return Container(
      margin: const EdgeInsets.only(top: 12),
      decoration: BoxDecoration(
        color: palette.background.withOpacity(0.6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: _isExpanded ? AppColors.flightOrange : palette.border,
          width: _isExpanded ? 1.2 : 1.0,
        ),
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => setState(() => _isExpanded = !_isExpanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  const Icon(
                    Icons.history_edu_rounded,
                    size: 18,
                    color: AppColors.flightOrange,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '電子帳簿保存法・改訂履歴 (全$currentVersion版 / ${logs.length}件)',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'Monospace',
                      ),
                    ),
                  ),
                  Icon(
                    _isExpanded ? Icons.expand_less : Icons.expand_more,
                    size: 20,
                    color: palette.textSecondary,
                  ),
                ],
              ),
            ),
          ),
          if (_isExpanded) ...[
            Divider(height: 1, color: palette.border),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 現行版（最新版）カード
                  _buildVersionTile(
                    palette: palette,
                    versionNumber: currentVersion,
                    isCurrent: true,
                    timestampText: _dtFmt.format(
                      widget.currentRecord.updatedAt,
                    ),
                    actionText: '現行保存版',
                    reasonText: logs.last.reason ?? '',
                    operatorId: widget.currentRecord.userId,
                    onPreviewPressed: () {
                      Navigator.push(
                        context,
                        CupertinoPageRoute(
                          builder: (_) => SalesDocumentPreviewPage(
                            record: widget.currentRecord,
                          ),
                        ),
                      );
                    },
                  ),
                  // 過去版（新しい履歴から降順で表示: 第N-1版 -> 第1版）
                  ...List.generate(logs.length, (revIdx) {
                    final logIndex = logs.length - 1 - revIdx;
                    final log = logs[logIndex];
                    final versionNumber = logIndex + 1;

                    return _buildVersionTile(
                      palette: palette,
                      versionNumber: versionNumber,
                      isCurrent: false,
                      timestampText: _dtFmt.format(log.timestamp),
                      actionText: _actionLabel(log.action),
                      reasonText: log.reason ?? '',
                      operatorId: log.operatorUserId,
                      onPreviewPressed: () {
                        Navigator.push(
                          context,
                          CupertinoPageRoute(
                            builder: (_) =>
                                SalesDocumentPreviewPage.fromAuditLog(
                                  auditLog: log,
                                  versionNumber: versionNumber,
                                ),
                          ),
                        );
                      },
                    );
                  }),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildVersionTile({
    required AppThemePalette palette,
    required int versionNumber,
    required bool isCurrent,
    required String timestampText,
    required String actionText,
    required String reasonText,
    required String operatorId,
    required VoidCallback onPreviewPressed,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isCurrent
              ? AppColors.flightOrange.withOpacity(0.5)
              : palette.border,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: isCurrent
                            ? AppColors.flightOrange
                            : Colors.grey.withOpacity(0.25),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        isCurrent
                            ? '第$versionNumber版 (現行)'
                            : '第$versionNumber版',
                        style: TextStyle(
                          color: isCurrent ? Colors.white : palette.textPrimary,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'Monospace',
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '$timestampText / $actionText',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 10,
                        fontFamily: 'Monospace',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  '理由: ${reasonText.isEmpty ? "記録なし" : reasonText} (操作者: $operatorId)',
                  style: TextStyle(color: palette.textPrimary, fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              side: BorderSide(
                color: isCurrent ? AppColors.flightOrange : palette.border,
              ),
            ),
            onPressed: onPreviewPressed,
            icon: Icon(
              Icons.picture_as_pdf_rounded,
              size: 14,
              color: isCurrent ? AppColors.flightOrange : palette.textPrimary,
            ),
            label: Text(
              isCurrent ? '現行PDF' : '第$versionNumber版再現',
              style: TextStyle(
                fontSize: 10,
                color: isCurrent ? AppColors.flightOrange : palette.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
