import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/vault/vault_storage.dart';
import 'sales_model.dart';

/// 💾 販売・売上管理モジュール リポジトリ (Vault 永続化 ＆ CRUD 操作)
///
/// `spec_sales-v4.md` 確定仕様に100%準拠。
/// `vault_sales` 領域に対する永続化・アクセスを担当。
class SalesRepository {
  final VaultStorage _vaultStorage;

  SalesRepository(this._vaultStorage);

  // ==========================================
  // 1. Vault (vault_sales) 低レベルアクセス
  // ==========================================

  Future<Map<String, dynamic>> _loadRawSalesVault() async {
    final data = await _vaultStorage.readVault(VaultStorage.vaultSales);
    return data ?? <String, dynamic>{};
  }

  Future<void> _saveRawSalesVault(Map<String, dynamic> rawData) async {
    await _vaultStorage.writeVault(VaultStorage.vaultSales, rawData);
  }

  // ==========================================
  // 2. 売上設定情報 (SalesSettings) CRUD
  // ==========================================

  /// 売上設定の取得
  Future<SalesSettings> loadSettings() async {
    final raw = await _loadRawSalesVault();
    final settingsJson = raw['settings'];
    if (settingsJson is Map<String, dynamic>) {
      return SalesSettings.fromJson(settingsJson);
    }
    return SalesSettings();
  }

  /// 売上設定の保存
  Future<void> saveSettings(SalesSettings settings) async {
    final raw = await _loadRawSalesVault();
    raw['settings'] = settings.toJson();
    await _saveRawSalesVault(raw);
  }

  // ==========================================
  // 3. 販売明細レコード (SalesRecord) CRUD
  // ==========================================

  /// すべての販売明細を取得 (ID -> SalesRecord マップ)
  Future<Map<String, SalesRecord>> loadSalesMap() async {
    final raw = await _loadRawSalesVault();
    final recordsJson = raw['records'];
    if (recordsJson is! Map<String, dynamic>) {
      return <String, SalesRecord>{};
    }

    final Map<String, SalesRecord> result = {};
    for (final entry in recordsJson.entries) {
      if (entry.value is Map<String, dynamic>) {
        result[entry.key] = SalesRecord.fromJson(
          Map<String, dynamic>.from(entry.value as Map),
        );
      }
    }
    return result;
  }

  /// すべての販売明細をリストで取得 (日付降順、論理削除含む)
  Future<List<SalesRecord>> fetchAllRecords() async {
    final map = await loadSalesMap();
    final list = map.values.toList();
    list.sort((a, b) => b.issueDate.compareTo(a.issueDate));
    return list;
  }

  /// 有効な (論理削除されていない) 販売明細リストを取得
  Future<List<SalesRecord>> fetchActiveRecords() async {
    final list = await fetchAllRecords();
    return list.where((r) => !r.isDeleted).toList();
  }

  /// 全販売明細マップの一括保存
  Future<void> saveSalesMap(Map<String, SalesRecord> map) async {
    final raw = await _loadRawSalesVault();
    final Map<String, dynamic> recordsJson = {};
    for (final entry in map.entries) {
      recordsJson[entry.key] = entry.value.toJson();
    }
    raw['records'] = recordsJson;
    await _saveRawSalesVault(raw);
  }

  /// 販売明細の作成・更新 (upsert)
  Future<void> saveRecord(SalesRecord record) async {
    final map = await loadSalesMap();
    map[record.id] = record;
    await saveSalesMap(map);
  }

  /// 販売明細の論理削除 (softDelete)
  Future<void> deleteRecord(String id, {String? operatorUserId, String? reason}) async {
    final map = await loadSalesMap();
    final record = map[id];
    if (record != null) {
      final updatedAuditLogs = List<SalesAuditLog>.from(record.auditLogs);
      if (record.salesStatus.hasAccountingEntry) {
        updatedAuditLogs.add(SalesAuditLog(
          id: 'AUDIT-${DateTime.now().millisecondsSinceEpoch}',
          timestamp: DateTime.now(),
          operatorUserId: operatorUserId ?? 'owner',
          action: 'softDelete',
          snapshotBefore: record.toJson(),
          reason: reason ?? '論理削除実行',
        ));
      }

      final deletedRecord = record.copyWith(
        isDeleted: true,
        auditLogs: updatedAuditLogs,
        updatedAt: DateTime.now(),
      );
      map[id] = deletedRecord;
      await saveSalesMap(map);
    }
  }

  /// 指定対象月 (例: '2026-12') の販売明細リストを取得
  Future<List<SalesRecord>> fetchMonthlyRecords(String billingMonth) async {
    final list = await fetchActiveRecords();
    return list.where((r) => r.billingMonth == billingMonth).toList();
  }

  // ==========================================
  // 4. 定期売上マスタ (RecurringSalesMaster) CRUD
  // ==========================================

  /// すべての定期売上マスタを取得 (ID -> RecurringSalesMaster マップ)
  Future<Map<String, RecurringSalesMaster>> loadRecurringMastersMap() async {
    final raw = await _loadRawSalesVault();
    final mastersJson = raw['recurring_masters'];
    if (mastersJson is! Map<String, dynamic>) {
      return <String, RecurringSalesMaster>{};
    }

    final Map<String, RecurringSalesMaster> result = {};
    for (final entry in mastersJson.entries) {
      if (entry.value is Map<String, dynamic>) {
        result[entry.key] = RecurringSalesMaster.fromJson(
          Map<String, dynamic>.from(entry.value as Map),
        );
      }
    }
    return result;
  }

  /// すべての有効な定期売上マスタをリストで取得
  Future<List<RecurringSalesMaster>> fetchActiveRecurringMasters() async {
    final map = await loadRecurringMastersMap();
    return map.values.where((m) => !m.isDeleted && m.isActive).toList();
  }

  /// 全定期売上マスタマップの一括保存
  Future<void> saveRecurringMastersMap(Map<String, RecurringSalesMaster> map) async {
    final raw = await _loadRawSalesVault();
    final Map<String, dynamic> mastersJson = {};
    for (final entry in map.entries) {
      mastersJson[entry.key] = entry.value.toJson();
    }
    raw['recurring_masters'] = mastersJson;
    await _saveRawSalesVault(raw);
  }

  /// 定期売上マスタの作成・更新 (upsert)
  Future<void> saveRecurringMaster(RecurringSalesMaster master) async {
    final map = await loadRecurringMastersMap();
    map[master.id] = master;
    await saveRecurringMastersMap(map);
  }

  /// 定期売上マスタの論理削除
  Future<void> deleteRecurringMaster(String id) async {
    final map = await loadRecurringMastersMap();
    final master = map[id];
    if (master != null) {
      map[id] = master.copyWith(isDeleted: true, isActive: false);
      await saveRecurringMastersMap(map);
    }
  }
}

/// 販売リポジトリ Riverpod Provider
final salesRepositoryProvider = Provider<SalesRepository>((ref) {
  final vaultStorage = ref.watch(vaultStorageProvider);
  return SalesRepository(vaultStorage);
});
