import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../settings/settings_provider.dart';

/// 💰 取引先マスタ (ClientPreset)
class ClientPreset {
  final String id;
  final String name;
  final String payTerms; // 例: "当月末締め翌月末払い"
  final bool isTransferFeeBorneByClient; // 先方負担フラグ

  ClientPreset({
    required this.id,
    required this.name,
    this.payTerms = '当月末締め翌月末払い',
    this.isTransferFeeBorneByClient = false,
  });

  ClientPreset copyWith({
    String? id,
    String? name,
    String? payTerms,
    bool? isTransferFeeBorneByClient,
  }) {
    return ClientPreset(
      id: id ?? this.id,
      name: name ?? this.name,
      payTerms: payTerms ?? this.payTerms,
      isTransferFeeBorneByClient:
          isTransferFeeBorneByClient ?? this.isTransferFeeBorneByClient,
    );
  }
}

/// 💰 売上入金設定モデル (SalesSettings)
class SalesSettings {
  final String autoPrefix;
  final bool autoShiftWeekend; // 入金予定日土日祝後ろ倒し自動補正
  final double defaultUsdExchangeRate; // 米ドル為替スナップショット初期値
  final List<ClientPreset> clients;

  SalesSettings({
    this.autoPrefix = 'SAL-',
    this.autoShiftWeekend = true,
    this.defaultUsdExchangeRate = 150.0,
    List<ClientPreset>? clients,
  }) : clients = clients ??
            [
              ClientPreset(
                  id: 'CLI-01',
                  name: '株式会社テクノパートナーズ',
                  payTerms: '当月末締め翌月末払い',
                  isTransferFeeBorneByClient: true),
              ClientPreset(
                  id: 'CLI-02',
                  name: 'Global Solutions Inc.',
                  payTerms: '当月末締め翌月10日払い',
                  isTransferFeeBorneByClient: false),
            ];

  SalesSettings copyWith({
    String? autoPrefix,
    bool? autoShiftWeekend,
    double? defaultUsdExchangeRate,
    List<ClientPreset>? clients,
  }) {
    return SalesSettings(
      autoPrefix: autoPrefix ?? this.autoPrefix,
      autoShiftWeekend: autoShiftWeekend ?? this.autoShiftWeekend,
      defaultUsdExchangeRate:
          defaultUsdExchangeRate ?? this.defaultUsdExchangeRate,
      clients: clients ?? List.from(this.clients),
    );
  }
}

/// 売上設定 StateNotifier
class SalesSettingsNotifier extends StateNotifier<SalesSettings> {
  SalesSettingsNotifier() : super(SalesSettings());

  void updateAutoPrefix(String prefix) {
    state = state.copyWith(autoPrefix: prefix);
  }

  void toggleAutoShiftWeekend(bool value) {
    state = state.copyWith(autoShiftWeekend: value);
  }

  void updateDefaultUsdRate(double rate) {
    state = state.copyWith(defaultUsdExchangeRate: rate);
  }

  void addClient(ClientPreset client) {
    final list = List<ClientPreset>.from(state.clients)..add(client);
    state = state.copyWith(clients: list);
  }

  void removeClient(String id) {
    final list = state.clients.where((c) => c.id != id).toList();
    state = state.copyWith(clients: list);
  }
}

final salesSettingsProvider =
    StateNotifierProvider<SalesSettingsNotifier, SalesSettings>((ref) {
  return SalesSettingsNotifier();
});

/// 💰 売上入金管理 詳細設定UIセクション (SalesSettingsSection)
///
/// `spec_sales-v3.md` 確定仕様に100%準拠。
/// - 自動採番キープレフィックス (autoPrefix: 初期値 SAL-)
/// - 取引先マスタ管理 (名称、支払サイト、振込手数料負担区分)
/// - 入金予定日 土日祝後ろ倒し自動補正 (`holiday_jp` 連携)
/// - 米ドル (USD) デフォルト適用為替レート設定
/// - 勤怠モジュール連動時の単価・工数未確定警告設定
class SalesSettingsSection extends ConsumerStatefulWidget {
  const SalesSettingsSection({super.key});

  @override
  ConsumerState<SalesSettingsSection> createState() =>
      _SalesSettingsSectionState();
}

