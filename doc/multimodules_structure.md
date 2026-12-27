# マルチモジュール構成

> この構成を採用した背景・目的・意思決定の経緯は [ADR-0001](adr/0001-spm-multimodule-structure.md) を参照。
> `HometeInfrastructure`・`AppRoot`を`InfraPackage`に分けている経緯は [ADR-0046](adr/0046-split-infra-package-from-local-package.md) を参照。
> UIが使う値型を`HometeModel`に分け、`HometeUI`・`XxxFeatureUI`を`HometeDomain`から切り離している経緯は [ADR-0063](adr/0063-split-ui-modules-from-domain-for-affected-vrt.md) を参照。
> SwiftUIで描くモジュールを`UIPackage`に分けている経緯は [ADR-0071](adr/0071-split-ui-package.md) を参照。
> 画面単位のViewModelを`HometeAppCore`に置き、CLIと行動テストから動かしている経緯は [ADR-0072](adr/0072-app-core-view-models-and-behavior-cli.md) を参照。
> 端末内の保存先（GRDB・UserDefaults）を`InfraPackage`の`HometePersistence`に分け、Linuxでは`HometePersistence`だけを解決・ビルドする経緯は [ADR-0080](adr/0080-split-persistence-target-and-linux-behavior-ci.md) を参照。
> Firestore・Functionsを使うClientの実装を`AppRoot`から`HometeFirebaseClients`へ移し、AppRootを通さずに使えるようにしている経緯は [ADR-0081](adr/0081-switch-behavior-test-backend-between-fixture-and-emulator.md) を参照。
> 一番下の画面を、画面ごとの名前・状態・操作の求め方を持つstructにしてCLIへ載せている経緯は [ADR-0085](adr/0085-introspection-root-as-per-screen-closures.md)、画面をまたぐpushを`screenStack`で表している経緯は [ADR-0086](adr/0086-cross-screen-navigation-in-cli-screen-stack.md) を参照。
> P2P（Multipeer Connectivity）を`P2PSessionClient`の境界の外に置き、パートナー登録の状態をViewModelで持つ経緯は [ADR-0084](adr/0084-p2p-session-client-boundary.md) を参照。
> 家事メモの部品を、単独の遷移先を持たない`HouseworkMemoFeature`にまとめ、Feature間の依存の例外にしている経緯は [ADR-0076](adr/0076-housework-memo-feature-as-shared-parts.md) を参照。

## パッケージ構成

| パッケージ | 置くもの | 外部依存 |
|---|---|---|
| `LocalPackage/` | SwiftUIに依存しない`HometeModel`・`HometeDomain`・`HometeAppCore`・`HometeLocalNotification`・`HometeLiveActivity`・`HometeAppIntents`。ユニットテストはすべてここ | なし |
| `UIPackage/` | SwiftUIで描く`HometeDomainUI`・`HometeUI`・`HometeResources`・`XxxFeature`・`XxxFeatureUI`・`HometeAppIntentsUI`・`HometeSnapshotTestSupport`。iOS向けにだけビルドし、ユニットテストは置かない。`../LocalPackage`をパス依存で参照する | SwiftGenPlugin、Prefire、swift-snapshot-testing（軽いものだけ） |
| `InfraPackage/` | `HometePersistence`・`HometeEmulatorSupport`・`HometeFirebaseClients`・`HometeEmulatorClients`・`HometeInfrastructure`・`AppRoot`。`../LocalPackage`・`../UIPackage`をパス依存で参照する。Linuxでは`HometePersistence`・`HometeEmulatorSupport`（と`../LocalPackage`・GRDB）だけをマニフェストに書く | Firebase、AdMob、UMP、RevenueCat、GRDB |
| `AgentToolsPackage/` | `HometeIntrospection`・`HometeScenarioSupport`・`HometeScenarioEmulator`・`HometeCLI`（`homete-cli`）・行動テスト。`../LocalPackage`と、`../InfraPackage`の`HometePersistence`・`HometeEmulatorSupport`を参照する。`HometeScenarioEmulator`だけはFirebase SDKを使う`HometeEmulatorClients`を参照し、Linuxではマニフェストに書かない。iOSシミュレーターでは`hometeEmulator.xcodeproj`から行動テストを動かす（[doc/tech/agent-cli.md](tech/agent-cli.md)） | GRDB（`HometePersistence`経由） |

LocalPackage・UIPackageにFirebaseなどの重い依存を持ち込まない。ユニットテスト（`make test-packages-fast`）やUIのビルドがそれらを解決・ビルドするようになり、切り出した意味がなくなるため。重い外部SDKが必要な実装は`InfraPackage`に置く。

