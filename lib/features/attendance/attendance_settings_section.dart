import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/soho_responsive_widgets.dart';
import '../settings/settings_provider.dart';
import 'attendance_model.dart';
import 'attendance_provider.dart';

/// ⚙️ 勤怠専用設定UIセクション（設定画面の動的アコーディオン挿入用）
class AttendanceSettingsSection extends ConsumerStatefulWidget {
  const AttendanceSettingsSection({super.key});

  @override
  ConsumerState<AttendanceSettingsSection> createState() =>
      _AttendanceSettingsSectionState();
}

class _AttendanceSettingsSectionState
    extends ConsumerState<AttendanceSettingsSection> {
  late TextEditingController _prefixController;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(attendanceSettingsProvider);
    _prefixController = TextEditingController(text: settings.autoPrefix);
  }

  @override
  void dispose() {
    _prefixController.dispose();
    super.dispose();
  }

  BoxDecoration _buildInputDecoration(AppThemePalette palette) {
    return BoxDecoration(
      color: palette.background,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: palette.border, width: 1.2),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(attendanceSettingsProvider);
    final notifier = ref.read(attendanceSettingsProvider.notifier);
    final themeMode = ref.watch(settingsProvider.select((s) => s.themeMode));
    final palette = AppThemePalette.of(context, themeMode);

    final labelStyle = TextStyle(
      color: palette.textSecondary,
      fontSize: 12,
      fontFamily: 'Monospace',
      fontWeight: FontWeight.w600,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. 自動採番キープレフィックス
        Text('自動採番キープレフィックス', style: labelStyle),
        const SizedBox(height: 6),
        CupertinoTextField(
          controller: _prefixController,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          placeholder: '例: ATT',
          placeholderStyle: TextStyle(
            color: palette.textSecondary.withValues(alpha: 0.7),
            fontSize: 13,
          ),
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 14,
            fontWeight: FontWeight.w600,
            fontFamily: 'Monospace',
          ),
          decoration: _buildInputDecoration(palette),
          onChanged: (val) {
            notifier.updateAutoPrefix(val);
          },
        ),
        const SizedBox(height: 16),
        // 2. 時間計算・丸め単位設定 (0.1h vs 0.5h)
        Text('時間計算・端数丸め単位設定', style: labelStyle),
        const SizedBox(height: 6),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<TimeRoundingUnit>(
            segments: TimeRoundingUnit.values.map((unit) {
              return ButtonSegment<TimeRoundingUnit>(
                value: unit,
                label: Text(
                  unit.label,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                icon: const Icon(Icons.access_time_rounded, size: 16),
              );
            }).toList(),
            selected: {settings.roundingUnit},
            onSelectionChanged: (set) {
              if (set.isNotEmpty) {
                notifier.updateRoundingUnit(set.first);
              }
            },
          ),
        ),
        const SizedBox(height: 16),

        // 3. 標準出勤シフト時間
        Text(
          '標準シフト実労働時間: ${settings.defaultShiftHours.toStringAsFixed(1)} 時間',
          style: labelStyle,
        ),
        const SizedBox(height: 4),
        SliderTheme(
          data: SliderThemeData(
            activeTrackColor: AppColors.flightOrange,
            thumbColor: AppColors.flightOrange,
            inactiveTrackColor: palette.border,
          ),
          child: Slider(
            value: settings.defaultShiftHours,
            min: 1.0,
            max: 16.0,
            divisions: 30,
            label: '${settings.defaultShiftHours.toStringAsFixed(1)} h',
            onChanged: (val) {
              notifier.updateDefaultShiftHours(
                double.parse(val.toStringAsFixed(1)),
              );
            },
          ),
        ),
        const SizedBox(height: 16),

        // 4. 案件プリセットマスタ (TaskPresets)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('工数配分 案件プリセットマスタ', style: labelStyle),
            IconButton(
              icon: const Icon(
                Icons.add_circle_outline_rounded,
                color: AppColors.flightOrange,
                size: 20,
              ),
              onPressed: () {
                _showTaskPresetEditSheet(context, palette, notifier, null);
              },
              tooltip: '新規案件プリセット追加',
            ),
          ],
        ),
        const SizedBox(height: 4),
        if (settings.taskPresets.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8.0),
            child: Text(
              '登録されている案件プリセットはありません。',
              style: TextStyle(color: palette.textSecondary, fontSize: 12),
            ),
          )
        else
          Column(
            children: settings.taskPresets.map((preset) {
              return Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: palette.background,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: palette.border),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: preset.isBillable
                            ? AppColors.successGreen.withValues(alpha: 0.18)
                            : palette.textSecondary.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: preset.isBillable
                              ? AppColors.successGreen.withValues(alpha: 0.5)
                              : palette.border,
                          width: 0.8,
                        ),
                      ),
                      child: Text(
                        preset.isBillable ? '課金対象' : '非課金',
                        style: TextStyle(
                          color: preset.isBillable
                              ? AppColors.successGreen
                              : palette.textSecondary,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        preset.name,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      preset.id,
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 11,
                        fontFamily: 'Monospace',
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      color: palette.textSecondary,
                      onPressed: () {
                        _showTaskPresetEditSheet(
                          context,
                          palette,
                          notifier,
                          preset,
                        );
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline_rounded, size: 16),
                      color: AppColors.errorRed,
                      onPressed: () {
                        notifier.deleteTaskPreset(preset.id);
                      },
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        const SizedBox(height: 16),

        // 5. GPS 職場拠点設定 (GpsPreset)
        Text('GPS 自動打刻 職場拠点検知設定', style: labelStyle),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: palette.background,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: palette.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.my_location_rounded,
                    color: AppColors.flightOrange,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      settings.gpsLocation != null
                          ? '${settings.gpsLocation!.name} (半径 ${settings.gpsLocation!.radiusMeters.toInt()}m)'
                          : '拠点未設定 (GPS連動オフ)',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              if (settings.gpsLocation != null) ...[
                const SizedBox(height: 6),
                Text(
                  '緯度: ${settings.gpsLocation!.latitude.toStringAsFixed(5)}, 経度: ${settings.gpsLocation!.longitude.toStringAsFixed(5)}',
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 11,
                    fontFamily: 'Monospace',
                  ),
                ),
              ],
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    _showGpsPresetSheet(
                      context,
                      palette,
                      notifier,
                      settings.gpsLocation,
                    );
                  },
                  icon: const Icon(Icons.pin_drop_rounded, size: 16),
                  label: Text(
                    settings.gpsLocation != null ? '職場拠点を変更' : '現在地を職場拠点として登録',
                    style: const TextStyle(fontSize: 12),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.flightOrange,
                    side: const BorderSide(color: AppColors.flightOrange),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _showTaskPresetEditSheet(
    BuildContext context,
    AppThemePalette palette,
    AttendanceSettingsNotifier notifier,
    TaskPreset? existingPreset,
  ) {
    final isEditing = existingPreset != null;
    final nameController = TextEditingController(
      text: existingPreset?.name ?? '',
    );
    final idController = TextEditingController(
      text:
          existingPreset?.id ??
          'TP-${DateTime.now().millisecondsSinceEpoch.toString().substring(8)}',
    );
    bool isBillable = existingPreset?.isBillable ?? true;

    showSohoAdaptiveSheet<void>(
      context: context,
      palette: palette,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                isEditing ? '案件プリセット編集' : '新規案件プリセット追加',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 14),
              CupertinoTextField(
                controller: idController,
                enabled: !isEditing,
                placeholder: '識別ID (例: TP-01)',
                placeholderStyle: TextStyle(
                  color: palette.textSecondary.withValues(alpha: 0.7),
                  fontSize: 13,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 13,
                  fontFamily: 'Monospace',
                ),
                decoration: _buildInputDecoration(palette),
              ),
              const SizedBox(height: 10),
              CupertinoTextField(
                controller: nameController,
                placeholder: '案件名 / 業務名 (例: 受託システム開発)',
                placeholderStyle: TextStyle(
                  color: palette.textSecondary.withValues(alpha: 0.7),
                  fontSize: 13,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
                decoration: _buildInputDecoration(palette),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '請求・課金対象フラグ',
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  CupertinoSwitch(
                    value: isBillable,
                    activeTrackColor: AppColors.flightOrange,
                    onChanged: (val) {
                      setSheetState(() {
                        isBillable = val;
                      });
                    },
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(sheetCtx),
                    child: Text(
                      'キャンセル',
                      style: TextStyle(color: palette.textSecondary),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: () {
                      final name = nameController.text.trim();
                      final id = idController.text.trim();
                      if (name.isNotEmpty && id.isNotEmpty) {
                        final preset = TaskPreset(
                          id: id,
                          name: name,
                          isBillable: isBillable,
                        );
                        if (isEditing) {
                          notifier.updateTaskPreset(preset);
                        } else {
                          notifier.addTaskPreset(preset);
                        }
                        Navigator.pop(sheetCtx);
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.flightOrange,
                      foregroundColor: Colors.white,
                    ),
                    child: const Text('保存'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showGpsPresetSheet(
    BuildContext context,
    AppThemePalette palette,
    AttendanceSettingsNotifier notifier,
    GpsPreset? existingGps,
  ) {
    final nameController = TextEditingController(
      text: existingGps?.name ?? '自宅オフィス',
    );
    final latController = TextEditingController(
      text: (existingGps?.latitude ?? 35.681237).toStringAsFixed(6),
    );
    final lngController = TextEditingController(
      text: (existingGps?.longitude ?? 139.767125).toStringAsFixed(6),
    );
    final radiusController = TextEditingController(
      text: (existingGps?.radiusMeters ?? 100.0).toStringAsFixed(0),
    );

    showSohoAdaptiveSheet<void>(
      context: context,
      palette: palette,
      builder: (sheetCtx) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'GPS 職場拠点設定',
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 14),
            CupertinoTextField(
              controller: nameController,
              placeholder: '拠点名 (例: 東京メインオフィス)',
              placeholderStyle: TextStyle(
                color: palette.textSecondary.withValues(alpha: 0.7),
                fontSize: 13,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
              decoration: _buildInputDecoration(palette),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: CupertinoTextField(
                    controller: latController,
                    placeholder: '緯度 (Latitude)',
                    placeholderStyle: TextStyle(
                      color: palette.textSecondary.withValues(alpha: 0.7),
                      fontSize: 12,
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 12,
                      fontFamily: 'Monospace',
                    ),
                    decoration: _buildInputDecoration(palette),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: CupertinoTextField(
                    controller: lngController,
                    placeholder: '経度 (Longitude)',
                    placeholderStyle: TextStyle(
                      color: palette.textSecondary.withValues(alpha: 0.7),
                      fontSize: 12,
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 12,
                      fontFamily: 'Monospace',
                    ),
                    decoration: _buildInputDecoration(palette),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            CupertinoTextField(
              controller: radiusController,
              placeholder: '自動検知半径 (メートル, 例: 100)',
              placeholderStyle: TextStyle(
                color: palette.textSecondary.withValues(alpha: 0.7),
                fontSize: 13,
              ),
              keyboardType: TextInputType.number,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 13,
                fontFamily: 'Monospace',
              ),
              decoration: _buildInputDecoration(palette),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(sheetCtx),
                  child: Text(
                    'キャンセル',
                    style: TextStyle(color: palette.textSecondary),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () {
                    final name = nameController.text.trim();
                    final lat =
                        double.tryParse(latController.text) ?? 35.681237;
                    final lng =
                        double.tryParse(lngController.text) ?? 139.767125;
                    final radius =
                        double.tryParse(radiusController.text) ?? 100.0;
                    if (name.isNotEmpty) {
                      notifier.updateGpsLocation(
                        GpsPreset(
                          name: name,
                          latitude: lat,
                          longitude: lng,
                          radiusMeters: radius,
                        ),
                      );
                      Navigator.pop(sheetCtx);
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.flightOrange,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('設定保存'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
