import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import '../../features/settings/settings_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// 📄 全モジュール共通・帳票PDFプレビュー画面 (`SohoDocumentPreviewPage`)
///
/// 売上（見積書・適格請求書）、勤怠（月次勤務表）、給与（給与明細書）、年末調整（源泉徴収票）など
/// すべての帳票PDF生成サービスから共通で呼び出される汎用プレビュー器。
class SohoDocumentPreviewPage extends ConsumerWidget {
  final String title;
  final String pdfFileName;
  final Future<Uint8List> Function(PdfPageFormat format) buildPdf;

  const SohoDocumentPreviewPage({
    super.key,
    required this.title,
    required this.pdfFileName,
    required this.buildPdf,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = AppThemePalette.fromMode(
      ref.watch(settingsProvider.select((s) => s.themeMode)),
    );

    return Scaffold(
      backgroundColor: palette.background,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(56),
        child: ClipRRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
            child: AppBar(
              backgroundColor: palette.card.withOpacity(0.85),
              elevation: 0,
              iconTheme: IconThemeData(color: palette.textPrimary),
              title: Text(
                title,
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'Monospace',
                ),
              ),
            ),
          ),
        ),
      ),
      body: PdfPreview(
        build: buildPdf,
        pdfFileName: pdfFileName,
        initialPageFormat: PdfPageFormat.a4,
        canChangePageFormat: false,
        canChangeOrientation: false,
        canDebug: false,
        allowPrinting: true,
        allowSharing: true,
        loadingWidget: const Center(
          child: CircularProgressIndicator(color: AppColors.flightOrange),
        ),
        onError: (context, error) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'PDFの生成に失敗しました。\n$error',
              textAlign: TextAlign.center,
              style: TextStyle(color: palette.textPrimary, fontSize: 12),
            ),
          ),
        ),
      ),
    );
  }
}