LocalPackageではAppleのUIフレームワーク（SwiftUI・UIKit）をimportしない。CLI・行動テスト（AgentToolsPackage）から使うため。Viewにつなぐ部分は`HometeDomainUI`に置く。

UIPackageにはユニットテストが無い。ローカルでは`make build-affected`（全体は`make build-ui-package`）でiOSシミュレータ向けにビルドして確かめる。CIではXcode CloudのVRTと`ci_infra_package.yml`がビルドする。

InfraPackageにもユニットテストが無く、`make test-packages-fast`ではビルドされない。`HometeDomain`のClientプロトコルやFeatureの公開APIを変えたら`make build-infra-package`で追従漏れを確かめる（CIでは`ci_infra_package.yml`が同じことをする）。

AgentToolsPackageの行動テストは`make test-affected`の対象にならない。`HometeAppCore`・`HometeDomain`・`HometeModel`・`HometePersistence`・`HometeEmulatorSupport`を変えたら`make test-behavior`も流す。`HometeFirebaseClients`・`HometeEmulatorClients`を変えたら、Clientのエミュレーターのテスト（`make test-emulator-clients`）と、エミュレーターに向けた行動テスト（`make test-behavior-simulator`）も手元で流す（`make affected`が要否を出す。CIでは`ci_agent_tools.yml`が流す）。

## モジュール構成

### 各モジュールの役割

