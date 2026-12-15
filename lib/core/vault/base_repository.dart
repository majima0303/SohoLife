/// 🏗️ 全業務リポジトリ共通基底インターフェース (`spec_core-v5.md` / Phase 8 Step 2)
///
/// 各機能モジュールの永続化層（ローカル 9-Vault / 将来の Supabase クラウド同期）で
/// メソッド命名規則と CRUD 契約を統一し、DI 切替および可読性を担保する。

/// 1. 明細レコード単位の CRUD リポジトリ標準インターフェース
/// （勤怠・経費・販売・会計仕訳・年末調整など、個別明細の追加・更新・論理削除を行う領域向け）
abstract interface class SohoRecordRepository<T> {
  /// 論理削除（`isDeleted == true`）を除外した有効レコード一覧を取得する
  Future<List<T>> loadAllRecords();

  /// レコードを追加または更新（Upsert）する
  Future<void> saveRecord(T record);

  /// 指定IDのレコードを論理削除（`isDeleted = true`）する
  Future<void> deleteRecord(String id);
}

/// 2. 複合状態（設定＋マスタ＋明細リスト）の一括読み書きリポジトリ標準インターフェース
/// （給与・納税管理など、1つの Vault 内に複数構造をまとめて保持する領域向け）
abstract interface class SohoAggregateRepository<TBundle> {
  /// 設定・マスタ・明細を一括で読み込む
  Future<TBundle> loadAll();

  /// 設定・マスタ・明細を一括で永続化する
  Future<void> saveAll(TBundle bundle);
}

/// 3. モジュール固有設定（Settings）の読み書き標準インターフェース
/// （勤怠設定・経費設定・販売設定・会計設定など、モジュール設定を持つリポジトリに実装）
abstract interface class SohoSettingsRepository<TSettings> {
  /// モジュール設定を読み込む（未存在時はデフォルト設定を返却）
  Future<TSettings> loadSettings();

  /// モジュール設定を保存する
  Future<void> saveSettings(TSettings settings);
}
