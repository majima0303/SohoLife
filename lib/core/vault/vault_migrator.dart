import 'package:flutter/foundation.dart';

/// 🔄 Vault JSON スキーマ世代管理 ＆ 段階マイグレーションエンジン (`VaultMigrator`)
class VaultMigrator {
  VaultMigrator._();

  /// 各Vaultファイルの現行スキーマ世代（破壊的構造変更時のみインクリメント）
  static const int currentSchemaVersion = 1;

  /// システム予約メタキー名（既存 vault_storage.dart と完全互換）
  static const String schemaVersionKey = '__schemaVersion';

  /// JSONマップから現在のスキーマ世代を抽出する（未刻印レガシーファイルは 0 とみなす）
  static int extractVersion(Map<String, dynamic> map) {
    final raw = map[schemaVersionKey];
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw) ?? 0;
    return 0;
  }

  /// 読み込んだデータの世代がアプリより新しい（前方互換外）か判定する
  static bool isNewerThanSupported(Map<String, dynamic> map) {
    return extractVersion(map) > currentSchemaVersion;
  }

  /// 旧世代のJSONデータを現行世代 (`currentSchemaVersion`) へ段階変換する
  static ({Map<String, dynamic> data, bool wasMigrated}) migrateIfNeeded({
    required String vaultKey,
    required Map<String, dynamic> rawData,
  }) {
    final fileVersion = extractVersion(rawData);
    if (fileVersion >= currentSchemaVersion) {
      return (data: rawData, wasMigrated: false);
    }

    var current = Map<String, dynamic>.from(rawData);
    var ver = fileVersion;

    while (ver < currentSchemaVersion) {
      switch (ver) {
        case 0:
          // v0（__schemaVersion 未刻印の初期ファイル） -> v1 への正規化
          current = _migrateV0ToV1(vaultKey, current);
          break;
        // 将来 v1 -> v2 の破壊的変更が発生した際は case 1: を追加
      }
      ver++;
    }

    current[schemaVersionKey] = currentSchemaVersion;
    debugPrint(
      'VaultMigrator: migrated [$vaultKey] from v$fileVersion to v$currentSchemaVersion',
    );
    return (data: current, wasMigrated: true);
  }

  static Map<String, dynamic> _migrateV0ToV1(
    String vaultKey,
    Map<String, dynamic> data,
  ) {
    final next = Map<String, dynamic>.from(data);
    next[schemaVersionKey] = 1;
    return next;
  }
}
