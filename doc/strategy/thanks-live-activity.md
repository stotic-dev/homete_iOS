# ありがとうを促すLive Activity 実装方針

> 関連Issue: [#522 ありがとうを促すLive Activity（21時〜0時・日本時間）をpush-to-startで表示する](https://github.com/stotic-dev/homete_iOS/issues/522)
> バックエンド: [#524 Live Activityのpush-to-start配信をバックエンドに追加する](https://github.com/stotic-dev/homete_iOS/issues/524)（実装は homete_backend）
> ブランチ: `feat/thanks-live-activity`
> ADR: [ADR-0073](../adr/0073-thanks-live-activity-push-to-start.md)（ADR-0021を一部覆す）

## ステータス

- [x] 要件確定
- [x] 設計確定
- [ ] 実装完了
- [ ] テスト追加完了
- [ ] PRレビュー完了
- [ ] マージ完了

## 概要

ふりかえり通知（ADR-0021）は設定時刻に1回出すだけで見逃されやすい。その日に家事の完了があったグループのメンバーに、21:00〜0:00（日本時間）の間、ロック画面とDynamic Islandへ「ありがとうを伝えませんか」を出し続け、ありがとうを伝え合う習慣を後押しする。開始と終了はサーバー（#524）がpush-to-startで行う。

## 要件

### 機能要件

- 表示は21:00〜0:00（日本時間固定）。端末のタイムゾーンが`Asia/Tokyo`の端末だけを対象にする
- その日に家事の完了があったグループ（`Cohabitant`）のメンバーにだけ出す。誰が完了したかは問わない
- 文言（件数は出さない。アプリの外では件数を更新できず表示がずれるため）
  - ロック画面: ほめっと（ハートをわたす）、見出し「ありがとうを伝えていない家事があります」、本文「今日のうちに伝えませんか？」、「今日が終わるまで 2:34:10」のカウントダウン（時:分:秒）
    - ほめっとの画像は、Live Activityが表示サイズを超える画像を描けない（グレーの四角になる）ため、表示サイズ（60×64pt）に縮めた`homette_holdHeart_small`を使う
    - カウントダウンは`Text(timerInterval:)`でOSが1秒ごとに描き直す。終わりの時刻は`attributes.day`の翌日0:00（日本時間）
  - Dynamic Island（コンパクト）: ハートの記号 ＋ カウントダウン。最小表示はハートの記号だけ（ほめっとの絵は小さすぎて潰れるため）
  - Dynamic Island（展開）: ロック画面と同じ見出し・本文・カウントダウン
  - サーバーは「グループで今日家事の完了があったか」しか見ないため、伝え終えた人にも見出しの文言が出ることがある。アプリが前面に来たときに、ありがとうを伝えられる今日の家事が0件なら、表示中のLive Activityを終了する（PR2）
- タップすると、ありがとうの対象一覧（`ThanksTargetListScreen`、#453の一括ありがとう）を開く
- 0:00にサーバーが終了させる。届かなかった場合に備えて、アプリが前面に来たときも前日以前のLive Activityを終了する
- 設定
  - 通知設定画面に「Live Activity」のON/OFFを追加する。**初期値はON**
  - ふりかえり通知の時刻設定は通知用としてそのまま残す
  - ONの間は「Live Activityを表示する日は、ふりかえり通知は届きません」と明示する（例: 通知を22:00にしていても、21:00にLive Activityが出て、22:00の通知は出ない）
  - タイムゾーンが`Asia/Tokyo`でない端末では、Live Activityの項目を出さない
  - OSの設定でLive Activityを許可していない端末では、許可されていないことと設定アプリへの導線を出す
- 二重表示の回避
  - Live Activityを受け取れる端末（設定ON・OSで許可・タイムゾーンが`Asia/Tokyo`・push-to-startトークンを登録済み）では、ふりかえりのローカル通知を予約しない
  - 受け取れない端末には従来どおり通知を出す

### 非機能要件 / 制約

- Live Activityの開始・予約はフォアグラウンドのアプリか`LiveActivityIntent`からしか呼べず、NSEからはできない。このためpush-to-startにする（ADR-0073）
- 配信済みの旧バージョンには影響させない。トークンを登録していない端末にはサーバーは何も送らない
- アプリのデプロイメントターゲットはiOS 17.0で、push-to-startのトークン（`pushToStartTokenUpdates`）はiOS 17.2から。17.2未満の端末は`#available`で外し、「受け取れない端末」として従来どおりふりかえり通知を出す。設定画面にもLive Activityの項目を出さない
- `ActivityAttributes`はFirebaseに依存しないLocalPackageのモジュールに置き、アプリとWidget Extensionで共有する
- ActivityKitはmacOSでもimportできるが`ActivityAttributes`が使えないため、`swift test`（macOS）でビルドが通るよう`#if os(iOS)`で囲う。判定ロジックはActivityKitに依存しない`HometeDomain`側に置き、ユニットテストする
- 見た目はUIPackageのFeatureUIに置いてVRTで撮る。Widget Extensionは`ActivityConfiguration`と`DynamicIsland`で並べるだけにする

## 設計方針

### 1. #524と合わせるデータの形

| 場所 | フィールド | 型 | 書く人 | 説明 |
|---|---|---|---|---|
| `Account/{uid}/Private/liveActivity` | `pushToStartToken` | string（16進） | iOS | `Activity<ThanksReminderAttributes>.pushToStartTokenUpdates`の最新値 |
| 同上 | `updateToken` | string（16進）/ 無し | iOS | 開始されたLive Activityの`pushTokenUpdates`。0:00の終了に使う。終了したら消す |
| 同上 | `updatedAt` | timestamp | iOS | 最後に書いた時刻（古いトークンの掃除用） |
| `Cohabitant/{id}` | `lastCompletedDay` | string（`yyyy-MM-dd`、日本時間） | iOS | 家事の完了があった最後の日。21:00のジョブはこれが今日（JST）のグループだけを対象にする |

- 本人だけが読み書きできるよう、`Private`配下に置く（FCMトークンと同じ）。ルールは#524で足す
- 設定OFF・OSで不許可・タイムゾーンが外れた・ログアウトしたら、`Private/liveActivity`のドキュメントごと消す
- `lastCompletedDay`は、既存の「同居人への完了通知を1日1回だけ送る」判定（`DailyCompletionReminderUseCase.notifyCompletedIfNeeded`）と同じタイミングで書く。この端末からは1日1回だけの書き込みになる。日付は端末のタイムゾーンではなく日本時間で作る

push-to-startのペイロード（#524が送る形）:

```json
{
  "aps": {
    "timestamp": 1764331200,
    "event": "start",
    "attributes-type": "ThanksReminderAttributes",
    "attributes": { "day": "2026-11-28" },
    "content-state": {},
    "alert": { "title": "ありがとうを伝えていない家事があります", "body": "今日のうちに伝えませんか？" }
  }
}
```

- `attributes-type`は型名と完全一致させる。型名を変えると開始できなくなるため、変えない旨をコメントに書く
- `day`はその日（JST）。アプリが前面に来たとき、`day`が今日でないものを終了する
- 終了は`event: end`と、過去の`dismissal-date`（#524）

### 2. モジュール

| モジュール | パッケージ | 中身 |
|---|---|---|
| `HometeModel` | LocalPackage | `ThanksLiveActivitySetting`（ON/OFF、初期値ON） |
| `HometeDomain` | LocalPackage | `ThanksLiveActivityClient`（トークンの購読・OSの許可・実行中のActivityの終了）、`LiveActivityTokenClient`（Firestoreへの保存・削除）、`ThanksLiveActivityUseCase`（受け取れるかの判定・トークンの登録/削除・前日分の終了）、`ThanksLiveActivityEligibility`（判定の値型） |
| `HometeLiveActivity`（新規） | LocalPackage | `ThanksReminderAttributes: ActivityAttributes`と`ThanksLiveActivityClient.liveValue`。Firebaseに依存しない。アプリ・Widget Extension・NSEから使える |
| `ThanksLiveActivityFeatureUI`（新規） | UIPackage | ロック画面・Dynamic Island各部の見た目（ふつうのSwiftUI View）とプレビュー。VRTの対象 |
| `HometeInfrastructure` | InfraPackage | `LiveActivityTokenClient.liveValue`（`Private/liveActivity`）と、`CohabitantClient`への`lastCompletedDay`の書き込み |
| `hometeWidgetExtension`（新規ターゲット） | homete.xcodeproj | `WidgetBundle`と`ActivityConfiguration`。見た目は`ThanksLiveActivityFeatureUI`を並べ、`widgetURL`でディープリンクを付ける |

`doc/multimodules_structure.md`、`.prefire.yml`の`testable_imports`、`hometeVRT.xcodeproj`のリンク設定、`scripts/affected-modules.py`の`VRT_MODULES`を更新する。

### 3. 受け取れるかの判定と、ふりかえり通知の抑止

```swift
/// Live Activityを受け取れるか
public struct ThanksLiveActivityEligibility: Equatable, Sendable {
    public let isSettingEnabled: Bool
    public let areActivitiesEnabled: Bool   // ActivityAuthorizationInfo
    public let isInJapanTimeZone: Bool      // TimeZone.current.identifier == "Asia/Tokyo"
    public var canRegisterToken: Bool { isSettingEnabled && areActivitiesEnabled && isInJapanTimeZone }
}
```

- トークンを登録できたら、App GroupのUserDefaultsに「受け取れる」を保存する（`canReceive`）。消したら落とす
- `DailyCompletionReminderUseCase.scheduleToday`は、`canReceive`なら予約せず取り消す。NSEからも同じ値を読むため、App Groupに置く
- 判定の更新は、起動時・前面復帰時・設定変更時・トークン更新時に`ThanksLiveActivityUseCase`が行う。判定が変わったら、今日のふりかえり通知を予約し直す

### 4. トークンの購読

- ログイン後、`LaunchStateStore`のFCMトークンと同じ流れで、`pushToStartTokenUpdates`を購読して`Private/liveActivity`へ保存する
- `Activity<ThanksReminderAttributes>.activityUpdates`を購読し、開始されたActivityの`pushTokenUpdates`を`updateToken`に保存する。push-to-startで開始されると、OSがアプリをバックグラウンドで起こしてトークンを渡す
- 前面に来たとき、`day`が今日（JST）でないActivityを`end(dismissalPolicy: .immediate)`で終了し、`updateToken`を消す

### 5. ディープリンク

- `widgetURL`は`<INVITE_URL_SCHEMEと同じカスタムスキーム>://thanks-target-list`
- `RootView.onOpenURL`で解析し、`PendingRoute.thanksTargetList`を積む。メンテナンス中は既存の招待リンクと同じく破棄する
- `HomeView`が`pendingRoute`を見て、`RegisteredContentRoute.thanksTargetList`をpushする（お知らせ一覧と同じ取り回し）

### 6. Analytics

`doc/analytics_events.md`に機能単位のイベント`thanks_live_activity`を足す（ADR-0009）。

| `action` | パラメータ | タイミング |
|---|---|---|
| `open` | — | Live Activityのタップでアプリが開いた |
| `setting_change` | `is_enabled` | 設定画面でON/OFFを切り替えた |

表示回数はサーバーの送信件数（#524のログ）で見る。

### ファイル配置

| 種別 | パス | 役割 |
|---|---|---|
| 新規モデル | `LocalPackage/Sources/HometeModel/ThanksLiveActivity/ThanksLiveActivitySetting.swift` | 設定 |
| 新規ドメイン | `LocalPackage/Sources/HometeDomain/ThanksLiveActivity/` | 判定の値型・UseCase |
| 新規Client | `LocalPackage/Sources/HometeDomain/Dependencies/ThanksLiveActivityClient.swift`・`LiveActivityTokenClient.swift` | プロトコルと`previewValue` |
| 修正ドメイン | `LocalPackage/Sources/HometeDomain/UseCase/DailyCompletionReminderUseCase.swift` | `canReceive`なら予約しない |
| 修正ドメイン | `LocalPackage/Sources/HometeDomain/Cohabitant/Housework/HouseworkCommandUseCase.swift` | 完了時に`lastCompletedDay`を書く |
| 修正ドメイン | `LocalPackage/Sources/HometeDomain/PendingRoute/PendingRoute.swift` | `.thanksTargetList`とURLの解析 |
| 修正ドメイン | `LocalPackage/Sources/HometeDomain/AppLaunch/LaunchStateStore.swift` | ログイン後にトークン購読を始める |
| 新規モジュール | `LocalPackage/Sources/HometeLiveActivity/` | `ThanksReminderAttributes`、`ThanksLiveActivityClient.liveValue` |
| 新規UI | `UIPackage/Sources/Features/ThanksLiveActivityFeatureUI/` | ロック画面・Dynamic Islandの見た目とプレビュー |
| 修正UI | `UIPackage/Sources/Features/SettingFeatureUI/DailyCompletionReminder/DailyCompletionReminderSettingView.swift` | Live Activityの項目と注意書き |
| 修正UI | `UIPackage/Sources/Features/SettingFeature/DailyCompletionReminder/DailyCompletionReminderSettingScreen.swift` | 設定の読み書き |
| 修正UI | `UIPackage/Sources/Features/HomeFeature/HomeView/HomeView.swift` | `pendingRoute`からありがとう一覧へ |
| 新規Infra | `InfraPackage/Sources/HometeInfrastructure/LiveActivity/LiveActivityTokenClient+Live.swift` | Firestoreへの保存・削除 |
| 修正Infra | `InfraPackage/Sources/HometeInfrastructure/Firestore/Reference/FirestoreExtensionForReferencePath.swift` | `accountLiveActivityTokenRef` |
| 修正Infra | `InfraPackage/Sources/AppRoot/RootView.swift` | `onOpenURL`でディープリンク、前面復帰で前日分の終了 |
| 新規ターゲット | `hometeWidgetExtension/` | Widget Extension本体・Info.plist |
| 修正 | `homete/Info.plist` | `NSSupportsLiveActivities` |
| 新規ADR | `doc/adr/0073-thanks-live-activity-push-to-start.md` | push-to-startの採用。ADR-0021の一部を覆す |

## タスク

### Phase 1: 設計確定

- [x] 日本の判定は端末のタイムゾーン（`Asia/Tokyo`）
- [x] Live Activity設定の初期値はON
- [x] 文言は「ありがとうを伝えていない家事があります」「今日のうちに伝えませんか？」と、今日が終わるまでのカウントダウン（時:分:秒）。Dynamic Islandはハートの記号＋カウントダウン
- [x] 見た目はFeatureUIに置いてVRTの対象にする
- [ ] #524とデータの形（上の表とペイロード）を合わせる
- [ ] Widget ExtensionのバンドルID（`taichi.satou.hometekure.dev.LiveActivity` / `taichi.satou.hometekure.LiveActivity`）をApple Developerに登録し、Xcode Cloudの署名を確認する

### Phase 2: 実装（PRを分ける）

**PR1: 見た目とWidget Extension**
- [x] `HometeLiveActivity`に`ThanksReminderAttributes`
- [x] `ThanksLiveActivityFeatureUI`に見た目とプレビュー（VRTの設定も更新）
- [x] `hometeWidgetExtension`ターゲットの追加、`NSSupportsLiveActivities`
- [x] ディープリンク（`PendingRoute.thanksTargetList`）
- [x] ADR-0073、`doc/multimodules_structure.md`

**PR2: トークン登録・設定・通知の抑止**
- [ ] `ThanksLiveActivitySetting`と保存（App Group）
- [ ] `ThanksLiveActivityUseCase`（判定・トークンの登録/削除・前日分の終了）とテスト
- [ ] アプリが前面に来たとき、ありがとうを伝えられる今日の家事が0件なら、表示中のLive Activityを終了する
- [ ] `LiveActivityTokenClient.liveValue`（`Private/liveActivity`）
- [ ] 完了時の`Cohabitant/{id}.lastCompletedDay`の書き込みとテスト
- [ ] `DailyCompletionReminderUseCase`で受け取れる端末は予約しないこととテスト
- [ ] 通知設定画面のLive Activityの項目・注意書き
- [ ] Analytics（`thanks_live_activity`）と`doc/analytics_events.md`

### Phase 3: 検証

- [ ] `swift-code-verification`スキルに沿ってビルド・SwiftLint・ユニットテスト
- [ ] `make snapshot-affected`でVRT
- [ ] stgに#524をデプロイし、APNsを使って実機で確認（開始・タップでの遷移・0:00の終了・ふりかえり通知が出ないこと）

### Phase 4: PR

- [ ] PR作成（`pr-create`スキル）
- [ ] CI通過
- [ ] レビュー対応
- [ ] マージ

## 関連リンク

- Issue: https://github.com/stotic-dev/homete_iOS/issues/522
- バックエンド: https://github.com/stotic-dev/homete_iOS/issues/524
- 既存実装（参考）:
  - `LocalPackage/Sources/HometeDomain/UseCase/DailyCompletionReminderUseCase.swift`
  - `LocalPackage/Sources/HometeLocalNotification/`（拡張から使うFirebase非依存モジュールの前例）
  - `InfraPackage/Sources/HometeInfrastructure/Firestore/Reference/FirestoreExtensionForReferencePath.swift`（`accountFcmTokenRef`）
  - `LocalPackage/Sources/HometeDomain/PendingRoute/PendingRoute.swift`
  - [ADR-0021](../adr/0021-daily-completion-reminder-on-device.md)