| モジュール | 役割 | 依存先 |
|---|---|---|
| `HometeModel` | UIが使う値型のドメインモデル（`HouseworkItem`・`LoginContext`・`DomainError`、Featureが表示に使う`HouseworkBoardItem`・`TemplateItemEditInput`など）。Store・UseCase・Clientは置かない | なし（最下層） |
| `HometeDomain` | UIが使わない値型（AnalyticsLog・RemoteConfigなど）・Clientプロトコル（P2Pの送受信を包む`P2PSessionClient`も。[ADR-0084](adr/0084-p2p-session-client-boundary.md)）・Store・UseCase・AppRoute。`HometeModel`を再公開する。SwiftUIはimportしない | `HometeModel` |
| `HometeAppCore` | 画面単位のViewModel（機能ごとのフォルダに置く。家事（今日の家事・完了にするシート・家事詳細・家事ボード・未完了の家事の一覧・ありがとう）・家事メモ・家事テンプレート・いつもの家事・ホーム（ダッシュボード）・貢献度・設定（プロフィール・通知・お問い合わせ・サブスクリプションの管理・デバッグメニュー）・ペイウォール・お知らせ・ログイン前の説明とApple連携・オンボーディング・同居人の登録（P2P）と招待からの参加・起動（`AppLaunchViewModel`）・ログイン後のタブ（`AppTabViewModel`。タブの選択と招待リンクからの参加画面））、画面をまたぐpushの並び（`Navigation`の`ScreenNavigationPath`）と、Feature固有のStore（`ContributionStore`・`PaywallStore`・`HouseworkTemplateEditStore`など）・`HouseworkListStore`の画面向けの拡張。非同期の処理を追跡する`TaskTracker`。SwiftUIはimportしない | `HometeDomain` |
| `HometeLocalNotification` | ふりかえり通知（ローカル通知・App Group の設定保存）と、メンテナンス中かどうかの共有（`MaintenanceStateClient`、[ADR-0055](adr/0055-maintenance-mode-with-remote-config.md)）の liveValue 実装。Notification Service Extension からも使うため Firebase に依存させない（[ADR-0021](adr/0021-daily-completion-reminder-on-device.md)） | `HometeDomain` |
| `HometeLiveActivity` | ありがとうを促すLive Activityの`ActivityAttributes`（`ThanksReminderAttributes`）。アプリ本体とWidget Extensionで共有するため Firebase に依存させない。ActivityKitはmacOSで使えないため、中身は`#if os(iOS)`で囲む（[ADR-0073](adr/0073-thanks-live-activity-push-to-start.md)） | なし |
| `HometeAppIntents` | Siri・Spotlight・ショートカットAppから実行するApp Intent・Entity。Firebase の実装はアプリから`AppDependencyManager`経由で受け取るため`HometeInfrastructure`に依存させない（[ADR-0044](adr/0044-app-intents-headless-usecase-and-title-keyed-entity.md)） | `HometeDomain`, `HometeAppCore` |
| `HometeDomainUI`（UIPackage） | `HometeDomain`をSwiftUIにつなぐ部分。`\.appDependencies`などのEnvironmentへの登録・`DependenciesInjectLayer`・`RouteResolver`・`.trackScreenView` | `HometeDomain` |
| `HometeResources`（UIPackage） | アセット（色・画像）・SwiftGen 生成コード | なし |
| `HometeUI`（UIPackage） | デザインシステム・共通コンポーネント・View ユーティリティ・表示に使うEnvironment（`\.now`・`\.houseworkStoragePolicy`）・プレビュー用の環境の設定。Store・Client・Analyticsには依存させない | `HometeModel`, `HometeResources` |
| `XxxFeatureUI`（UIPackage） | UIのみのView（`XxxView` / `XxxContent`）とプレビュー。`HometeDomain`には依存させない | `HometeModel`, `HometeUI`, `HometeResources`、必要なら他の`YyyFeatureUI` |
| `XxxFeature`（UIPackage） | ロジックを持つView（`XxxScreen` / `XxxComponent`）。Environmentから依存を集めてUIのみのViewへ渡し、シート・遷移・Storeの呼び出しを受け持つ。ViewModelにした画面は状態を読んで`send(_:)`するだけにする | `XxxFeatureUI`, `HometeDomain`, `HometeAppCore`, `HometeDomainUI`, `HometeUI`, `HometeResources` |
| `HometeAppIntentsUI`（UIPackage） | Siriの結果をSwiftUIで描くApp Intent（`ShowContributionSummaryIntent`）と、ドネーションの liveValue | `HometeAppIntents`, `HometeDomain`, `ContributionFeatureUI` |
| `HometeSnapshotTestSupport`（UIPackage） | VRT（`hometeSnapshotTests`）が使う SnapshotTesting・Prefire を提供する。アプリ本体からは依存しない | Prefire, swift-snapshot-testing |
| `HometePersistence`（InfraPackage） | 端末内の保存先。SQLite（`AppDatabase`・家事の入力履歴、[ADR-0031](adr/0031-housework-entry-history-in-sqlite.md)）と、UserDefaultsだけを使うClientの liveValue 実装。置き場所・使う`UserDefaults`を渡せる（`AppDatabase(location:)`・`live(userDefaults:)`）。Linuxでもビルドできる | `HometeDomain`, GRDB |
| `HometeEmulatorSupport`（InfraPackage） | Firebase Emulator SuiteのREST APIの道具。向き先（環境変数）、Firestoreの消去・シード、Codable → Firestoreの値の変換、Authのユーザー作成と署名の無いカスタムトークン。Firebase SDKに依存させず、Linuxでもビルドできる（[ADR-0081](adr/0081-switch-behavior-test-backend-between-fixture-and-emulator.md)） | なし |
| `HometeFirebaseClients`（InfraPackage） | Firestore・Functions（とAuth）を使うClientの liveValue 実装と、`FirestoreService`・`FunctionsService`。CLI・行動テストからエミュレーターに向けて使えるよう、広告・RevenueCat・UIPackageに依存させない（[ADR-0081](adr/0081-switch-behavior-test-backend-between-fixture-and-emulator.md)） | `HometeDomain`, FirebaseAuth・FirebaseFirestore・FirebaseFunctions |
| `HometeInfrastructure`（InfraPackage） | それ以外のFirebase（Messaging・Analytics・Remote Config・App Check・Storage）・広告・RevenueCat・SignInWithApple・P2P（MultipeerConnectivity。[ADR-0084](adr/0084-p2p-session-client-boundary.md)）・年齢区分（DeclaredAgeRange。[ADR-0089](adr/0089-declared-age-range-for-age-assurance-laws.md)）のServiceと設定 | `HometeDomain`, Firebase SDK, AdMob, UMP, RevenueCat |
| `HometeEmulatorClients`（InfraPackage） | `HometeFirebaseClients`のClientをFirebase Emulator Suiteに向ける（`EmulatorFirebase`）。`demo-homete`の`FirebaseApp`の構成、ダミーのApp Check、署名の無いカスタムトークンでのサインイン、書き込み・購読の反映待ち。Linuxではマニフェストに書かない（[ADR-0081](adr/0081-switch-behavior-test-backend-between-fixture-and-emulator.md)） | `HometeFirebaseClients`, `HometeEmulatorSupport`, `HometeDomain`, FirebaseAppCheck・FirebaseAuth・FirebaseFirestore・FirebaseFunctions |
| `AppRoot`（InfraPackage） | RootView・AppTabView・依存の注入（`HometeDomainUI`の`DependenciesInjectLayer`を使う）・RouteResolverInjection | `HometeDomain`, `HometeAppCore`, `HometeDomainUI`, `HometeUI`, 全 Feature, `HometeFirebaseClients`, `HometeInfrastructure`, `HometePersistence`, `HometeLocalNotification`, `HometeAppIntents`, `HometeAppIntentsUI` |
| `HometeIntrospection`（AgentToolsPackage） | ViewModelの今の画面・状態・実行できる操作をJSONにし、JSONの操作をViewModelの`send(_:)`へ渡す。一番下の画面は画面ごとに`AgentSession.Root`（`AppIntrospector+<画面>.swift`）で組み立て、pushで重ねた画面は`screenStack`に出す（[ADR-0085](adr/0085-introspection-root-as-per-screen-closures.md)・[ADR-0086](adr/0086-cross-screen-navigation-in-cli-screen-stack.md)） | `HometeAppCore`, `HometeDomain` |
| `HometeScenarioSupport`（AgentToolsPackage） | シナリオごとの端末内の保存先（`ScenarioStorage`。本物の`HometePersistence`に渡す）、Firestore・Functions・購入・認証・P2Pなどのfixture（`FixtureXxxBackend`）、開く元の画面がCLIに無いときの代役（`FixtureXxxHost`）と`Scenario`（画面ごとに`Scenario+<画面>.swift`）。一覧は [doc/tech/agent-cli.md](tech/agent-cli.md) の「外部依存と保存先」。シナリオの外部依存の向き先（`ScenarioBackend`）と、エミュレーターに入れるシード（`ScenarioSeed`） | `HometeIntrospection`, `HometeAppCore`, `HometeDomain`, `HometePersistence`, `HometeEmulatorSupport` |
| `HometeScenarioEmulator`（AgentToolsPackage） | シナリオの環境をエミュレーターに向けて作る（`Scenario.makeEmulatorEnvironment`）。シードを入れて本人でサインインし、本物のClientで`AgentSession`を作る | `HometeScenarioSupport`, `HometeEmulatorClients`, `HometeDomain` |
| `HometeCLI`（AgentToolsPackage） | `homete-cli`。標準入力のコマンドを受け、標準出力へJSONを返す。macOSでは`--backend emulator`でエミュレーターに向けられる | `HometeIntrospection`, `HometeScenarioSupport`, `HometeScenarioEmulator`・`HometeKeychainShim`（macOSだけ） |
| `HometeKeychainShim`（AgentToolsPackage/KeychainShim） | Keychainの汎用パスワードの項目をプロセスの中のメモリに置き換えるCのライブラリ（`.dynamic`）。署名していないmacOSのCLI・`swift test`でFirebaseAuthを動かすため。別のパッケージにしているのは、dyldのinterposeが起動時に読み込む動的ライブラリでしか効かないため | Security |
| `homete`（メインターゲット） | アプリエントリーポイント（`HometeApp.swift`）・App Shortcuts（`AppShortcutsProvider`はアプリ本体に置く必要がある） | `AppRoot`, `HometeInfrastructure`, `HometeAppIntents`, `HometeAppIntentsUI` |
| `hometeNotificationService`（拡張ターゲット） | 古いアプリから届く家事の完了通知を受けて、今日のふりかえり通知を予約する Notification Service Extension（メンテナンス中は予約しない） | `HometeLocalNotification` |
| `hometeWidgetExtension`（拡張ターゲット） | ありがとうを促すLive Activity（ロック画面・Dynamic Island）。見た目は`ThanksLiveActivityFeatureUI`を並べるだけにし、タップで開くURLは`HometeDomain`の`ThanksLiveActivityLink`から取る（[ADR-0073](adr/0073-thanks-live-activity-push-to-start.md)） | `HometeLiveActivity`, `ThanksLiveActivityFeatureUI`, `HometeDomain` |

