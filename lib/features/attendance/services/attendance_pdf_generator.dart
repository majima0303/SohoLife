import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/vault/receipt_storage_repository.dart';
import '../../settings/settings_provider.dart';
import '../attendance_model.dart';

/// 📄 月次勤務表・作業報告書 PDF 動的生成サービス (`AttendancePdfGenerator`)
///
/// 勤怠明細（AttendanceRecord）と案件別工数配分（TaskAllocation）、
/// 共通設定（AppSettings）の事業者情報・自社印影から完全オフラインでA4 PDFを生成します。
class AttendancePdfGenerator {
  final ReceiptStorageRepository _receiptStorage;

  AttendancePdfGenerator(this._receiptStorage);

  static pw.Font? _cachedRegularFont;
  static pw.Font? _cachedBoldFont;

  final DateFormat _dateFmt = DateFormat('yyyy年MM月dd日');

  Future<void> _ensureFontsLoaded() async {
    if (_cachedRegularFont != null && _cachedBoldFont != null) return;
    final regularData = await rootBundle.load(
      'assets/fonts/NotoSansJP-Regular.ttf',
    );
    final boldData = await rootBundle.load('assets/fonts/NotoSansJP-Bold.ttf');
    _cachedRegularFont = pw.Font.ttf(regularData);
    _cachedBoldFont = pw.Font.ttf(boldData);
  }

