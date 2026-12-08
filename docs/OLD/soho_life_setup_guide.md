# SOHO LIFE プロジェクト初期構築・セットアップ完全手順書

SOHO LIFE（全7モジュール ＋ プラグイン型コックピット基盤）の開発を開始するための、プロジェクト作成・全パッケージ一括導入・ディレクトリ構造作成の完全手順書です。

---

## 🚀 Step 1: Flutter プロジェクトの作成

ターミナル（またはコマンドプロンプト / PowerShell）を開き、以下のコマンドを実行して新規プロジェクトを作成します。

```bash
flutter create --org com.soholife soho_life
cd soho_life
```

---

## 📦 Step 2: `pubspec.yaml` の編集（全7モジュール対応パッケージ一括導入）

将来的に実装する全7モジュール（勤怠・経費・給与・売上入金・会計・年末調整・納税）で必要となるすべてのパッケージをあらかじめ導入しておきます。

プロジェクト直下の `pubspec.yaml` を開き、`dependencies` および `dev_dependencies` を以下のように書き換えて保存してください。

### 📄 `pubspec.yaml` 完全記述コード

```yaml
name: soho_life
description: "SOHO LIFE - Plugin-based Cockpit Business Management App"
publish_to: 'none'
version: 1.0.0+1

environment:
  sdk: '>=3.2.0 <4.0.0'

dependencies:
  flutter:
    sdk: flutter
  flutter_localizations:
    sdk: flutter

  # --- 1. iOS Cupertino & UI アイコン ---
  cupertino_icons: ^1.0.8

  # --- 2. 状態管理 & DI (Riverpod) ---
  flutter_riverpod: ^2.5.1

  # --- 3. 日付・時間・通貨フォーマット & 祝日判定 ---
  intl: ^0.19.0
  holiday_jp: ^0.2.1

  # --- 4. ローカルストレージ (Vault 9領域JSON保存) ---
  path_provider: ^2.1.2

  # --- 5. GPS位置情報自動打刻 (勤怠モジュール) ---
  geolocator: ^10.1.0
  permission_handler: ^11.3.1

  # --- 6. 証憑カメラ撮影 & 画像処理 (経費モジュール) ---
  image_picker: ^1.1.0

  # --- 7. CSV / PDF エクスポート & 印刷 (会計・納税・年末調整モジュール) ---
  csv: ^6.0.0
  pdf: ^3.10.8
  printing: ^5.13.0

dev_dependencies:
  flutter_test:
    sdk: flutter
  flutter_lints: ^3.0.0

flutter:
  uses-material-design: true
```

### ⚡ パッケージのダウンロード実行

`pubspec.yaml` を保存後、ターミナルで以下のコマンドを実行します。

```bash
flutter pub get
```

---

## 📁 Step 3: ディレクトリ構造（フォルダ群）の一括作成

将来的な拡張性と Feature-First 原則に基づき、`lib/` 配下に必要なフォルダ構造をすべて作成します。

### 📂 全体ディレクトリ構造ツリー

```text
lib/
├── main.dart
├── core/
│   ├── constants/         # カラー・タイポグラフィ等の定数定義
│   ├── theme/             # app_colors.dart, app_theme.dart (4テーマ切替)
│   ├── vault/             # vault_storage.dart (9 Vaults JSONストレージ)
│   └── widgets/           # cockpit_module_card.dart (共通アコーディオンカード)
└── features/
    ├── home/              # スタート画面 (home_page.dart)
    ├── settings/          # プラグイン設定画面 (settings_page.dart, settings_provider.dart)
    ├── attendance/        # 📌 勤怠モジュール (Phase 1)
    ├── expense/           # 📸 経費モジュール (Phase 2)
    ├── payroll/           # 👔 給与モジュール (Phase 3)
    ├── sales/             # 💰 売上入金管理モジュール (Phase 4)
    ├── accounting/        # 📒 会計モジュール (Phase 5)
    ├── year_end_tax/      # 📑 年末調整モジュール (Phase 6)
    └── tax_payment/       # 🏛️ 納税モジュール (Phase 7)
```

### 💻 フォルダ一括作成コマンド

ご使用のOS環境に合わせて、プロジェクトルート（`soho_life/`）で以下のコマンドを実行してください。

#### macOS / Linux の場合（ターミナル）:
```bash
mkdir -p lib/core/constants
mkdir -p lib/core/theme
mkdir -p lib/core/vault
mkdir -p lib/core/widgets
mkdir -p lib/features/home
mkdir -p lib/features/settings
mkdir -p lib/features/attendance
mkdir -p lib/features/expense
mkdir -p lib/features/payroll
mkdir -p lib/features/sales
mkdir -p lib/features/accounting
mkdir -p lib/features/year_end_tax
mkdir -p lib/features/tax_payment
```

#### Windows の場合（PowerShell）:
```powershell
New-Item -ItemType Directory -Force -Path lib/core/constants
New-Item -ItemType Directory -Force -Path lib/core/theme
New-Item -ItemType Directory -Force -Path lib/core/vault
New-Item -ItemType Directory -Force -Path lib/core/widgets
New-Item -ItemType Directory -Force -Path lib/features/home
New-Item -ItemType Directory -Force -Path lib/features/settings
New-Item -ItemType Directory -Force -Path lib/features/attendance
New-Item -ItemType Directory -Force -Path lib/features/expense
New-Item -ItemType Directory -Force -Path lib/features/payroll
New-Item -ItemType Directory -Force -Path lib/features/sales
New-Item -ItemType Directory -Force -Path lib/features/accounting
New-Item -ItemType Directory -Force -Path lib/features/year_end_tax
New-Item -ItemType Directory -Force -Path lib/features/tax_payment
```

---

## ⚙️ Step 4: 明日の実装スタート手順

上記ステップ完了後、以下の順序で Studio パネルからソースコードを取り込んで配置していきます。

1. **共通基盤ファイルの配置**
   - `lib/core/theme/app_colors.dart`
   - `lib/core/theme/app_theme.dart`
   - `lib/core/vault/vault_storage.dart`
   - `lib/core/widgets/cockpit_module_card.dart`
2. **設定・スタート画面ファイルの配置**
   - `lib/features/settings/module_type.dart`
   - `lib/features/settings/settings_provider.dart`
   - `lib/features/settings/settings_page.dart`
   - `lib/features/home/home_page.dart`
3. **勤怠モジュールファイルの配置（1ファイルずつ確実に動作確認）**
   - `lib/features/attendance/attendance_model.dart`
   - `lib/features/attendance/attendance_repository.dart`
   - `lib/features/attendance/attendance_provider.dart`
   - `lib/features/attendance/attendance_settings_section.dart`
   - `lib/features/attendance/attendance_home_card.dart`
   - `lib/features/attendance/attendance_bottom_sheet.dart`
   - `lib/features/attendance/attendance_detail_page.dart`