Featureは、Auth（認証・オンボーディング）・Home（ホーム・お知らせ・招待リンクからのグループ参加）・Housework（家事ボード・登録・詳細）・HouseworkTemplate（家事テンプレート）・
Contribution（がんばりの集計）・FrequentHousework（いつもの家事。[ADR-0020](adr/0020-frequent-housework-as-independent-copy-source.md)）・Setting（設定・問い合わせ）・
CohabitantRegistration（P2P（Multipeer Connectivity）での同居人登録）・Paywall（プレミアムプランのPaywall。[ADR-0070](adr/0070-custom-paywall-view.md)）・
HouseworkMemo（家事メモの表示と編集シート）の10個。それぞれ`XxxFeature`と`XxxFeatureUI`の組になっている。
ありがとうを促すLive Activityの見た目（`ThanksLiveActivityFeatureUI`）だけは、Widget Extensionが並べるだけでロジックを持たないため、`XxxFeature`を持たない。

HouseworkMemoは単独の遷移先（Route）を持たず、家事（Housework）・テンプレート（HouseworkTemplate）・いつもの家事（FrequentHousework）の各画面から使う部品をまとめたもの。
メモの表示・入力の部品（`HouseworkMemoContent`・`HouseworkMemoRow`・`HouseworkDetailMemoContent`・`HouseworkMemoEditView`）は`HouseworkMemoFeatureUI`、
編集シート（`HouseworkMemoEditScreen`）は`HouseworkMemoFeature`に置き、使う側の`XxxFeatureUI`・`XxxFeature`がそれぞれに依存する。
編集シートの状態と判断は`HometeAppCore`の`HouseworkMemoEditViewModel`にあり、使う側はViewModelを持って`.houseworkMemoEditSheet(_:)`でシートを出し、保存の結果を自分の入力へ反映する。購読の状態・ペイウォール・画面の計測は`HouseworkMemoEditScreen`が扱う。
メモの値型（`HouseworkMemo`・`HouseworkMemoDraft`・`HouseworkMemoLimitPolicy`など）は`HometeModel`、保存は各ドメインのStore（`HouseworkListStore`など）にあり、このモジュールには置かない。