  /// 指定月の月次勤務表・作業報告書 PDF (`Uint8List`) を生成
  Future<Uint8List> generateMonthlyReportPdf({
    required DateTime targetMonth,
    required Map<String, AttendanceRecord> attendanceMap,
    required AttendanceSettings attendanceSettings,
    required AppSettings appSettings,
    String? filterTaskPresetId,
    String? filterTaskName,
  }) async {
    await _ensureFontsLoaded();

    final year = targetMonth.year;
    final month = targetMonth.month;
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final isFiltered =
        filterTaskPresetId != null && filterTaskPresetId.isNotEmpty;

    final Uint8List? sealBytes = await _receiptStorage.loadBinary(
      tenantId: attendanceSettings.tenantId,
      blobId: appSettings.companySealId,
    );

    // 月間集計および日別行データの構築
    double totalHours = 0.0;
    int workDays = 0;
    double paidLeaveDays = 0.0;
    final Map<String, ({String name, bool isBillable, double hours})>
    taskTotals = {};
    final List<List<String>> dailyRows = [];

    for (int day = 1; day <= daysInMonth; day++) {
      final dateObj = DateTime(year, month, day);
      final dateKey =
          '$year-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
      final weekdayStr = [
        '月',
        '火',
        '水',
        '木',
        '金',
        '土',
        '日',
      ][dateObj.weekday - 1];
      final rawRec = attendanceMap[dateKey];
      final rec = (rawRec != null && !rawRec.isDeleted) ? rawRec : null;

      if (rec != null) {
        if (rec.dayType == AttendanceDayType.paidLeave) paidLeaveDays += 1.0;
        if (rec.dayType == AttendanceDayType.halfPaidLeave)
          paidLeaveDays += 0.5;
      }

      double dayHours = 0.0;
      final List<String> taskNotes = [];

      if (rec != null) {
        if (isFiltered) {
          for (final alloc in rec.allocations) {
            if (alloc.taskPresetId == filterTaskPresetId && alloc.hours > 0) {
              dayHours += alloc.hours;
              final tName = alloc.taskName.isNotEmpty
                  ? alloc.taskName
                  : (filterTaskName ?? '');
              if (tName.isNotEmpty) taskNotes.add(tName);
            }
          }
        } else {
          dayHours = rec.calculateNetWorkHours(
            roundingUnit: attendanceSettings.roundingUnit,
          );
          for (final alloc in rec.allocations) {
            if (alloc.hours > 0) {
              final tName = alloc.taskName.isNotEmpty
                  ? alloc.taskName
                  : _resolvePresetName(attendanceSettings, alloc.taskPresetId);
              taskNotes.add('$tName(${alloc.hours.toStringAsFixed(1)}h)');
            }
          }
        }
        // 案件別合計集計
        for (final alloc in rec.allocations) {
          if (alloc.hours <= 0) continue;
          if (isFiltered && alloc.taskPresetId != filterTaskPresetId) continue;
          final key = alloc.taskPresetId.isNotEmpty
              ? alloc.taskPresetId
              : alloc.taskName;
          final name = alloc.taskName.isNotEmpty
              ? alloc.taskName
              : _resolvePresetName(attendanceSettings, alloc.taskPresetId);
          final prev = taskTotals[key];
          taskTotals[key] = (
            name: name,
            isBillable: alloc.isBillable,
            hours: (prev?.hours ?? 0.0) + alloc.hours,
          );
        }
      }

      if (dayHours > 0) {
        totalHours += dayHours;
        workDays++;
      }

      // 出退勤・休憩文字列
      String inStr = '-';
      String outStr = '-';
      String breakStr = '-';
      if (rec?.clockIn != null && (!isFiltered || dayHours > 0)) {
        final rIn = AttendanceRecord.roundClockIn(
          rec!.clockIn!,
          attendanceSettings.roundingUnit,
        );
        inStr = DateFormat('HH:mm').format(rIn);
        if (rec.clockOut != null) {
          final rOut = AttendanceRecord.roundClockOut(
            rec.clockOut!,
            attendanceSettings.roundingUnit,
            isOvernight: rec.isOvernight,
          );
          outStr =
              '${rec.isOvernight ? "翌" : ""}${DateFormat('HH:mm').format(rOut)}';
        }
        breakStr = '${rec.breakHours.toStringAsFixed(1)}h';
      }

      final dayTypeLabel =
          rec?.dayType.label ??
          ((dateObj.weekday == DateTime.saturday ||
                  dateObj.weekday == DateTime.sunday)
              ? '公休・休日'
              : '-');

      final memoParts = <String>[];
      if (taskNotes.isNotEmpty) memoParts.add(taskNotes.join(' / '));
      if (rec?.memo != null && rec!.memo!.trim().isNotEmpty) {
        memoParts.add(rec.memo!.trim());
      }

      dailyRows.add([
        '${month.toString().padLeft(2, '0')}/${day.toString().padLeft(2, '0')} ($weekdayStr)',
        dayTypeLabel,
        inStr,
        outStr,
        breakStr,
        dayHours > 0 ? '${dayHours.toStringAsFixed(1)}h' : '-',
        memoParts.join(' : '),
      ]);
    }

    final doc = pw.Document(
      title: '月次勤務表_作業報告書_${year}年${month}月',
      author: appSettings.companyName,
    );

    final baseStyle = pw.TextStyle(
      font: _cachedRegularFont,
      fontSize: 8.5,
      color: PdfColors.grey900,
    );
    final boldStyle = pw.TextStyle(
      font: _cachedBoldFont,
      fontSize: 8.5,
      color: PdfColors.grey900,
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 30, vertical: 28),
        theme: pw.ThemeData.withFont(
          base: _cachedRegularFont!,
          bold: _cachedBoldFont!,
        ),
        build: (context) => [
          _buildHeaderBanner(year: year, month: month),
          pw.SizedBox(height: 10),
          _buildIssuerAndSummaryRow(
            appSettings: appSettings,
            sealBytes: sealBytes,
            targetLabel: isFiltered ? (filterTaskName ?? '指定案件') : '全稼働（月次勤務表）',
            workDays: workDays,
            paidLeaveDays: paidLeaveDays,
            totalHours: totalHours,
            baseStyle: baseStyle,
            boldStyle: boldStyle,
          ),
          if (taskTotals.isNotEmpty) ...[
            pw.SizedBox(height: 10),
            _buildTaskBreakdownTable(
              taskTotals: taskTotals.values.toList(),
              baseStyle: baseStyle,
              boldStyle: boldStyle,
            ),
          ],
          pw.SizedBox(height: 10),
          _buildDailyTable(
            dailyRows: dailyRows,
            baseStyle: baseStyle,
            boldStyle: boldStyle,
          ),
        ],
      ),
    );

    return doc.save();
  }

  String _resolvePresetName(AttendanceSettings settings, String presetId) {
    final found = settings.taskPresets.where((p) => p.id == presetId);
    return found.isNotEmpty ? found.first.name : '業務稼働';
  }

  pw.Widget _buildHeaderBanner({required int year, required int month}) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: 7, horizontal: 12),
      decoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF102A43)),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            '月 次 勤 務 表 ・ 作 業 報 告 書',
            style: pw.TextStyle(
              font: _cachedBoldFont,
              fontSize: 14,
              color: PdfColors.white,
              letterSpacing: 3,
            ),
          ),
          pw.Text(
            '$year年${month.toString().padLeft(2, '0')}月度',
            style: pw.TextStyle(
              font: _cachedBoldFont,
              fontSize: 11,
              color: PdfColors.white,
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _buildIssuerAndSummaryRow({
    required AppSettings appSettings,
    required Uint8List? sealBytes,
    required String targetLabel,
    required int workDays,
    required double paidLeaveDays,
    required double totalHours,
    required pw.TextStyle baseStyle,
    required pw.TextStyle boldStyle,
  }) {
    final leaveStr = paidLeaveDays % 1 == 0
        ? '${paidLeaveDays.toInt()}日'
        : '${paidLeaveDays.toStringAsFixed(1)}日';

    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        // 左側：対象案件・稼働サマリーボックス
        pw.Expanded(
          flex: 6,
          child: pw.Container(
            padding: const pw.EdgeInsets.all(8),
            decoration: pw.BoxDecoration(
              color: PdfColors.grey100,
              border: pw.Border.all(color: PdfColors.grey400, width: 0.7),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('対象区分 / 案件: $targetLabel', style: boldStyle),
                pw.SizedBox(height: 6),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('稼働日数: $workDays日', style: baseStyle),
                    pw.Text('有休取得: $leaveStr', style: baseStyle),
                    pw.Text(
                      '月間総稼働時間: ${totalHours.toStringAsFixed(1)}h',
                      style: boldStyle.copyWith(fontSize: 10.5),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        pw.SizedBox(width: 14),
        // 右側：発行日・事業者情報・印影合成
        pw.Expanded(
          flex: 5,
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.end,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      '発行日: ${_dateFmt.format(DateTime.now())}',
                      style: baseStyle.copyWith(fontSize: 8),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      appSettings.companyName,
                      style: boldStyle.copyWith(fontSize: 10),
                      textAlign: pw.TextAlign.right,
                    ),
                    if (appSettings.postalCode.trim().isNotEmpty)
                      pw.Text(
                        '〒${appSettings.postalCode}',
                        style: baseStyle.copyWith(fontSize: 8),
                      ),
                    if (appSettings.address.trim().isNotEmpty)
                      pw.Text(
                        appSettings.address,
                        style: baseStyle.copyWith(fontSize: 8),
                        textAlign: pw.TextAlign.right,
                      ),
                    if (appSettings.phoneNumber.trim().isNotEmpty)
                      pw.Text(
                        'TEL: ${appSettings.phoneNumber}',
                        style: baseStyle.copyWith(fontSize: 8),
                      ),
                  ],
                ),
              ),
              if (sealBytes != null) ...[
                pw.SizedBox(width: 6),
                pw.Image(
                  pw.MemoryImage(sealBytes),
                  width: 44,
                  height: 44,
                  fit: pw.BoxFit.contain,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  pw.Widget _buildTaskBreakdownTable({
    required List<({String name, bool isBillable, double hours})> taskTotals,
    required pw.TextStyle baseStyle,
    required pw.TextStyle boldStyle,
  }) {
    final rows = taskTotals
        .map(
          (t) => [
            t.name,
            t.isBillable ? '課金対象' : '非課金・社内',
            '${t.hours.toStringAsFixed(1)}h',
          ],
        )
        .toList();

    return pw.TableHelper.fromTextArray(
      headers: ['案件・作業項目名', '区分', '合計稼働時間'],
      data: rows,
      headerStyle: boldStyle.copyWith(color: PdfColors.white, fontSize: 8),
      headerDecoration: const pw.BoxDecoration(
        color: PdfColor.fromInt(0xFF102A43),
      ),
      cellStyle: baseStyle.copyWith(fontSize: 8),
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
      columnWidths: {
        0: const pw.FlexColumnWidth(5.0),
        1: const pw.FlexColumnWidth(1.5),
        2: const pw.FlexColumnWidth(1.5),
      },
      cellAlignments: {
        0: pw.Alignment.centerLeft,
        1: pw.Alignment.center,
        2: pw.Alignment.centerRight,
      },
    );
  }

  pw.Widget _buildDailyTable({
    required List<List<String>> dailyRows,
    required pw.TextStyle baseStyle,
    required pw.TextStyle boldStyle,
  }) {
    return pw.TableHelper.fromTextArray(
      headers: ['日付', '勤務区分', '出勤', '退勤', '休憩', '稼働時間', '作業内容・備考'],
      data: dailyRows,
      headerStyle: boldStyle.copyWith(color: PdfColors.white, fontSize: 7.5),
      headerDecoration: const pw.BoxDecoration(
        color: PdfColor.fromInt(0xFF102A43),
      ),
      cellStyle: baseStyle.copyWith(fontSize: 7.5),
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 2.5),
      border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.4),
      columnWidths: {
        0: const pw.FlexColumnWidth(1.4),
        1: const pw.FlexColumnWidth(1.2),
        2: const pw.FlexColumnWidth(0.9),
        3: const pw.FlexColumnWidth(1.0),
        4: const pw.FlexColumnWidth(0.8),
        5: const pw.FlexColumnWidth(1.0),
        6: const pw.FlexColumnWidth(3.7),
      },
      cellAlignments: {
        0: pw.Alignment.centerLeft,
        1: pw.Alignment.center,
        2: pw.Alignment.center,
        3: pw.Alignment.center,
        4: pw.Alignment.centerRight,
        5: pw.Alignment.centerRight,
        6: pw.Alignment.centerLeft,
      },
    );
  }
}
