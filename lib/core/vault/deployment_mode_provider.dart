// ==========================================
// FILE: lib/core/vault/deployment_mode_provider.dart
// ==========================================
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/settings/settings_provider.dart';
import '../../features/settings/tenant_member_model.dart';
import 'local_device_settings_storage.dart';

/// 🧭 4つの運用パターン定義（11_deployment_and_sync_modes.md 第1章準拠）
enum DeploymentPattern {
  pattern1SingleLocal('① 1人1端末（ローカル）'),
  pattern2aCloudDrive('②-1 1人複数端末（ドライブ）'),
  pattern2bSingleCloudDb('②-2 1人複数端末（クラウドDB）'),
  pattern3MultiUserCloudDb('③ 複数人チーム（クラウドDB）');

  final String badgeLabel;
  const DeploymentPattern(this.badgeLabel);
}

/// 📊 UI分岐・DI切り替え用の統合状態スナップショット
class DeploymentState {
  final StorageLocationMode storageMode;
  final SubscriptionPlan subscriptionPlan;
  final bool isMultiUserMode;
  final UserRole effectiveRole;
  final DeploymentPattern pattern;

  const DeploymentState({
    required this.storageMode,
    required this.subscriptionPlan,
    required this.isMultiUserMode,
    required this.effectiveRole,
    required this.pattern,
  });

  /// ① ローカル完結モードか
  bool get isSingleLocal => storageMode == StorageLocationMode.local;

  /// ②-1 クラウドドライブ手動連携（Stage 1.5）モードか
  bool get isCloudDriveMode => storageMode == StorageLocationMode.cloudDrive;

  /// ②-2 / ③ クラウドDB（Supabase）モードか
  bool get isCloudDbMode => storageMode == StorageLocationMode.cloudDb;

  /// メンバー管理UIを表示すべきか（③ 複数人チームまたは ProクラウドDB拡張時）
  bool get showMemberManagement =>
      isCloudDbMode && (isMultiUserMode || subscriptionPlan.isPro);

  /// Stage 1.5 の未保存バッジ・受け渡しUIを表示すべきか（②-1 のみ）
  bool get showCloudDriveSyncUi => isCloudDriveMode;

  /// DB同期インジケータを表示すべきか（②-2 / ③ のみ）
  bool get showCloudDbSyncIndicator => isCloudDbMode;
}

/// 基準状態フラグを一元解決するプロバイダ
final deploymentStateProvider = Provider<DeploymentState>((ref) {
  final rawStorageMode = ref.watch(storageLocationModeProvider);
  final plan = ref.watch(subscriptionPlanProvider);
  final settings = ref.watch(settingsProvider);

  // Freeプラン時は cloudDb を選択していても安全に cloudDrive 扱いにフォールバック
  final effectiveStorage =
      (rawStorageMode == StorageLocationMode.cloudDb && !plan.isPro)
      ? StorageLocationMode.cloudDrive
      : rawStorageMode;

  final activeMemberCount = settings.members.where((m) => m.isActive).length;
  final isMulti =
      effectiveStorage == StorageLocationMode.cloudDb && activeMemberCount >= 2;

  // ① / ②-1 / ②-2（1名運用）では常に admin 固定
  final effectiveRole = isMulti ? settings.userRole : UserRole.admin;

  final DeploymentPattern pattern;
  if (effectiveStorage == StorageLocationMode.local) {
    pattern = DeploymentPattern.pattern1SingleLocal;
  } else if (effectiveStorage == StorageLocationMode.cloudDrive) {
    pattern = DeploymentPattern.pattern2aCloudDrive;
  } else if (!isMulti) {
    pattern = DeploymentPattern.pattern2bSingleCloudDb;
  } else {
    pattern = DeploymentPattern.pattern3MultiUserCloudDb;
  }

  return DeploymentState(
    storageMode: effectiveStorage,
    subscriptionPlan: plan,
    isMultiUserMode: isMulti,
    effectiveRole: effectiveRole,
    pattern: pattern,
  );
});
