import 'settings_provider.dart';

/// 👤 テナントメンバーモデル（Stage 2 ローカル疑似マルチ / Stage 3 Supabase共通）
/// ※ userId は内部結合・RLS専用とし、UI・監査ログ・PDFには必ず displayName / employeeName を出力する
class TenantMember {
  final String id; // メンバーレコードID (例: 'mem-owner')
  final String userId; // 内部ユーザーID (例: 'owner', 'usr-xxxx') ※画面非表示
  final String displayName; // 画面・切替ピル・監査ログ表示名
  final String employeeName; // 給与明細・源泉徴収票印字用氏名
  final UserRole role; // RBACロール (admin / accountant / member)
  final int dependentsCount; // 税法上の扶養親族等の数
  final bool isActive; // 有効フラグ (論理無効化対応)

  const TenantMember({
    required this.id,
    required this.userId,
    required this.displayName,
    this.employeeName = '',
    this.role = UserRole.member,
    this.dependentsCount = 0,
    this.isActive = true,
  });

  /// 帳票・正式書類向けの解決済み氏名（未入力時は displayName にフォールバック）
  String get resolvedOfficialName =>
      employeeName.trim().isNotEmpty ? employeeName.trim() : displayName;

  TenantMember copyWith({
    String? id,
    String? userId,
    String? displayName,
    String? employeeName,
    UserRole? role,
    int? dependentsCount,
    bool? isActive,
  }) {
    return TenantMember(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      displayName: displayName ?? this.displayName,
      employeeName: employeeName ?? this.employeeName,
      role: role ?? this.role,
      dependentsCount: dependentsCount ?? this.dependentsCount,
      isActive: isActive ?? this.isActive,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'userId': userId,
    'displayName': displayName,
    'employeeName': employeeName,
    'role': role.name,
    'dependentsCount': dependentsCount,
    'isActive': isActive,
  };

  factory TenantMember.fromJson(Map<String, dynamic> json) {
    final roleStr = json['role'] as String? ?? 'member';
    final role = UserRole.values.firstWhere(
      (e) => e.name == roleStr,
      orElse: () => UserRole.member,
    );
    return TenantMember(
      id: json['id'] as String? ?? 'mem-owner',
      userId: json['userId'] as String? ?? 'owner',
      displayName: json['displayName'] as String? ?? '管理者',
      employeeName: json['employeeName'] as String? ?? '',
      role: role,
      dependentsCount: (json['dependentsCount'] as num?)?.toInt() ?? 0,
      isActive: json['isActive'] as bool? ?? true,
    );
  }

  /// 内部 userId から表示名を解決する（UIDをUIへ一切露出させないための共通ヘルパー）
  static String resolveDisplayName(
    List<TenantMember> members,
    String? targetUserId, {
    String fallback = '管理者',
  }) {
    if (targetUserId == null || targetUserId.isEmpty) return fallback;
    for (final m in members) {
      if (m.userId == targetUserId) {
        return m.displayName.trim().isNotEmpty ? m.displayName : fallback;
      }
    }
    return fallback;
  }
}