外部ライブラリは `UIPackage/Package.swift`・`InfraPackage/Package.swift` からだけ参照し、xcodeproj から直接参照しない。xcodeproj 側にもバージョン指定を持つと、dependabot が `Package.swift` だけを更新したときに指定が食い違い、Xcode Cloud の依存解決が失敗するため。アプリ本体・拡張・テストのターゲットで外部ライブラリが必要になったら、UIPackage・InfraPackage のモジュール経由で使う。

ただし、xcodeproj でビルドするときに使われる `Package.resolved` はルート（xcodeproj）側の1つだけで、InfraPackage・UIPackage 側の `Package.resolved` は読まれない。両者の版は `scripts/sync-package-resolved.py` でそろえ、dependabot の PR では `sync-package-resolved.yml` が自動でそろえる（[ADR-0053](adr/0053-sync-xcodeproj-package-resolved-on-dependabot-prs.md)）。

### ディレクトリ構成

```
LocalPackage/Sources/
  ├── HometeModel/          UIが使う値型（Featureが表示に使う値型はFeature名のフォルダ）・プレビュー/テスト用データ（Utilities/DebugHelper）
  ├── HometeDomain/         UIが使わない値型・Client Protocols + previewValue・Stores・UseCase・AppRoute
  ├── HometeAppCore/        画面単位のViewModel（機能ごとのフォルダ）・Feature固有のStore・ScreenNavigationPath・TaskTracker
  ├── HometeLocalNotification/
  ├── HometeLiveActivity/   ThanksReminderAttributes（アプリとWidget Extensionで共有）
  └── HometeAppIntents/     Intent（AppIntent）/ Entity / Service（App Intentsに依存しない判定）/ HometeAppIntentsConfigurator

UIPackage/Sources/
  ├── HometeDomainUI/       Environmentへの登録・DependenciesInjectLayer・RouteResolver・trackScreenView
  ├── HometeResources/      Assets（Colors.xcassets, Image.xcassets）+ SwiftGen 生成コード
  ├── HometeUI/             DesignSystem・共通コンポーネント・ViewUtilities
  ├── HometeAppIntentsUI/   ShowContributionSummaryIntent・IntentDonationClient.liveValue
  ├── HometeSnapshotTestSupport/
  └── Features/
        ├── XxxFeature/     XxxScreen / XxxComponent・Route enum
        └── XxxFeatureUI/   XxxView / XxxContent + #Preview

InfraPackage/Sources/
  ├── HometePersistence/    LocalDatabase（AppDatabase・家事の入力履歴）・UserDefaultsを使うClientの liveValue
  ├── HometeEmulatorSupport/ エミュレーターのREST API（消去・シード・ユーザー作成）・Codable → Firestoreの値
  ├── HometeFirebaseClients/ Firestore・Functionsを使うClientの liveValue・FirestoreService・FunctionsService
  ├── HometeEmulatorClients/ HometeFirebaseClientsのClientをエミュレーターに向ける（EmulatorFirebase）
  ├── HometeInfrastructure/ Messaging・Remote Config・App Check・Storage・広告・RevenueCatなどのService
  └── AppRoot/              RootView / AppTabView / LaunchScreenView・RouteResolverInjection

AgentToolsPackage/
  ├── Sources/HometeIntrospection/ AppIntrospector（画面ごとのAppIntrospector+<画面>）・AppSnapshot・<画面>Snapshot・ScreenName・AgentSession（+Push）
  ├── Sources/HometeScenarioSupport/ Scenario（画面ごとのScenario+<画面>）・ScenarioBackend・ScenarioSeed・FixtureXxxBackend・FixtureXxxHost
  ├── Sources/HometeScenarioEmulator/ Scenario.makeEmulatorEnvironment
  ├── Sources/HometeCLI/    homete-cli
  ├── KeychainShim/         HometeKeychainShim（macOSだけ。Keychainをメモリ上の保存に差し替える）
  └── Tests/HometeBehaviorTests/

homete（メインターゲット）/
  ├── HometeApp.swift（アプリエントリーポイント）
  └── AppIntents/HometeAppShortcuts.swift（AppShortcutsProvider・AppIntentsPackage）

hometeNotificationService（拡張ターゲット）/
  └── NotificationService.swift（古いアプリからの完了通知の受信時にふりかえり通知を予約）

hometeWidgetExtension（拡張ターゲット）/
  ├── HometeWidgetBundle.swift（入口）
  └── ThanksReminderLiveActivity.swift（ありがとうを促すLive Activity）
```