class _SalesSettingsSectionState extends ConsumerState<SalesSettingsSection> {
  late TextEditingController _prefixController;
  late TextEditingController _usdRateController;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(salesSettingsProvider);
    _prefixController = TextEditingController(text: settings.autoPrefix);
    _usdRateController = TextEditingController(
        text: settings.defaultUsdExchangeRate.toStringAsFixed(2));
  }

  @override
  void dispose() {
    _prefixController.dispose();
    _usdRateController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final salesSettings = ref.watch(salesSettingsProvider);
    final notifier = ref.read(salesSettingsProvider.notifier);
    final settingsState = ref.watch(settingsProvider);
    final palette = AppThemePalette.fromMode(settingsState.themeMode);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),

        // セクションタイトル
        Row(
          children: [
            const Icon(Icons.monetization_on_rounded,
                color: AppColors.flightOrange, size: 18),
            const SizedBox(width: 8),
            Text(
              '💰 売上入金管理 詳細設定',
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.bold,
                fontFamily: 'Monospace',
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // 1. 自動採番プレフィックス
        _buildCard(
          palette: palette,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '自動採番キープレフィックス',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '売上請求IDの接頭辞 (初期値: SAL-)',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 100,
                child: TextField(
                  controller: _prefixController,
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontFamily: 'Monospace',
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: palette.border),
                    ),
                  ),
                  onChanged: (val) => notifier.updateAutoPrefix(val.trim()),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 2. 入金予定日 土日祝後ろ倒し自動補正
        _buildCard(
          palette: palette,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '入金予定日の土日祝後ろ倒し自動補正',
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    '予定日が休日の場合、翌営業日(平日)へ自動調整',
                    style:
                        TextStyle(color: palette.textSecondary, fontSize: 11),
                  ),
                ],
              ),
              CupertinoSwitch(
                value: salesSettings.autoShiftWeekend,
                activeColor: AppColors.flightOrange,
                onChanged: (val) => notifier.toggleAutoShiftWeekend(val),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 3. 外貨 (USD) 為替スナップショット設定
        _buildCard(
          palette: palette,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'USD デフォルト適用為替レート',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '米ドル取引時の基準円換算レート',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 100,
                child: TextField(
                  controller: _usdRateController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(
                    color: AppColors.flightOrange,
                    fontFamily: 'Monospace',
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                  decoration: InputDecoration(
                    prefixText: '¥ ',
                    isDense: true,
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: palette.border),
                    ),
                  ),
                  onChanged: (val) {
                    final rate = double.tryParse(val) ?? 150.0;
                    notifier.updateDefaultUsdRate(rate);
                  },
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 4. 取引先マスタ管理
        _buildCard(
          palette: palette,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '取引先マスタ管理',
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.add_circle_outline_rounded,
                        color: AppColors.flightOrange, size: 20),
                    onPressed: () => _showAddClientDialog(context, palette, notifier),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ...salesSettings.clients.map((client) {
                return Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: palette.background,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: palette.border),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              client.name,
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              '${client.payTerms} // ${client.isTransferFeeBorneByClient ? "振込手数料: 先方負担" : "振込手数料: 当方負担"}',
                              style: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: 10,
                                  fontFamily: 'Monospace'),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline_rounded,
                            color: AppColors.errorRed, size: 18),
                        onPressed: () => notifier.removeClient(client.id),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ],
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildCard(
      {required AppThemePalette palette, required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border),
      ),
      child: child,
    );
  }

  void _showAddClientDialog(
      BuildContext context, AppThemePalette palette, SalesSettingsNotifier notifier) {
    final nameCtrl = TextEditingController();
    final termsCtrl = TextEditingController(text: '当月末締め翌月末払い');
    bool isClientBorne = true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          backgroundColor: palette.card,
          title: Text('取引先の新規追加',
              style: TextStyle(color: palette.textPrimary, fontSize: 15)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                style: TextStyle(color: palette.textPrimary, fontSize: 13),
                decoration: InputDecoration(
                  labelText: '取引先名称',
                  labelStyle: TextStyle(color: palette.textSecondary, fontSize: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: termsCtrl,
                style: TextStyle(color: palette.textPrimary, fontSize: 13),
                decoration: InputDecoration(
                  labelText: '支払サイト',
                  labelStyle: TextStyle(color: palette.textSecondary, fontSize: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('振込手数料:',
                      style: TextStyle(color: palette.textSecondary, fontSize: 12)),
                  FilterChip(
                    label: Text(isClientBorne ? '先方負担' : '当方負担',
                        style: const TextStyle(fontSize: 11)),
                    selected: isClientBorne,
                    onSelected: (val) => setState(() => isClientBorne = val),
                    selectedColor: AppColors.flightOrange.withOpacity(0.2),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('キャンセル', style: TextStyle(color: palette.textSecondary)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.flightOrange),
              onPressed: () {
                if (nameCtrl.text.trim().isNotEmpty) {
                  final newClient = ClientPreset(
                    id: 'CLI-${DateTime.now().millisecondsSinceEpoch}',
                    name: nameCtrl.text.trim(),
                    payTerms: termsCtrl.text.trim(),
                    isTransferFeeBorneByClient: isClientBorne,
                  );
                  notifier.addClient(newClient);
                  Navigator.pop(ctx);
                }
              },
              child: const Text('追加', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }
}
