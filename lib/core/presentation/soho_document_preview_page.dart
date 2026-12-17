// ==========================================
// FILE: lib/core/widgets/soho_document_preview_page.dart (1/2)
// ==========================================
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import '../../features/settings/settings_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// 📄 SOHO LIFE 全帳票共通 PDF プレビュー＆印刷・共有画面（A4固定）
class SohoDocumentPreviewPage extends ConsumerWidget {
  final String title;
  final String fileName;
  final Future<Uint8List> Function() buildPdf;

  const SohoDocumentPreviewPage({
    super.key,
    required this.title,
    required this.fileName,
    required this.buildPdf,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final palette = AppThemePalette.of(
      context,
      settings.themeMode,
      colorTheme: settings.colorTheme,
    );
    final typo = SohoTypography(palette: palette, scale: settings.fontScale);

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.card.withValues(alpha: 0.90),
        elevation: 0,
        iconTheme: IconThemeData(color: palette.textPrimary),
        titleSpacing: 4,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: palette.primaryContainer,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                Icons.picture_as_pdf_rounded,
                color: palette.primary,
                size: 18,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: typo.titleMedium.copyWith(fontFamily: 'Monospace'),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: palette.primary,
                foregroundColor: palette.onPrimary,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: () async {
                final bytes = await buildPdf();
                await Printing.sharePdf(bytes: bytes, filename: fileName);
              },
              icon: const Icon(Icons.share_rounded, size: 16),
              label: Text(
                'PDF保存・送信',
                style: typo.bodySmall.copyWith(
                  color: palette.onPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
      // ==========================================
      // FILE: lib/core/widgets/soho_document_preview_page.dart (2/2)
      // ==========================================
      body: PdfPreview(
        build: (_) => buildPdf(),
        pdfFileName: fileName,
        initialPageFormat: PdfPageFormat.a4,
        canChangePageFormat: false,
        canChangeOrientation: false,
        canDebug: false,
        allowPrinting: true,
        allowSharing: true,
        loadingWidget: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: palette.primary),
              const SizedBox(height: 12),
              Text(
                'A4帳票PDFを生成しています...',
                style: typo.bodySmall.copyWith(fontFamily: 'Monospace'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