## モジュール間の依存関係

```mermaid
graph TD
    App["homete<br/>（メインターゲット）"]
    AppRoot["AppRoot"]
    FirebaseClients["HometeFirebaseClients<br/>Firestore / Functions の Client"]
    Infra["HometeInfrastructure<br/>Messaging / 広告 / RevenueCat など"]
    Persistence["HometePersistence<br/>GRDB / UserDefaults"]
    EmulatorSupport["HometeEmulatorSupport<br/>エミュレーターのREST API"]
    EmulatorClients["HometeEmulatorClients<br/>エミュレーターに向けたFirebase"]
    Feature["XxxFeature<br/>XxxScreen"]
    FeatureUI["XxxFeatureUI<br/>XxxView + #Preview"]
    UI["HometeUI"]
    Resources["HometeResources"]
    DomainUI["HometeDomainUI<br/>Environment / RouteResolver"]
    AppCore["HometeAppCore<br/>ViewModel / Feature固有のStore"]
    CLI["AgentToolsPackage<br/>Introspection / CLI / 行動テスト"]
    Domain["HometeDomain<br/>Client / Store / UseCase / AppRoute"]
    Model["HometeModel<br/>値型"]
    Firebase["Firebase SDK など"]

    App --> AppRoot
    AppRoot --> FirebaseClients
    AppRoot --> Infra
    AppRoot --> Persistence
    AppRoot --> Feature
    AppRoot --> DomainUI
    FirebaseClients --> Domain
    FirebaseClients --> Firebase
    Infra --> Domain
    Infra --> Firebase
    Persistence --> Domain
    Feature --> FeatureUI
    Feature --> DomainUI
    Feature --> AppCore
    FeatureUI --> UI
    FeatureUI --> Model
    UI --> Model
    UI --> Resources
    DomainUI --> Domain
    AppCore --> Domain
    CLI --> AppCore
    CLI --> Persistence
    CLI --> EmulatorSupport
    CLI --> EmulatorClients
    EmulatorClients --> FirebaseClients
    EmulatorClients --> EmulatorSupport
    Domain --> Model
```

> **ルール:**
> - 重い外部ライブラリ（Firebase など）への依存は `InfraPackage` のみが持つ。Feature モジュールは外部ライブラリに直接依存しない
> - `HometeFirebaseClients`・`HometeInfrastructure`・`HometePersistence` が Client の `liveValue` を実装し、`AppRoot` の `DependenciesInjectLayer` が Environment 経由で各 Feature に DI する
> - `HometeUI`・`XxxFeatureUI` は `HometeDomain` に依存させない。Store・Client・`routeResolver`・Analyticsが要るViewは `XxxFeature`（または `AppRoot`）側に置き、UIのみのViewには値とクロージャを渡す
> - プレビューは `HometeUI` と `XxxFeatureUI` にだけ置く
> - LocalPackage（`HometeModel`・`HometeDomain`・`HometeAppCore`）は SwiftUI・UIKit・外部SDKに依存させない。CLI（AgentToolsPackage）は UIPackage に依存させず、InfraPackage は `HometePersistence`・`HometeEmulatorSupport` だけを使う
> - Feature モジュール間の直接依存は原則禁止（`HomeFeature`は今日の家事・がんばりの部品を使うため`HouseworkFeature`・`ContributionFeature`に依存する。`HouseworkMemoFeature`（単独の遷移先を持たず、各画面から使うメモの部品だけを持つFeature）には依存してよい。[ADR-0076](adr/0076-housework-memo-feature-as-shared-parts.md)）。Feature 間の画面遷移は RouteResolver パターンを使用する
> - Feature 内部の画面遷移は RouteResolver を使用しない。Feature 専用のルート enum を定義して管理する

