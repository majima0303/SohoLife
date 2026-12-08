import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/vault/receipt_storage_repository.dart';
import 'expense_model.dart';

/// 🖼️ 証憑プレビューウィジェット（分離バイナリ / Base64 両対応 ＆ タップ全画面拡大）
class ReceiptStoragePreviewBox extends ConsumerStatefulWidget {
  final ExpenseRecord record;
  final AppThemePalette palette;
  final double height;
  final Widget? headerTrailing;

  const ReceiptStoragePreviewBox({
    super.key,
    required this.record,
    required this.palette,
    this.height = 180,
    this.headerTrailing,
  });

  @override
  ConsumerState<ReceiptStoragePreviewBox> createState() =>
      _ReceiptStoragePreviewBoxState();
}

class _ReceiptStoragePreviewBoxState
    extends ConsumerState<ReceiptStoragePreviewBox> {
  Uint8List? _bytes;
  bool _isLoading = true;
  bool _isPdf = false;

  @override
  void initState() {
    super.initState();
    _loadReceiptBytes();
  }

  @override
  void didUpdateWidget(covariant ReceiptStoragePreviewBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.record.id != widget.record.id ||
        oldWidget.record.version != widget.record.version ||
        oldWidget.record.ocrStatus != widget.record.ocrStatus ||
        oldWidget.record.receiptIds.join(',') !=
            widget.record.receiptIds.join(',') ||
        oldWidget.record.receiptBase64 != widget.record.receiptBase64) {
      _loadReceiptBytes();
    }
  }

  Future<void> _loadReceiptBytes() async {
    if (mounted) {
      setState(() => _isLoading = true);
    }

    Uint8List? loaded;
    bool isPdfFile = false;

    if (widget.record.receiptIds.isNotEmpty) {
      final blobId = widget.record.receiptIds.first;
      isPdfFile = blobId.toLowerCase().endsWith('.pdf');
      loaded = await ref
          .read(receiptStorageRepositoryProvider)
          .loadBinary(tenantId: widget.record.tenantId, blobId: blobId);
    } else if (widget.record.receiptBase64 != null &&
        widget.record.receiptBase64!.trim().isNotEmpty) {
      try {
        loaded = base64Decode(widget.record.receiptBase64!);
      } catch (_) {
        // Base64デコード失敗時はnull扱い
      }
    }

    if (!mounted) return;
    setState(() {
      _bytes = loaded;
      _isPdf = isPdfFile;
      _isLoading = false;
    });
  }

  void _openFullScreenViewer() {
    if (_bytes == null || _isPdf) return;
    showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => Dialog(
        backgroundColor: Colors.black.withValues(alpha: 0.92),
        insetPadding: const EdgeInsets.all(12),
        child: Stack(
          children: [
            InteractiveViewer(
              minScale: 0.8,
              maxScale: 5.0,
              child: Center(child: Image.memory(_bytes!, fit: BoxFit.contain)),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                icon: const Icon(
                  Icons.close_rounded,
                  color: Colors.white,
                  size: 28,
                ),
                onPressed: () => Navigator.pop(ctx),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: palette.background.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                _isPdf ? Icons.picture_as_pdf_rounded : Icons.image_outlined,
                size: 16,
                color: AppColors.flightOrange,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _isPdf ? '電子取引データ (PDF)' : '証憑スキャン・領収書画像（タップで拡大）',
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              ?widget.headerTrailing,
            ],
          ),
          const SizedBox(height: 8),
          if (_isLoading)
            SizedBox(
              height: widget.height,
              child: const Center(child: CircularProgressIndicator()),
            )
          else if (_bytes == null || _bytes!.isEmpty)
            Container(
              height: 80,
              width: double.infinity,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: palette.border),
              ),
              child: Text(
                widget.record.hasReceipt
                    ? '証憑データの読み込みに失敗しました (${widget.record.receiptIds.join(", ")})'
                    : '証憑データは添付されていません',
                textAlign: TextAlign.center,
                style: TextStyle(color: palette.textSecondary, fontSize: 12),
              ),
            )
          else if (_isPdf)
            Container(
              height: 90,
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: palette.border),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.picture_as_pdf_rounded,
                    size: 36,
                    color: AppColors.flightOrange,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.record.receiptIds.isNotEmpty
                              ? widget.record.receiptIds.first
                              : 'PDF証憑ファイル',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '電子取引データとして分離保存済み (${(_bytes!.length / 1024).toStringAsFixed(1)} KB)',
                          style: TextStyle(
                            color: palette.textSecondary,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            )
          else
            GestureDetector(
              onTap: _openFullScreenViewer,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: double.infinity,
                  height: widget.height,
                  color: Colors.black.withValues(alpha: 0.05),
                  child: Image.memory(
                    _bytes!,
                    width: double.infinity,
                    height: widget.height,
                    fit: BoxFit.contain,
                    errorBuilder:
                        (
                          BuildContext errCtx,
                          Object error,
                          StackTrace? stack,
                        ) => Center(
                          child: Text(
                            '証憑画像をプレビューできません',
                            style: TextStyle(
                              color: palette.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
