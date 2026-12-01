import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'module_type.dart';
import 'soho_module.dart';

/// 🔌 プラグインモジュール レジストリ Notifier
class ModuleRegistryNotifier extends StateNotifier<Map<ModuleType, SohoModule>> {
  ModuleRegistryNotifier() : super({});

  /// モジュールの登録
  void registerModule(SohoModule module) {
    state = {...state, module.type: module};
  }

  /// モジュールの解除
  void unregisterModule(ModuleType type) {
    final newState = Map<ModuleType, SohoModule>.from(state);
    newState.remove(type);
    state = newState;
  }
}

/// モジュールレジストリ Riverpod プロバイダ
final moduleRegistryProvider =
    StateNotifierProvider<ModuleRegistryNotifier, Map<ModuleType, SohoModule>>(
        (ref) {
  return ModuleRegistryNotifier();
});
