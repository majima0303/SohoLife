import 'dart:ui';
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// 🗑️ 全モジュール共通・削除確認アラートダイアログ (`spec_core-v4.md` 2.2 準拠)
/// すりガラス背景 (`BackdropFilter`) ＋ 対象識別情報 ＋ 警告強調ボタンを備える
class SohoConfirmDeleteDialog {
  static Future<bool> show(
    BuildContext context, {
    required String title,
    required String itemName,
    required String message,
    String confirmLabel = '削除する',
    Color confirmColor = AppColors.errorRed,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        return BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: AlertDialog(
            backgroundColor: Theme.of(dialogContext).cardColor.withOpacity(0.92),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: confirmColor.withOpacity(0.6),
                width: 1.5,
              ),
            ),
            title: Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: confirmColor, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontFamily: 'Monospace',
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: confirmColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: confirmColor.withOpacity(0.3)),
                  ),
                  child: Text(
                    itemName,
                    style: TextStyle(
                      fontFamily: 'Monospace',
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: confirmColor,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  message,
                  style: const TextStyle(fontSize: 12, height: 1.5),
                ),
              ],
            ),
            actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text(
                  'キャンセル',
                  style: TextStyle(fontFamily: 'Monospace', fontSize: 12),
                ),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: confirmColor,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(
                  confirmLabel,
                  style: const TextStyle(
                    fontFamily: 'Monospace',
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
    return result ?? false;
  }
}
