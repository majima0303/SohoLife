import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../settings/settings_provider.dart';
import '../sales_model.dart';
import '../sales_provider.dart';

/// 📄 見積書・適格請求書 PDF プレビュー画面 (`spec_sales-v4.md` 7.4 準拠)
///
/// 現在の SalesRecord、または監査履歴（SalesAuditLog）の過去スナップショットから
/// A4帳票PDFをリアルタイム描画し、印刷・PDF保存・共有を行います。
/// （再発行時も確定済み日付を維持し、データ更新や監査ログ追記は行いません）
class SalesDocumentPreviewPage extends ConsumerWidget {
  final SalesRecord record;
  final int? historyVersionNumber;

  const SalesDocumentPreviewPage({
    super.key,
    required this.record,
    this.historyVersionNumber,
  });

  /// 監査履歴（SalesAuditLog）の snapshotBefore から過去版プレビュー画面を構築
  factory SalesDocumentPreviewPage.fromAuditLog({
    Key? key,
    required SalesAuditLog auditLog,
    required int versionNumber,
  }) {
    final restoredRecord = SalesRecord.fromJson(auditLog.snapshotBefore);
    return SalesDocumentPreviewPage(
      key: key,
      record: restoredRecord,
      historyVersionNumber: versionNumber,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final palette = AppThemePalette.of(context, settings.themeMode);
    final generator = ref.watch(pdfDocumentGeneratorProvider);

    final isEstimate = record.isEstimateRecord;
    final docTypeLabel = isEstimate ? '御見積書' : '適格請求書';
    final fileName = '${docTypeLabel}_${record.displayCode}.pdf';

    return Scaffold(
      backgroundColor: palette.background,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
            child: AppBar(
              backgroundColor: palette.card.withOpacity(0.85),
              elevation: 0,
              iconTheme: IconThemeData(color: palette.textPrimary),
              title: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$docTypeLabel プレビュー',
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          record.displayCode,
                          style: TextStyle(
                            color: palette.textSecondary,
                            fontSize: 11,
                            fontFamily: 'Monospace',
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (historyVersionNumber != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.flightOrange,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '第$historyVersionNumber版',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'Monospace',
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
      body: PdfPreview(
        pdfFileName: fileName,
        canChangePageFormat: false,
        canChangeOrientation: false,
        canDebug: false,
        initialPageFormat: PdfPageFormat.a4,
        allowPrinting: true,
        allowSharing: true,
        scrollViewDecoration: BoxDecoration(color: palette.background),
        loadingWidget: const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: AppColors.flightOrange),
              SizedBox(height: 12),
              Text(
                '帳票PDFを生成中...',
                style: TextStyle(fontFamily: 'Monospace', fontSize: 12),
              ),
            ],
          ),
        ),
        onError: (context, error) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'PDFの生成に失敗しました。\nフォントファイル(assets/fonts/NotoSansJP-*.ttf)の配置とpubspec.yamlをご確認ください。\n\n詳細: $error',
              style: const TextStyle(
                color: AppColors.errorRed,
                fontSize: 12,
                fontFamily: 'Monospace',
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ),
        build: (format) async {
          final Uint8List pdfBytes = await generator.generateDocumentPdf(
            record: record,
            currentSettings: settings,
            historyVersionNumber: historyVersionNumber,
          );
          return pdfBytes;
        },
      ),
    );
  }
}
