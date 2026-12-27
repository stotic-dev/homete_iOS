# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## プロジェクト概要

hometeは同居人（ルームメイト/家族）間で家事を管理するためのiOSアプリです。ユーザーは共有の家事リストを作成し、タスクを完了としてマークし、他のユーザーがタスクを完了した際にプッシュ通知を受け取ることができます。

**技術スタック:**
- iOS: SwiftUI + Swift 6（strict concurrency有効）
- バックエンド: Firebase（Firestore、Auth、Cloud Messaging、Functions）。Functions・Firestoreのルールとインデックス・Hostingのコードとデプロイは [homete_backend](https://github.com/stotic-dev/homete_backend) で管理する
- CI/CD: GitHub Actions + Xcode Cloud + Fastlane

## よく使うコマンド

### iOS開発

```bash
# 変更に関係するモジュールと、必要なビルド・テスト・VRTを表示（起点は BASE=<ref>、既定は origin/main）
make affected

# 変更に関係するLocalPackage・UIPackageのターゲットだけiOS向けにビルドし、影響が届くならInfraPackageもビルド
make build-affected

# 変更に関係するテストターゲットだけ実行（最も使う。xcodebuildは使わない）
make test-affected

# HometeAppCoreのViewModelをCLI・行動テストで動かす（シミュレーター不要。手順は doc/tech/agent-cli.md）
make test-behavior
make run-cli SCENARIO=<名前>   # 標準入力の ls / do <JSON> に標準出力のJSONで答える
make cli-monkey                # 全シナリオをCLIでランダムに操作し、クラッシュ・ハング・不整合を探す（ローカル専用。手順は doc/tech/agent-cli.md）

# 行動テスト・CLIをFirebase Emulator Suiteに向ける（CIでは流さない。手順は doc/tech/agent-cli.md）
make emulator-start            # HOMETE_BACKEND_DIR=<homete_backend>（既定は ../homete_backend）
xq run --sim "iPhone 17" -- make test-behavior-simulator   # iOSシミュレーター
make test-behavior BACKEND=emulator                         # macOS（Keychainをメモリ上の保存に差し替える）
make run-cli SCENARIO=<名前> BACKEND=emulator
make test-emulator-clients                                  # HometeFirebaseClientsのClientを本物のSDK・ルール・Functionsで確かめる（macOS）
make emulator-stop

# 直接変えたHometeUI・FeatureUIのプレビューだけ、iOS 27.0のiPhone 16でVRTを流す（参照スナップショットは更新しない）
make snapshot-affected

# 全ターゲットが対象の版。判定が当てにならないときや頼まれたときだけ使う
# FILTER=<テストターゲット/Suite名>で絞れる。カバレッジ付きの make test-packages はCI用
make test-packages-fast
make build-local-package
make build-ui-package

# InfraPackage（HometePersistence・HometeFirebaseClients・HometeInfrastructure・AppRoot）をビルド。make build-affected が必要なときに呼ぶ
make build-infra-package

# SwiftFormatを全体にかける
make format

# VRT(Prefire)のビルドが壊れる#Previewを静的に検出
make check-previews

# SwiftLint（ビルド時にSPMプラグインとして自動実行される。単体で流す場合）
ProjectTools/.build/arm64-apple-macosx/debug/swiftlint lint

# プロジェクトのセットアップ（ProjectToolsビルド、証明書、git hooks）
make setup-project
```

`make` の各ターゲットには `--disable-sandbox` が付いている。理由は `.claude/skills/swift-code-verification/SKILL.md` を参照。

### Fastlane

```bash
# TestFlightへアップロード（証明書が必要）
bundle exec fastlane upload_testFlight

# App Storeへリリース
bundle exec fastlane release

# 開発用プロビジョニングプロファイルをインストール
bundle exec fastlane install_dev_profile

# 本番用プロビジョニングプロファイルをインストール
bundle exec fastlane install_prod_profile
```

## アーキテクチャ

### iOSアプリの構造

**パターン**: カスタムDependency Injectionを用いたクリーンアーキテクチャ

```
Views（SwiftUI）
  ↓ 使用
Stores（@Observableな状態管理クラス）
  ↓ 使用
Clients（プロトコルベースのDI層）
  ↓ 実装
Services（Firestore、SignInWithApple、P2P、NotificationCenter）
  ↓ 操作
Domain Models（Codable構造体）
```

**マルチモジュール構成**（SPM）: 実装コードはメインターゲットではなく `LocalPackage/`・`UIPackage/`・`InfraPackage/` に置かれている。SwiftUIに依存しない値型・Store・UseCase・画面のViewModelとユニットテストは `LocalPackage/`、SwiftUIで描くモジュールは `UIPackage/`（iOS向けのみ・テストなし。[ADR-0071](doc/adr/0071-split-ui-package.md)）、Firebase・AdMob・RevenueCat・GRDBなど重い外部依存を持つモジュールは `InfraPackage/`（[ADR-0046](doc/adr/0046-split-infra-package-from-local-package.md)）。CLI・行動テストは `AgentToolsPackage/`（[ADR-0072](doc/adr/0072-app-core-view-models-and-behavior-cli.md)）。モジュールの一覧・責務・依存関係は **[doc/multimodules_structure.md](doc/multimodules_structure.md)** が正。採用経緯は [ADR-0001](doc/adr/0001-spm-multimodule-structure.md)。

**主要ディレクトリ:**
- `LocalPackage/Sources/HometeModel/` - UIが使う値型のドメインモデル（最下層、依存なし。[ADR-0063](doc/adr/0063-split-ui-modules-from-domain-for-affected-vrt.md)）
- `LocalPackage/Sources/HometeDomain/` - UIが使わない値型・Clientプロトコル・Store・UseCase（`HometeModel`に依存し、再公開する。SwiftUIはimportしない）
- `LocalPackage/Sources/HometeAppCore/` - 画面単位のViewModel・Feature固有のStore（iOSのUIとCLI・行動テストが同じものを使う）
- `UIPackage/Sources/Features/` - 機能ごとに、UIのみのViewとプレビューの`XxxFeatureUI`と、ロジックを持つView（Screen）の`XxxFeature`
- `UIPackage/Sources/HometeUI/` - デザインシステム・共通コンポーネント・Viewユーティリティ（`HometeDomain`には依存しない）
- `UIPackage/Sources/HometeDomainUI/` - `HometeDomain`をSwiftUIにつなぐ部分（Environmentへの登録・`DependenciesInjectLayer`・`RouteResolver`・`.trackScreenView`）
- `InfraPackage/Sources/HometeFirebaseClients/` - Firestore・Functionsを使うClientの`liveValue`実装と`FirestoreService`・`FunctionsService`（AppRootを通さず使えるよう、広告・RevenueCat・UIに依存させない。[ADR-0081](doc/adr/0081-switch-behavior-test-backend-between-fixture-and-emulator.md)）
- `InfraPackage/Sources/HometeInfrastructure/` - それ以外のService（SignInWithApple、Purchase、Advertisement、Messaging、Storage など）
- `InfraPackage/Sources/HometePersistence/` - 端末内の保存先（GRDBの`AppDatabase`、UserDefaultsだけを使うClientの`liveValue`）。Firebaseに依存させず、Linuxでもビルドできるようにしている（[ADR-0080](doc/adr/0080-split-persistence-target-and-linux-behavior-ci.md)）
- `InfraPackage/Sources/HometeEmulatorSupport/` - CLI・行動テストをFirebase Emulator Suiteで動かすためのREST APIの道具（消去・シード・ユーザー作成）。Firebase SDKに依存させず、Linuxでもビルドできるようにしている（[ADR-0081](doc/adr/0081-switch-behavior-test-backend-between-fixture-and-emulator.md)）
- `InfraPackage/Sources/HometeEmulatorClients/` - `HometeFirebaseClients`のClientをエミュレーターに向ける`EmulatorFirebase`（構成・ダミーのApp Check・サインイン・反映待ち）。Linuxではビルドしない
- `UIPackage/Sources/HometeResources/` - アセットとSwiftGen生成コード
- `AgentToolsPackage/` - ViewModelをシミュレーターなしで動かすCLI（`homete-cli`）と行動テスト（[doc/tech/agent-cli.md](doc/tech/agent-cli.md)）
- `InfraPackage/Sources/AppRoot/` - RootView・AppTabView・依存注入レイヤ

**エントリーポイント:**
- `homete/Views/HometeApp.swift` - アプリのエントリーポイント、Firebaseの初期化、App Intentの依存の登録
- `homete/AppIntents/HometeAppShortcuts.swift` - App Shortcuts（`AppShortcutsProvider`はアプリ本体に置く必要があるため、メインターゲットに置く）。Intent本体は`LocalPackage/Sources/HometeAppIntents/`（結果をSwiftUIで描くIntentは`UIPackage/Sources/HometeAppIntentsUI/`）。Intentのタイトルなどのメタデータの文言はアプリ本体の`homete/Resouces/Localizable.xcstrings`から引かれ、フレーズの日本語は`homete/Resouces/AppShortcuts.xcstrings`に入れる（[ADR-0044](doc/adr/0044-app-intents-headless-usecase-and-title-keyed-entity.md)）
- `hometeNotificationService/NotificationService.swift` - Notification Service Extension。同居人から届く家事の完了通知を受けて、今日のふりかえり通知を予約する。アプリが終了していても起動する（[ADR-0021](doc/adr/0021-daily-completion-reminder-on-device.md)）
- `InfraPackage/Sources/AppRoot/RootView.swift` - 起動状態マシン（launching → login → logged in）
- `LocalPackage/Sources/HometeDomain/Dependencies/AppDependencies.swift` - Dependency Injectionコンテナ（Environmentへの登録は`HometeDomainUI`）

### Dependency Injectionパターン

サードパーティフレームワークを使わないカスタムDIシステム:

1. 全てのクライアントは`DependencyClient`プロトコルに準拠し、`.liveValue`（本番）と`.previewValue`（モック）を持つ
2. `AppDependencies`構造体が全てのクライアントを保持し、SwiftUIのEnvironment経由で注入される
3. `DependenciesInjectLayer`ビューラッパーがアプリのルートで依存関係を注入
4. Storeは初期化時に`AppDependencies`を受け取る

**例（フロー）:**
```swift
View → Store（AppDependenciesを受け取る）
     → Client.liveValue（プロトコル実装）
     → FirestoreService（シングルトンactor）
     → Firebase SDK
```

### Firebase連携

**Firestoreサービス** (`InfraPackage/Sources/HometeFirebaseClients/Firestore/FirestoreService.swift`):
- スレッドセーフのためにactorベース
- 汎用CRUD: `fetch()`, `insertOrUpdate()`, `delete()`
- `AsyncStream`を使ったリアルタイムリスナー
- コレクションパスは`CollectionPath.swift`で定義

**Cloud Functions・Firestoreルール・Hosting**: [homete_backend](https://github.com/stotic-dev/homete_backend) にある。関数の一覧とリクエスト・レスポンスは [homete_backend の docs/api.md](https://github.com/stotic-dev/homete_backend/blob/main/docs/api.md) が正。アプリから呼ぶ関数の形を変えるときは、配信済みのアプリとの互換性を保つ

**Remote Config**（詳細は [doc/remote_config.md](doc/remote_config.md)、[ADR-0033](doc/adr/0033-remote-config-fetch-and-per-key-apply-timing.md)、[ADR-0035](doc/adr/0035-force-update-with-realtime-remote-config.md)）:
- 起動時とバックグラウンド復帰時に`RemoteConfigSyncUseCase`が`fetchAndActivate()`する（起動は待たせない）。値をいつ画面へ反映するかは、そのキーを使う領域のStore（例: `AdvertisementStore`、`ForceUpdateStore`）で決める。Remote Config単位のStoreは作らない
- `ads_enabled`は起動時に確定させ、起動中は変えない。キーを足したら`RemoteConfigBoolKey`/`RemoteConfigStringKey`・コンソール（stg/prod）・`doc/remote_config.md`をそろえる
- 強制アップデート（`minimum_required_version`）はリアルタイム更新も購読して判定し直し、`RootView`で画面ごと`ForceUpdateView`に差し替える。判定できない値ならブロックしない
- メンテナンス（`maintenance_enabled`）も同じ仕組みで`MaintenanceView`に差し替え、強制アップデートより優先する。App Intent・NSE・通知/リンクからの遷移も止める（[ADR-0055](doc/adr/0055-maintenance-mode-with-remote-config.md)）。リアルタイム更新の購読は`RemoteConfigSyncUseCase`が1つにまとめて持つ
- App Checkの保護対象外

**認証:**
- `InfraPackage/Sources/HometeInfrastructure/SignInWithApple/`経由でSign in with Apple（プロトコルは`HometeDomain/SignInWithApple/`）
- `AccountAuthClient`がFirebase Auth操作をラップ

**App Check** （詳細は [ADR-0014](doc/adr/0014-firebase-app-check.md)）:

`AppCheckConfigurator.configure(usesDebugProvider:)`（`HometeInfrastructure/AppCheck/`）を`FirebaseApp.configure()`の**前**に呼ぶ。後から呼んでもトークンは付与されない。

| ビルド | プロバイダ | 判定 |
|---|---|---|
| Debug構成（Xcodeから実行） | Debug Provider | `#if DEBUG && !STG` |
| Stg構成（TestFlight） | App Attest | Stg構成にだけ`STG`フラグを定義している |
| Release構成（App Store） | App Attest | DEBUG未定義 |

Stg構成は開発用Firebaseプロジェクトを参照するためDEBUGを定義している。`#if DEBUG`だけではローカルビルドと区別できないので、App Checkのプロバイダ選択では必ず`STG`も見ること。

**デバッグトークンのセットアップ**（Debug構成でFirestore・Functionsを叩くのに必須）:

1. Debug構成でアプリを起動し、コンソールに出る `App Check debug token: 'XXXX-...'` を控える
2. Firebaseコンソールの**stgプロジェクト（`homete-ios-dev-e3ef7`）** → App Check → アプリ タブ → `taichi.satou.hometekure.dev` の ⋮ → デバッグトークンを管理 → 登録する
3. 控えたトークンを `homete/Resouces/Secret_dev.xcconfig` の `APP_CHECK_DEBUG_TOKEN` に設定する

3をやると、Debug構成のビルドだけInfo.plistの `AppCheckDebugToken` にトークンが埋め込まれ、起動時に`AppCheckConfigurator`がSDKの読む環境変数へ設定する。全端末・全シミュレータが同じトークンを使うので、**コンソールへの登録は最初の1回だけで済む**。Xcodeを通さずホーム画面から起動しても効く（スキームの環境変数で渡していた頃は、ホーム画面から起動すると未登録のトークンになって全部拒否されていた）。素の挙動はインストールごとにUUIDを生成して`UserDefaults`に保存するため、シミュレータを消去するたびに再登録が必要になり運用が回らない。

デバッグトークンはApp Attestの検証を丸ごと迂回する合鍵なので、リポジトリにコミットしないこと（`Secret_dev.xcconfig`はgitignore済み）。Stg構成も`Secret_dev.xcconfig`を参照するが、Info.plistへ渡す`APP_CHECK_DEBUG_TOKEN_IN_INFO_PLIST`はDebug構成にだけ定義しているので、TestFlight・App Storeのビルドには埋め込まれない。prodプロジェクトには登録しない。`APP_CHECK_DEBUG_TOKEN`が未設定なら空文字に展開され、SDKはインストールごとのトークン生成にフォールバックする。

FirestoreとCallable関数で有効化の仕組みが違うので混同しないこと。

| | Firestore | Callable Functions |
|---|---|---|
| 強制適用の切り替え | Firebaseコンソール（App Check → APIs） | homete_backendの[`firebase/functions/src/appCheckOptions.ts`](https://github.com/stotic-dev/homete_backend/blob/main/firebase/functions/src/appCheckOptions.ts)の`enforceAppCheck` + デプロイ |
| コンソールのメトリクス | あり | なし（メトリクス対象サービスに含まれない） |

Callable関数のトークン検証は`enforceAppCheck`の値に関係なく常に走り、検証を通った場合だけ`request.app`が埋まる。`enforceAppCheck`は拒否するかどうかだけを制御するので、**`false`のままではSDKのデフォルトと同じで何も有効化されない**。コンソールでは切り替えられないため、変更にはデプロイが必要。

stg / prod とも**強制適用済み**（Firestoreはコンソール、Functionsは`enforceAppCheck: true`）。App Check非対応のビルドはバックエンドに一切アクセスできないので、ローカル開発では上記のデバッグトークン設定が必須。

### 状態管理

**モダンなSwift Concurrency:**
- `@Observable`マクロを使用（CombineやObservableObjectではない）
- Swift 6のstrict concurrencyでアクター分離と`@Sendable`
- 全体的にasync/await、completion handlerは使わない

**起動状態マシン** （`HometeDomain/AppLaunch/LaunchState.swift` の enum を `AppRoot/RootView.swift` が分岐）:
```
launching → notLoggedIn → 説明画面（「はじめる」で匿名サインイン / 「すでにアカウントをお持ちの方」でSign In with Apple）
         ↓
         preLoggedIn(auth) → 登録画面
         ↓
         loggedIn(context) → メインアプリ（AppTabView）
         ↓ 匿名のままグループに参加している
         accountLinkRequired(context) → Apple連携の画面（全画面、スキップ不可）
```

### テスト戦略

**ユニットテスト** (`LocalPackage/Tests/`):
- テストターゲット: `HometeModelTests`、`HometeDomainTests`、`HometeAppCoreTests`、`HometeAppIntentsTests`。UIPackageにはテストを置かない
- 実行: `make test-affected`（`swift test --filter`。xcodebuildは使わない）。変更されたターゲットと、それに依存するターゲットのテストだけを流す（[ADR-0048](doc/adr/0048-verify-only-affected-modules.md)）。カバレッジ付きの`make test-packages`はCI（Danger）用で、ローカルで混ぜるとビルドが全部やり直しになる
- Xcode経由で流す場合のテストプラン: `homete.xctestplan`（上記のターゲットを含む）
- CI: `.github/workflows/ci_local_package.yml`（`LocalPackage/**` の変更でトリガー、macos-26 / Xcode 26.4.1）。PRでは関係するテストだけ、mainへのpushでは全テストを流す

**行動テスト** (`AgentToolsPackage/Tests/HometeBehaviorTests/`):
- `HometeAppCore`のViewModelを、CLI（`homete-cli`）と同じ入口（`AppIntrospector`）で動かし、一連の振る舞いを確かめる。`make test-behavior`（`make test-affected`の対象外。要否は`make affected`が出す）
- 同じテストを、`hometeEmulator.xcodeproj`のホストアプリの中でFirebase Emulator Suiteに向けて流せる（`make test-behavior-simulator`。FirebaseAuthがKeychainを使うためホストアプリが要る。[ADR-0081](doc/adr/0081-switch-behavior-test-backend-between-fixture-and-emulator.md)）
- macOSでも`make test-behavior BACKEND=emulator`でエミュレーターに向けられる。FirebaseAuthのKeychainを`AgentToolsPackage/KeychainShim`のCのライブラリがメモリ上の保存に差し替える（dyldのinterpose）
- CI: `.github/workflows/ci_agent_tools.yml`。書き方・CLIの使い方は [doc/tech/agent-cli.md](doc/tech/agent-cli.md)

**スナップショットテスト** (`hometeSnapshotTests/`):
- プロジェクトはVRT専用の `hometeVRT.xcodeproj`（`homete.xcodeproj` には無い）。参照するパッケージはLocalPackage・UIPackageだけで、Firebaseなどを解決しない（[ADR-0047](doc/adr/0047-vrt-dedicated-xcode-project.md)）。同じパッケージを参照するため、`homete.xcodeproj` とは同時に開けない
- ライブラリ: PointFreeのswift-snapshot-testing 1.19.7（Prefireとともに、UIPackageの`HometeSnapshotTestSupport`経由でリンクする）
- テストプラン: `snapshotTesting.xctestplan`（言語は`-AppleLanguages (ja)`で日本語固定）
- Prefire連携（`.prefire.yml`）でプレビューからテストを生成。対象ソースは `UIPackage/Sources`。プレビューは`HometeUI`と`XxxFeatureUI`にだけ置く
- テストホストはVRT専用の空アプリ `hometeVRTHost`。Firebase/AdMob/RevenueCatをビルドしないためのもの（[ADR-0029](doc/adr/0029-vrt-dedicated-host-app-target.md)）。描画対象のモジュール（`XxxFeatureUI`）は `hometeSnapshotTests` が直接リンクするので、Featureを追加したら `.prefire.yml` の `testable_imports`・`hometeVRT.xcodeproj` のテストターゲットのリンク設定・`scripts/affected-modules.py` の `VRT_MODULES` を更新する
- `AppRoot` はVRT対象外。スナップショットを撮りたいViewは `HometeUI` か `XxxFeatureUI` に置く
- 収録デバイス: iPhone 16 / iPhone SE (2nd generation)、必要OS: 27
- CI上で失敗時は`Build/VRT/SnapshotsFailures`にアップロード
- ローカルでは、直接変えたHometeUI・FeatureUIのプレビューだけ`make snapshot-affected`で流せる。必ずiOS 27.0のiPhone 16で流す（CIとマイナーバージョンまでそろえないと描画に差分が出る）。参照スナップショットの更新はCIに任せる（[ADR-0048](doc/adr/0048-verify-only-affected-modules.md)）
- ローカルVRTのDerivedDataはworktreeごとに分け、全worktreeで共有するCompilation Cacheで2つ目以降のworktreeのビルドを速くしている。worktreeは`wt remove`で消せばDerivedDataも消える。フックを通さずに消した分は`make clean-vrt-derived-data`で掃除する。以前共有していた`~/Library/Developer/Xcode/DerivedData/hometeVRT-affected`（サフィックスなし）は自動では消さないので、移行後に各自が手で消す（[ADR-0075](doc/adr/0075-vrt-derived-data-per-worktree-with-compilation-cache.md)）

**シミュレータでの簡易E2E確認**（`.claude/skills/simulator-e2e-check/`）:
- Xcode MCP + `device-interaction` スキルで実装後の画面をハッピーパス1〜3本だけ実際に操作して確認する。ユニットテスト・VRTの代替ではない
- iOS 27ランタイムでログイン済み・同居人グループ所属済みのシミュレータが前提（Sign in with Appleは自動化できない）

## CI/CDパイプライン

**GitHub Actionsワークフロー:**

1. **`ci_danger.yml`** - PR作成時に実行（`pull_request_target`）
   - Danger実行（SwiftLint）
   - mainへのpushでも走るが、Dangerは実行せずツールのキャッシュをmainに保存するだけ。`pull_request_target`からはmainへのキャッシュ保存が通らないため

2. **`ci_local_package.yml`** - LocalPackageのユニットテスト
   - `LocalPackage/**`への変更でトリガー（macos-26 / Xcode 26.4.1）
   - PRでは`scripts/affected-modules.py`で割り出した、変更に関係するテストターゲットだけを流す。mainへのpushでは全テスト

3. **`ci_infra_package.yml`** - InfraPackageのビルド（`make build-infra-package`）
   - `InfraPackage/**`とLocalPackage・UIPackageのソース・マニフェストへの変更でトリガー。`AppRoot`が全Featureに依存するため、LocalPackage・UIPackage側の変更でも追従漏れを確かめる。UIPackageはユニットテストを持たないので、GitHub ActionsでUIのビルドを確かめるのはここ
   - PRでは、変更がInfraPackageのターゲットまで届くときだけビルドする（テストやHometeSnapshotTestSupportだけの変更ではビルドしない）

   **`ci_agent_tools.yml`** - AgentToolsPackageの行動テスト（`make test-behavior`）と、InfraPackageの`HometePersistenceTests`・`HometeEmulatorSupportTests`。Ubuntu（Dockerの`swift:6.3-noble`）で流す（[ADR-0080](doc/adr/0080-split-persistence-target-and-linux-behavior-ci.md)）。依存は`Package.linux.resolved`の版で解決する。AgentToolsPackage・LocalPackageのソース・`HometePersistence`・`HometeEmulatorSupport`・InfraPackageのマニフェスト・ProjectTools・Makefileの変更でトリガー

4. **`create-release-note.yaml`** - リリースノート生成

5. **`release-snapshot-diff.yml`** - リリースPRで前バージョンとのスナップショット比較
   - `release/*` → `main` のPRへのpushで、前回リリースタグと現在の参照スナップショットをreg-cliで比較（ubuntu）。レポートをartifactにし、PRのコメントを上書き更新する
   - PR作成直後の1回目は`create-release-pr.yml`が`workflow_dispatch`で起動する。`[ci skip]`付きのbotコミットでは走らないので、必要なら手動実行する
   - 意図しない差分の確認は`release-snapshot-review`スキルで行う。経緯は[ADR-0039](doc/adr/0039-release-snapshot-diff-with-reg-cli.md)

6. **`merge-main-into-release.yml`** - リリースPRのブランチへ最新のmainを取り込む（手動実行のみ）
   - `release_branch`入力が空なら、オープンなリリースPRから取り込み先を解決する（1件に定まらなければ失敗）
   - mergeで取り込み、force pushはしない。コンフリクトしたら失敗するので、ローカルで解消してpushする
   - GITHUB_TOKENのpushでは他のワークフローが発火しないため、`release-snapshot-diff.yml`と、メタデータに変更が入ったときの`sync-metadata.yml`をここから起動する。Xcode Cloudは通常どおり起動する

7. **`sync-package-resolved.yml`** - xcodeproj側の`Package.resolved`をInfraPackage・LocalPackageの解決結果にそろえる
   - xcodeprojでビルドすると使われるのはルート（xcodeproj）の`Package.resolved`だけなので、dependabotがパッケージ側だけ更新してもアプリの版は上がらない
   - dependabotのPRでは`pull_request_target`で`scripts/sync-package-resolved.py`を流し、そろえるコミットを積む
   - 手で依存を上げたら`python3 scripts/sync-package-resolved.py`でそろえる。経緯は[ADR-0053](doc/adr/0053-sync-xcodeproj-package-resolved-on-dependabot-prs.md)
   - 同じスクリプトが、Linux（CLI・行動テストのCI）で使う`AgentToolsPackage/Package.linux.resolved`・`InfraPackage/Package.linux.resolved`も、InfraPackageのピン（今はGRDBだけ）から作り直す。そろっていないと`ci_agent_tools.yml`が落ちる

**Firebaseプロジェクトの対応関係**: STGは`homete-ios-dev-e3ef7`（開発・TestFlight、`taichi.satou.hometekure.dev`）、本番は`homete-ios-dev`（App Store配信、`taichi.satou.hometekure`）。プロジェクトIDの`homete-ios-dev`が本番、`-e3ef7`付きがSTGという紛らわしい命名なので取り違えないこと。デプロイ用のエイリアスとサービスアカウントは [homete_backend の ADR-0014](https://github.com/stotic-dev/homete_backend/blob/main/docs/adr/0014-firebase-multi-project-deploy.md) を参照

**Xcode Cloudワークフロー:**

`ci_scripts/` 配下のシェルスクリプトが`$CI_WORKFLOW`の値で処理を分岐する。

1. **`VRT`** - スナップショットテスト
   - `ci_post_clone.sh`: SPMプラグイン検証スキップ + スナップショット参照ファイル確認
   - プロジェクトは `hometeVRT.xcodeproj`、スキームは `hometeSnapshotTests`。`homete.xcodeproj` だとアプリが参照するInfraPackageの依存まで解決される
   - テストプラン `hometeSnapshotTestsForCI` で失敗時の診断収集を止めている（`diagnosticCollectionPolicy` は `"Never"`。`"never"` だとテストプランが読めない）

2. **`VRT_light`** - スナップショットテストを1回だけ流す版（[ADR-0052](doc/adr/0052-vrt-light-workflow-with-build-action.md)）
   - Buildアクション（スキーム `hometeVRTHost`、空のホストアプリだけをビルド）のあと、`ci_post_xcodebuild.sh` が `xcodebuild test` を記録モードで流し、変わった参照PNGをcommit・pushする
   - PRでは `scripts/affected-modules.py vrt-tests --transitive` で、変更から推移的に影響を受けるモジュールのプレビューだけを流す。VRTの設定・`Package.resolved`・`HometeModel`/`HometeUI`/`HometeResources`の変更、リリースPR、起点を決められないときは全件（`HometeDomain`の変更は全Featureが対象になる）。対象が無ければ流さない（[ADR-0063](doc/adr/0063-split-ui-modules-from-domain-for-affected-vrt.md)）
   - テスト結果はXcode Cloudの画面に出ず、`ci_post_xcodebuild.log` で見る。見た目の差分では失敗せず、xcodebuildが落ちたときだけ失敗する

3. **`Upload Stg TestFlight`** - Stg環境TestFlightアップロード
   - `ci_post_clone.sh`: `GOOGLESERVICE_INFO` 環境変数から `homete/GoogleService-Info-dev.plist` をデコード配置

4. **`Upload For AppStore`** - 本番App Storeアップロード
   - `ci_post_clone.sh`: `GOOGLESERVICE_INFO` 環境変数から `homete/GoogleService-Info.plist` をデコード配置
   - `ci_pre_xcodebuild.sh`: `$CI_BUILD_NUMBER` を `agvtool` で全Targetに反映
   - `ci_post_xcodebuild.sh`: archive成功時に `v{version}` の git タグを作成（`$GITHUB_TOKEN` 設定時のみpush）

ビルドの状態・失敗したテスト・ログ・xcresultは `scripts/xcode-cloud.sh`（App Store Connect API）で取れる。手順は `xcode-cloud-check` スキル。Claude Codeのサンドボックス外で動く設定にしてあり、単独で呼ぶ（[ADR-0049](doc/adr/0049-xcode-cloud-cli-outside-claude-sandbox.md)）。

**コード署名:**
- Xcode Cloudが自動管理（証明書・プロビジョニングプロファイルとも）
- 開発用バンドルID: `taichi.satou.hometekure.dev`
- 本番用バンドルID: `taichi.satou.hometekure`

## 重要事項

### SwiftLint設定

- `.swiftlint.yml`で設定
- `force_unwrapping`、`multiline_arguments`、`trailing_closure`などのopt-inルールを有効化
- `identifier_name`、`statement_position`などのルールを無効化
- `ProjectTools`・`DangerTools`・各パッケージ（Local・UI・Infra・AgentTools）の`.build`と`Package.swift`・`vendor`を除外し、それ以外をlint

### Xcode 26対応

Fastlaneのアップロードで`--use-old-altool`を使用。Xcode 26の新しいaltoolはエラー発生時にハングしてエラーを報告しないバグがあるため。`fastlane/Fastfile:25`参照。

### Firebase設定

- 開発環境設定: CIでGitHub secretsからデコード（`FIREBASE_CONFIG_DEV_BASE64`）
- 本番環境設定: GitHub secretsからデコード（`FIREBASE_CONFIG_PROD_BASE64`）
- 設定ファイルはリポジトリにコミットしない（`.gitignore`に含まれる）

### 広告（AdMob）の app-ads.txt

`app-ads.txt` は homete_backend のFirebase Hostingのルートで配信し、App Storeのマーケティングリンク（`fastlane/metadata/ja/marketing_url.txt`）を同じドメインに向けている。設置・更新の手順は **[homete_backend の docs/app_ads_txt.md](https://github.com/stotic-dev/homete_backend/blob/main/docs/app_ads_txt.md)** が正。

本番への反映は homete_backend 側のHostingのデプロイと、このリポジトリの `sync-metadata.yml` の手動実行が必要で、どちらも忘れるとクローラーに届かない。

### ドメインモデル

コアエンティティは家事管理システムを表現:
- **Account**: ユーザー名とcohabitantId参照を持つユーザープロファイル。同居人からも読めるため、FCMトークンは本人だけが読める`Account/{uid}/Private/fcm`に分けている（[ADR-0044](doc/adr/0044-separate-fcm-token-from-account.md)）
- **Cohabitant**: 一緒に住んでいるユーザーのグループ（Account IDの配列としてmembers）
- **HouseworkItem**: 状態、担当者、完了ステータスを持つ個別の家事/タスク
- **HouseworkBoardList**: 日付で整理された家事のコレクション
- **DailyHouseworkList**: 特定の日の家事アイテム

### ローカライズ

文言は日本語をキーにして各モジュールの`Localizable.xcstrings`で管理する。日本語を足す・変えたら同じ変更で英訳も入れ、`make check-translations`で抜けが無いことを確かめる。パッケージ内では`Text("…", bundle: #bundle)` / `.localized("…")`で必ずbundleを指定する。書き方・訳の手順・用語・テストでの言語指定は **[doc/localization.md](doc/localization.md)** が正（経緯は[ADR-0042](doc/adr/0042-localization-with-per-module-string-catalogs.md)）。

### Analyticsイベント

Firebase Analytics（GA4）へ送るイベントの一覧・送信タイミング・パラメータ定義は **[doc/analytics_events.md](doc/analytics_events.md)** が正。イベント名は行動ごとに増やさず機能単位で定義し、パラメータで区別する（[ADR-0009](doc/adr/0009-analytics-event-parameter-design.md)）。イベントを追加・変更したら同ドキュメントも必ず更新する。

### カスタムビルドツール（ProjectTools）

開発ツールは2つのSwift Packageに分かれている。

**`ProjectTools/`** - ビルド時に走るツール:
- **SwiftLint 0.59.1**: バイナリをSPMプラグイン（`SwiftLintPlugin`）としてビルドに組み込み、`swift build` / `swift test` 実行時に自動でlintされる
- **SwiftFormat 0.61.1**: `make format` から呼ぶ
- ビルド: `swift build --package-path ProjectTools --scratch-path ProjectTools/.build`

**`DangerTools/`** - PR自動化（CIのみ）:
- **Danger Swift 3.22.0** + **danger-swift-coverage**
- **Dangerfile** (`DangerTools/Dangerfile.swift`):
  - PRの変更が500行を超えると警告
  - `homete/`の変更ファイルでSwiftLintを実行
  - `Build/test.xcresult`からコードカバレッジをレポート
  - VRTスナップショット（`hometeSnapshotTests/__Snapshots__/PreviewTests.generated`）の差分を報告

> 注意: Dangerの`lintTargets`は`homete`のみで、実装コードの大半がある`LocalPackage/`・`UIPackage/`はPR時のDanger lint対象外。ローカルではSPMプラグインが同じlintを実行するため検知はできる。

## エージェント

プロジェクトでは特定のタスクに特化したエージェントを活用します。

### pdm

プロダクトマネージャーエージェント。機能追加・修正のビジネス観点からのレビューとGitHub Issue起票を担当します。

**使用タイミング:**
- ユーザーが機能要望を出した際にプロアクティブに使用
- ユーザーが明示的に「〇〇の機能を追加するからIssueを使って」と指示した際

**使用スキル:**
- `issue-create`: GitHub Issue作成の手順とテンプレート参照

**重要:** ユーザーが機能要望を出した場合は、このエージェントを使用してビジネス観点からレビューし、適切なIssueを起票してください。

### ios-code-reviewer

Swiftコードの実装完了後に使用する専用のコードレビューエージェントです。

**使用タイミング:**
- 新しい機能の実装完了後（View、Store、Client、Service、Domainモデルなど）
- 既存コードのリファクタリング完了後
- バグ修正完了後
- テストコード作成・更新後

**重要:** Swiftコードのレビューが必要な場合は、このエージェントに任せてください。

**注意:** pdmエージェントとは独立して実行します。pdmはビジネス観点、ios-code-reviewerは技術観点のレビューを担当します。

## Xcode同梱スキルの取り込み

`.claude/skills/` のうち `swiftui-specialist` / `swiftui-whats-new-27` / `modernize-tests` / `audit-xcode-security-settings` はXcode 27に同梱されているAppleのスキルを `xcrun agent skills export --output-dir <dir>` でエクスポートしてそのまま置いたもの。**手で編集しない**（Xcodeを更新したら再エクスポートして差し替え、差分をコミットする）。シミュレータ・実機操作の `device-interaction` は同じ出元だが、Xcode MCPサーバ（`xcrun mcpbridge`）への接続が前提なので `~/.claude/skills/` 側に置いている。

## ルール（.claude/rules/）の運用

`.claude/rules/`配下にルールを追加・編集する際は、Claude Codeのpath-scoped rules機能を使い、対象パターンに一致するファイルを編集・参照するときだけ自動的に読み込まれるようにすること。

- ルールファイル冒頭にYAML frontmatterで`paths:`を指定する（globパターン、複数指定可）

  ```markdown
  ---
  paths:
    - "LocalPackage/Sources/**/*.swift"
  ---
  ```

- 対象を無闇に広げない。実際にそのルールが関係するディレクトリ・拡張子のみを`paths:`に指定する（例: Swift実装のみに関係するルールに`fastlane/**`を含めない）
- プレーンテキストで「対象範囲: 〜のときのみ参照」のように書くだけでは自動スコープにならないため使わない。必ず`paths:`フロントマターで機能として制限する
- 既存ルールの`paths:`は以下の通り。`applyTo:`はスコープ機能として認識されないため使わないこと
  - `**/*.swift`: `swift-code-verification.md`、`swiftui-push-navigation.md`、`prefire-canimport.md`、`ux-writing.md`、`task-closure-capture.md`
  - `UIPackage/Sources/**/*.swift` / `InfraPackage/Sources/**/*.swift`: `dependency-environment-access.md`、`presentation-logic-placement.md`、`screen-view-tracking.md`、`ui-logic-view-separation.md`
  - `LocalPackage/Sources/**/*.swift` / `UIPackage/Sources/**/*.swift` / `InfraPackage/Sources/**/*.swift`: `ui-attributes-in-view.md`
  - `LocalPackage/Tests/**/*.swift` / `AgentToolsPackage/Tests/**/*.swift`: `swift-test-implementation.md`
  - `LocalPackage/Sources/**/*.swift` / `UIPackage/Sources/**/*.swift` / `InfraPackage/Sources/**/*.swift` / `LocalPackage/Tests/**/*.swift`: `localization.md`
  - `.claude/**` / `CLAUDE.md` / `.worktreeinclude`: `claude-config-update.md`
  - `adr.md` / `git-commit.md` は`paths:`を持たない（技術選定・コミット粒度はファイル種別に紐づかないため意図的に常時ロード）

## ファイル整理の規約

新機能を追加する際:

1. **Views**: UIのみのView（`XxxView`/`XxxContent`）とプレビューは `UIPackage/Sources/Features/<機能名>FeatureUI/`、ロジックを持つView（`XxxScreen`/`XxxComponent`）は `UIPackage/Sources/Features/<機能名>Feature/` に追加
2. **ドメインモデル**: UIが使う値型は `LocalPackage/Sources/HometeModel/`、UIが使わない値型（Analytics・RemoteConfigなど）は `LocalPackage/Sources/HometeDomain/` の、ドメイン領域別のサブフォルダに追加
3. **Clients**: `LocalPackage/Sources/HometeDomain/Dependencies/` でプロトコルと`.previewValue`を定義し、`.liveValue`は `InfraPackage/Sources/HometeInfrastructure/` に実装（Firestore・Functionsを使うものは `InfraPackage/Sources/HometeFirebaseClients/`、GRDB・UserDefaultsだけを使うものは `InfraPackage/Sources/HometePersistence/`）
4. **Services**: `InfraPackage/Sources/HometeInfrastructure/` のサブフォルダにインフラコードを追加（Firestore・Functionsは `InfraPackage/Sources/HometeFirebaseClients/`）
5. **Stores**: `LocalPackage/Sources/HometeDomain/` の該当ドメインフォルダにObservable状態管理クラスを追加（1つの画面でしか使わないものは `LocalPackage/Sources/HometeAppCore/`）。画面ごとの状態はHometeAppCoreの`XxxViewModel`に置く
6. **共通UI**: `UIPackage/Sources/HometeUI/` に追加
7. **Tests**: `LocalPackage/Tests/<対象モジュール>Tests/` に対象モジュールの構造をミラー

新しいモジュールを足す場合は `LocalPackage/Package.swift`（SwiftUIで描くなら `UIPackage/Package.swift`、重い外部依存を持つなら `InfraPackage/Package.swift`）と [doc/multimodules_structure.md](doc/multimodules_structure.md) の両方を更新する。

常にDependency Injectionパターンを使用 - ViewからServiceに直接アクセスしない。

## 主要な依存関係

**iOS（SPM）:** バージョンは`UIPackage/Package.swift`・`InfraPackage/Package.swift`が正（LocalPackageは外部依存を持たない）。外部ライブラリはxcodeprojから直接参照しない（理由は[doc/multimodules_structure.md](doc/multimodules_structure.md)）
- Firebase iOS SDK（Auth、Firestore、Messaging、Analytics など）
- swift-snapshot-testing 1.19.7
- Prefire 6.5.0

**ビルドツール:**
- Fastlane（Bundler/Gemfile経由）
