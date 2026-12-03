/// 📋 全モジュール共通 承認ステータス (`spec_core-v4.md` 準拠)
enum ApprovalStatus {
  draft('draft', '下書き'),
  pending('pending', '申請中'),
  approved('approved', '承認済'),
  rejected('rejected', '差戻し');

  final String code;
  final String label;
  const ApprovalStatus(this.code, this.label);

  factory ApprovalStatus.fromCode(String? code) {
    return ApprovalStatus.values.firstWhere(
      (e) => e.code == code,
      orElse: () => ApprovalStatus.approved,
    );
  }
}

/// 🏗️ 全データモデル共通基底インターフェース (`spec_core-v4.md` BaseRecord V3 準拠)
abstract class BaseRecord {
  String get id; // 内部主キー (UUID v4 等)
  String get displayCode; // 画面表示用シリアル (例: ATT-20261201)
  String get tenantId; // 組織・会社ID (初期値: 'default-tenant')
  String get userId; // 対象ユーザーID (初期値: 'owner')
  ApprovalStatus get status; // 承認状態 (初期値: approved)
  String get createdBy; // 作成者ID (初期値: 'owner')
  String get updatedBy; // 最終更新者ID (初期値: 'owner')
  DateTime get createdAt; // 作成日時 (ISO8601)
  DateTime get updatedAt; // 更新日時 (ISO8601)
  int get version; // 楽観的ロック用バージョン (初期値: 1)
  bool get isDeleted; // 論理削除フラグ (初期値: false)
}