## 新しいFeatureを足す手順

1. `UIPackage/Sources/Features/XxxFeatureUI/` と `XxxFeature/` を作り、それぞれに `Localizable.xcstrings` を置く
2. `UIPackage/Package.swift` に `featureUI(name: "XxxFeatureUI")`・`feature(name: "XxxFeature")` とプロダクトを足す（`feature`は同じ名前の`XxxFeatureUI`に自動で依存する）
3. `InfraPackage/Package.swift` の `AppRoot` の依存に `uiPackage("XxxFeature")` を足す
   - 単独の遷移先を持たず部品だけを持つFeature（`HouseworkMemoFeature`など。[ADR-0076](adr/0076-housework-memo-feature-as-shared-parts.md)）は足さない。使う側のFeatureを通して入る
4. VRTの対象にするため、次の3か所をそろえる
   - `.prefire.yml` の `testable_imports` に `XxxFeatureUI`
   - `hometeVRT.xcodeproj` のテストターゲット（`hometeSnapshotTests`）のFrameworksに `XxxFeatureUI`
   - `scripts/affected-modules.py` の `VRT_MODULES` に `XxxFeatureUI`
5. 画面の状態と操作は`HometeAppCore`に`XxxViewModel`として置き、`LocalPackage/Tests/HometeAppCoreTests/`でテストする。UIPackageにはテストを置かない。UIが使う値型は`HometeModel`に置いて`HometeModelTests`でテストする
6. CLI・行動テストから動かすなら、[doc/tech/agent-cli.md](tech/agent-cli.md)の「画面・操作・シナリオを足す」に従ってIntrospectionに画面と操作を足す
7. このドキュメントの「モジュール」の表を更新する

## Feature 間の画面遷移（RouteResolver パターン）

Feature モジュール間で直接依存せずに画面遷移を実現するため、`HometeDomain` に `AppRoute` enum を、`HometeDomainUI` に `RouteResolver` を定義し、`AppRoot` で実態を DI する。

### 使用する場面・しない場面

| 遷移の種類 | 方法 | 例 |
|---|---|---|
| **Feature 間**（別モジュールへの遷移） | `RouteResolver` + `AppRoute` を使用 | `HomeFeature` → `SettingFeature` |
| **Feature 内**（同一モジュール内の遷移） | Feature 専用のルート enum を定義 | `HouseworkFeature` 内の詳細画面遷移 |

`AppRoute` は Feature 間遷移のみを定義する。Feature 内部の画面を `AppRoute` に追加してはいけない。Feature 内の NavigationStack の遷移管理は、各 Feature が独自のルート enum（例: `HouseworkBoardRoute`）と `AppNavigationPath<RouteType>` を使って行う。

### HometeDomain 側（Feature 間ルートのみ）

```swift
// Feature 間遷移のみを定義する
enum AppRoute: Hashable {
    case cohabitantRegistration  // HomeFeature → AuthFeature
    case setting                 // HomeFeature → SettingFeature
}
```

```swift
// HometeDomainUI 側
struct RouteResolver: Sendable {
    private var _resolve: @MainActor @Sendable (AppRoute) -> AnyView

    public init<V: View>(@ViewBuilder resolve: @escaping @MainActor @Sendable (AppRoute) -> V) {
        _resolve = { AnyView(resolve($0)) }
    }

    @MainActor
    public func resolve(_ route: AppRoute) -> some View {
        _resolve(route)
    }
}

extension EnvironmentValues {
    @Entry var routeResolver: RouteResolver = .preview
}
```

### Feature 側（使用例）

