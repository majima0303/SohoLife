// ==========================================
// FILE: lib/core/widgets/soho_confirm_delete_dialog.dart (1/1)
// ==========================================
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/settings/settings_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// 🗑️ 全モジュール共通・削除確認アラートダイアログ
class SohoConfirmDeleteDialog {
  static Future<bool> show(
    BuildContext context, {
    required String title,
    required String itemName,
    required String message,
    String confirmLabel = '削除する',
    Color? confirmColor,
  }) async {
    final container = ProviderScope.containerOf(context);
    final settings = container.read(settingsProvider);
    final palette = AppThemePalette.of(
      context,
      settings.themeMode,
      colorTheme: settings.colorTheme,
    );
    final typo = SohoTypography(palette: palette, scale: settings.fontScale);
    final effectiveConfirmColor = confirmColor ?? palette.critical;

    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        return BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: AlertDialog(
            backgroundColor: palette.card.withValues(alpha: 0.94),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: effectiveConfirmColor.withValues(alpha: 0.65),
                width: 1.5,
              ),
            ),
            title: Row(
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  color: effectiveConfirmColor,
                  size: 22,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: typo.titleMedium.copyWith(fontFamily: 'Monospace'),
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
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: effectiveConfirmColor.withValues(
                      alpha: palette.isLight ? 0.12 : 0.22,
                    ),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: effectiveConfirmColor.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Text(
                    itemName,
                    style: typo.bodyMedium.copyWith(
                      fontFamily: 'Monospace',
                      fontWeight: FontWeight.bold,
                      color: effectiveConfirmColor,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(message, style: typo.bodySmall.copyWith(height: 1.5)),
              ],
            ),
            actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(
                  'キャンセル',
                  style: typo.bodySmall.copyWith(fontFamily: 'Monospace'),
                ),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.errorRed,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(
                  confirmLabel,
                  style: typo.bodySmall.copyWith(
                    fontFamily: 'Monospace',
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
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
