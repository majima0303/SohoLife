import 'dart:io';
import 'dart:ui';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/vault/local_device_settings_storage.dart';
import '../settings/settings_provider.dart';
import 'expense_model.dart';
import 'expense_ocr_queue_notifier.dart';

/// 📸 証憑一括アップロード ＆ カメラ連続撮影モーダル (`ReceiptBatchImportSheet`)
class ExpenseBatchImportSheet extends ConsumerStatefulWidget {
  const ExpenseBatchImportSheet({super.key});

  @override
  ConsumerState<ExpenseBatchImportSheet> createState() =>
      _ReceiptBatchImportSheetState();
}

class _ReceiptBatchImportSheetState
    extends ConsumerState<ExpenseBatchImportSheet> {
  final ImagePicker _imagePicker = ImagePicker();
  final List<ImportedReceiptFile> _pendingFiles = [];
  bool _isSubmitting = false;

  bool get _isMobilePlatform =>
      !kIsWeb && (Platform.isIOS || Platform.isAndroid);

  AppThemePalette _resolvePalette(BuildContext context) {
    final appSettings = ref.read(settingsProvider);
    return AppThemePalette.of(
      context,
      appSettings.themeMode,
      colorTheme: appSettings.colorTheme,
    );
  }

  /// 1. ファイルピッカーで画像・PDFを複数選択（全OS共通）
  Future<void> _pickFiles() async {
    final palette = _resolvePalette(context);
    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: true,
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png', 'webp', 'heic', 'pdf'],
        withData: true,
      );

      if (result == null || result.files.isEmpty) return;

      final List<ImportedReceiptFile> added = [];
      for (final file in result.files) {
        Uint8List? bytes = file.bytes;
        if (bytes == null && file.path != null) {
          bytes = await File(file.path!).readAsBytes();
        }
        if (bytes != null && bytes.isNotEmpty) {
          added.add(
            ImportedReceiptFile(
              fileName: file.name,
              bytes: bytes,
              isFromCamera: false,
            ),
          );
        }
      }

      if (added.isNotEmpty && mounted) {
        setState(() => _pendingFiles.addAll(added));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('ファイルの読み込みに失敗しました: $e'),
          backgroundColor: palette.critical,
        ),
      );
    }
  }

  /// 2. 写真ライブラリから画像を複数選択（iOS / Android）
  Future<void> _pickFromGallery() async {
    final palette = _resolvePalette(context);
    try {
      final images = await _imagePicker.pickMultiImage(imageQuality: 85);
      if (images.isEmpty) return;

      final List<ImportedReceiptFile> added = [];
      for (final img in images) {
        final bytes = await img.readAsBytes();
        if (bytes.isNotEmpty) {
          added.add(
            ImportedReceiptFile(
              fileName: img.name,
              bytes: bytes,
              mimeType: img.mimeType,
              isFromCamera: false,
            ),
          );
        }
      }

      if (added.isNotEmpty && mounted) {
        setState(() => _pendingFiles.addAll(added));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('アルバムからの読み込みに失敗しました: $e'),
          backgroundColor: palette.critical,
        ),
      );
    }
  }

  /// 3. カメラ連続シャッター撮影（iOS / Android）
  Future<void> _captureFromCameraLoop() async {
    final appSettings = ref.read(settingsProvider);
    final palette = AppThemePalette.of(
      context,
      appSettings.themeMode,
      colorTheme: appSettings.colorTheme,
    );
    final typo = SohoTypography(palette: palette, scale: appSettings.fontScale);
    bool keepCapturing = true;

    while (keepCapturing && mounted) {
      try {
        final photo = await _imagePicker.pickImage(
          source: ImageSource.camera,
          imageQuality: 85,
        );
        if (photo == null) {
          break;
        }

        final bytes = await photo.readAsBytes();
        if (bytes.isNotEmpty && mounted) {
          setState(() {
            _pendingFiles.add(
              ImportedReceiptFile(
                fileName: photo.name,
                bytes: bytes,
                mimeType: photo.mimeType,
                isFromCamera: true,
              ),
            );
          });
        }

        if (!mounted) break;

        final next = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: palette.card,
            title: Text(
              '📷 撮影完了（現在 ${_pendingFiles.length}枚）',
              style: typo.titleMedium,
            ),
            content: Text('続けて次の領収書を撮影しますか？', style: typo.bodyMedium),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(
                  '撮影終了して確認',
                  style: typo.bodySmall.copyWith(color: palette.textSecondary),
                ),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: palette.primary,
                  foregroundColor: palette.onPrimary,
                ),
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(
                  '次の1枚を撮影',
                  style: typo.bodySmall.copyWith(
                    color: palette.onPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        );
        keepCapturing = next ?? false;
      } catch (e) {
        keepCapturing = false;
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('カメラを起動できませんでした: $e'),
            backgroundColor: palette.critical,
          ),
        );
      }
    }
  }

  /// 一括仮登録 ＆ バックグラウンドOCR解析開始
  Future<void> _submitBatch() async {
    if (_pendingFiles.isEmpty || _isSubmitting) return;
    final palette = _resolvePalette(context);
    setState(() => _isSubmitting = true);
    final messenger = ScaffoldMessenger.of(context);

    try {
      final hasApiKey = ref.read(geminiApiKeyProvider).trim().isNotEmpty;
      final created = await ref
          .read(receiptOcrQueueProvider.notifier)
          .enqueueBatchImport(List.from(_pendingFiles));

      if (!mounted) return;
      Navigator.pop(context, created.length);

      messenger.showSnackBar(
        SnackBar(
          content: Text(
            hasApiKey
                ? '${created.length}件を仮登録し、バックグラウンドでOCR解析を開始しました'
                : '${created.length}件を「未読取」で仮登録しました（APIキー設定後にOCRリトライできます）',
          ),
          backgroundColor: palette.primary,
          duration: const Duration(seconds: 3),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      messenger.showSnackBar(
        SnackBar(
          content: Text('一括登録中にエラーが発生しました: $e'),
          backgroundColor: palette.critical,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final appSettings = ref.watch(settingsProvider);
    final palette = AppThemePalette.of(
      context,
      appSettings.themeMode,
      colorTheme: appSettings.colorTheme,
    );
    final typo = SohoTypography(palette: palette, scale: appSettings.fontScale);
    final hasApiKey = ref.watch(geminiApiKeyProvider).trim().isNotEmpty;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.85,
          ),
          color: palette.card.withValues(alpha: 0.96),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 5,
                  decoration: BoxDecoration(
                    color: palette.border,
                    borderRadius: BorderRadius.circular(2.5),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // ヘッダー
              Row(
                children: [
                  Icon(
                    Icons.document_scanner_rounded,
                    color: palette.primary,
                    size: 22,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _isMobilePlatform
                          ? '📷 領収書 連続撮影・一括取込'
                          : '🖼️ 証憑 一括アップロード（画像・PDF）',
                      style: typo.titleMedium.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      Icons.close_rounded,
                      color: palette.textSecondary,
                    ),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              Divider(color: palette.border, height: 16),

              // APIキー未設定時の案内バナー
              if (!hasApiKey)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: palette.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: palette.primary.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        color: palette.primary,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Gemini APIキーが未設定のため「未読取」として仮登録されます。後から設定画面でキー登録後、OCRリトライで一括解析できます。',
                          style: typo.caption.copyWith(
                            color: palette.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

              // 取り込みアクションボタン群
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (_isMobilePlatform) ...[
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: palette.primary,
                        foregroundColor: palette.onPrimary,
                      ),
                      onPressed: _isSubmitting ? null : _captureFromCameraLoop,
                      icon: const Icon(Icons.camera_alt_rounded, size: 18),
                      label: Text(
                        'カメラ連続撮影',
                        style: typo.bodySmall.copyWith(
                          color: palette.onPrimary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: palette.textPrimary,
                        side: BorderSide(color: palette.border),
                      ),
                      onPressed: _isSubmitting ? null : _pickFromGallery,
                      icon: const Icon(Icons.photo_library_rounded, size: 18),
                      label: Text(
                        '写真ライブラリ複数選択',
                        style: typo.bodySmall.copyWith(
                          color: palette.textPrimary,
                        ),
                      ),
                    ),
                  ],

                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _isMobilePlatform
                          ? palette.textPrimary
                          : palette.onPrimary,
                      backgroundColor: _isMobilePlatform
                          ? null
                          : palette.primary,
                      side: BorderSide(
                        color: _isMobilePlatform
                            ? palette.border
                            : palette.primary,
                      ),
                    ),
                    onPressed: _isSubmitting ? null : _pickFiles,
                    icon: const Icon(Icons.upload_file_rounded, size: 18),
                    label: Text(
                      _isMobilePlatform ? 'PDF・ファイル選択' : 'ファイルを選択（画像・PDF複数可）',
                      style: typo.bodySmall.copyWith(
                        color: _isMobilePlatform
                            ? palette.textPrimary
                            : palette.onPrimary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // 選択済みファイル一覧（電帳法保存区分プレビュー）
              Flexible(
                child: _pendingFiles.isEmpty
                    ? Container(
                        padding: const EdgeInsets.symmetric(vertical: 36),
                        decoration: BoxDecoration(
                          color: palette.background.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: palette.border),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.receipt_long_rounded,
                              size: 36,
                              color: palette.textSecondary.withValues(
                                alpha: 0.6,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '上のボタンから領収書画像（JPG/PNG/HEIC）やPDFを追加してください',
                              textAlign: TextAlign.center,
                              style: typo.bodySmall,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '※画像は「スキャナ保存」、PDFは「電子取引データ」へ自動判定されます',
                              textAlign: TextAlign.center,
                              style: typo.caption.copyWith(
                                color: palette.textSecondary.withValues(
                                  alpha: 0.8,
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: _pendingFiles.length,
                        separatorBuilder: (context, index) =>
                            const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final file = _pendingFiles[index];
                          final storageType = file.detectedStorageType;
                          final isPdf =
                              storageType == ExpenseStorageType.electronic;
                          return Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: palette.background,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: palette.border),
                            ),
                            child: Row(
                              children: [
                                // サムネイルまたはPDFアイコン
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: Container(
                                    width: 44,
                                    height: 44,
                                    color: palette.card,
                                    child: isPdf
                                        ? Icon(
                                            Icons.picture_as_pdf_rounded,
                                            color: palette.primary,
                                            size: 24,
                                          )
                                        : Image.memory(
                                            file.bytes,
                                            fit: BoxFit.cover,
                                            errorBuilder:
                                                (context, error, stack) =>
                                                    const Icon(
                                                      Icons.image_outlined,
                                                      size: 22,
                                                    ),
                                          ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        file.fileName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: typo.bodySmall.copyWith(
                                          color: palette.textPrimary,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color:
                                              (isPdf
                                                      ? palette.info
                                                      : palette.success)
                                                  .withValues(alpha: 0.15),
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                        ),
                                        child: Text(
                                          '電帳法自動判定: ${storageType.label}',
                                          style: typo.badge.copyWith(
                                            color: isPdf
                                                ? palette.info
                                                : palette.success,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  icon: Icon(
                                    Icons.remove_circle_outline_rounded,
                                    color: palette.critical,
                                    size: 20,
                                  ),
                                  tooltip: 'キューから除外',
                                  onPressed: _isSubmitting
                                      ? null
                                      : () {
                                          setState(
                                            () => _pendingFiles.removeAt(index),
                                          );
                                        },
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
              const SizedBox(height: 16),

              // 送信ボタン
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: palette.primary,
                  foregroundColor: palette.onPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: (_pendingFiles.isEmpty || _isSubmitting)
                    ? null
                    : _submitBatch,
                icon: _isSubmitting
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: palette.onPrimary,
                        ),
                      )
                    : const Icon(Icons.auto_awesome_rounded, size: 18),
                label: Text(
                  _pendingFiles.isEmpty
                      ? '証憑を追加してください'
                      : '${_pendingFiles.length}件を一括仮登録 ＆ OCR解析開始',
                  style: typo.bodyMedium.copyWith(
                    color: palette.onPrimary,
                    fontFamily: 'Monospace',
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