```swift
// Feature 間遷移には RouteResolver を使用する
struct HomeView: View {
    @Environment(\.routeResolver) private var router

    var body: some View {
        // ...
        .sheet(isPresented: $isShowSetting) {
            router.resolve(.setting)  // SettingFeature への遷移
        }
        .fullScreenCover(isPresented: $isShowCohabitantRegistration) {
            router.resolve(.cohabitantRegistration)  // AuthFeature への遷移
        }
    }
}

// Feature 内遷移には Feature 専用のルート enum を使用する
enum HouseworkBoardRoute: Hashable {
    case houseworkDetail(HouseworkItem)  // HouseworkFeature 内の遷移
}

extension EnvironmentValues {
    @Entry var houseworkBoardNavigationPath = AppNavigationPath<HouseworkBoardRoute>()
}

struct HouseworkBoardView: View {
    @State var navigationPath = AppNavigationPath<HouseworkBoardRoute>()

    var body: some View {
        NavigationStack(path: $navigationPath.path) {
            // ...
            .navigationDestination(for: HouseworkBoardRoute.self) { route in
                switch route {
                case .houseworkDetail(let item):
                    HouseworkDetailView(item: item)
                }
            }
            .environment(\.houseworkBoardNavigationPath, navigationPath)
        }
    }
}
```

### メインターゲット側（解決実態）

```swift
// AppRoute の各 case に対応する View をメインターゲットで解決する
private struct RouteResolverInjectionModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .environment(\.routeResolver, RouteResolver { route in
                switch route {
                case .cohabitantRegistration:
                    CohabitantRegistrationView()
                case .setting:
                    SettingView()
                case .houseworkApproval(let item):
                    HouseworkApprovalView(item: item)
                }
            })
    }
}
```

## Store の配置方針

Store は `HometeDomain` に配置する。理由:

- Store は特定の画面に依存しない、全画面で再利用可能なビジネスルール・ドメインモデルを提供するオブジェクト
- 複数 Feature から共有される（例: `HouseworkListStore` は `HouseworkBoardView`、`HomeView` 等で利用）
- Client Protocol に依存するが、これも `HometeDomain` 内にあるため整合性が取れる
- メインターゲットで Store を初期化し、Environment 経由で各 Feature に注入

## UseCase の配置方針

> この層を採用した背景・意思決定の経緯は [ADR-0003](adr/0003-usecase-layer.md) を参照。

複数の Store・ドメインモデル・Client を合成するオーケストレーションロジックは、`HometeDomain` の `UseCase` に配置する。

- Store は単一ドメインの状態管理という責務に留め、Store 同士が直接依存し合うことは禁止のまま
- 複数 Store を跨ぐ処理が必要な場合のみ UseCase を新設する。単一 Store で完結する処理は View から直接 Store を呼び出す
- 命名は `〇〇UseCase` とし、メソッド名は用途が分かる名前にする（`execute` のような汎用名は避ける）
- メインターゲット（または `AppRoot`）で必要な Store を組み立てて UseCase に注入し、View には UseCase を渡す

## ViewModel・Feature固有のStoreの配置方針

> この層を採用した背景・意思決定の経緯は [ADR-0072](adr/0072-app-core-view-models-and-behavior-cli.md) を参照。

画面ごとの状態（入力中の値・処理中・エラー・シートの表示・閉じる判断）は、`HometeAppCore` の `XxxViewModel` に置く。
1つの画面でしか使わないStore（`ContributionStore`・`PaywallStore`・`HouseworkTemplateEditStore`）も `HometeAppCore` に置く。

- UIからは`state`を読み、操作は`send(Action)`で送る。状態の変更は`update(Message)`に集め、非同期の結果も`Message`で戻す
- 共有データの正はStore。ViewModelの状態はStoreから作る表示用の写しにし、別の一覧を独立して書き換えない
- 操作の制約（処理中の再要求など）もViewModelで判断し、ボタンの非活性だけに頼らない
- シートを出すかは親のViewModelが持つ。SwiftUIの`.sheet(item:)`のBindingのgetterで読み、下へのスワイプで閉じたらsetterからActionを送る
- エラーは意味を表す型（`DomainError`など）で持ち、文言はUI側で決める
- 非同期の処理は`TaskTracker`から始める（CLI・テストが完了を待てるように）。閉じた画面に後から届く結果は捨てる
- ViewModelは必要なStoreを受け取って業務処理を任せてよい（Store間の依存ではなく、AppCoreからDomainを使う経路）

## 補足・制約事項

- **ProjectTools**（SwiftLint / Danger）は現行のローカルパッケージ形式のまま変更不要
- **Firebase iOS SDK** 等のサードパーティ依存は `InfraPackage` の `HometeInfrastructure` が保持する
- **Swift 6 strict concurrency** との整合性（actor 分離、Sendable 等）は各 Phase で確認する
- **Feature 間の循環依存**を防ぐため、Feature 間の画面遷移は必ず RouteResolver パターンを使用する
