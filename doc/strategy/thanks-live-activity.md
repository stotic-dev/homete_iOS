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

ふりかえり通知（ADR-0021）は設定時刻に1回出すだけで見逃されやすい。今日の家事にありがとうを伝えられるものがある人に、21:00〜0:00（日本時間）の間、ロック画面とDynamic Islandへ「ありがとうを伝えませんか」を出し続け、ありがとうを伝え合う習慣を後押しする。開始と終了はサーバー（#524）がpush-to-startで行う。

## 要件

### 機能要件

- 表示は21:00〜0:00（日本時間固定）。端末のタイムゾーンが`Asia/Tokyo`の端末だけを対象にする
- 21:00の時点で、今日の家事にありがとうを伝えられるものがある人にだけ出す。今日（家事の日付）の完了済みの家事のうち、担当者に自分以外が含まれ、まだ自分がありがとうを送っていないものがある人（`HouseworkBoardItem.canSendThanks`と同じ判定）。判定はサーバー（#524）が家事のデータから行い、iOSは何も書かない
- 見た目
  - ロック画面: ほめっと（ハートをわたす）、見出し「ありがとうを伝えていない家事があります」、本文「今日のうちに伝えませんか？」、「今日が終わるまで 2:34:10」のカウントダウン（時:分:秒）、右にプログレスリングと「あとN件」
    - ほめっとの画像は、表示サイズ（60×64pt）に縮めた`homette_holdHeart_small`を**PNG**で入れる。表示サイズを超える画像はグレーの四角になり、HEICは実機のWidget Extensionで読み込めない（ハードウェアデコーダを使えず`VTDecompression err=-12904`→`decodeImageImp failed`）。HEICだとロック画面全体がスケルトンになる。シミュレータでは起きない
    - カウントダウンは`Text(timerInterval:)`でOSが1秒ごとに描き直す。終わりの時刻は`attributes.day`の翌日0:00（日本時間）
  - Dynamic Island（コンパクト）: 左にほめっと、右にプログレスリング（中にハート）。中身の幅に合わせて横に伸びるため、どちらも高さ24ptにして伸びを最小限にする。最小表示はほめっとだけ
  - Dynamic Island（展開）: ロック画面と同じ見出し・本文・カウントダウン・リングと「あとN件」
  - アプリがまだ件数を数えていない（`progress`が`nil`）ときは、ロック画面と展開表示にリングを出さず、コンパクト表示は下地だけのリングにする
  - すべて伝え終えたら、リングを一周させてチェックと「完了」を出し、見出し「今日のありがとうを伝えきりました」、本文「おつかれさまでした」に変え、カウントダウンを消す。少し経ったら（数分後）OSに消してもらう（PR2）
- プログレスリングの件数（「7. プログレスリングの件数」）
  - 分母（`totalCount`）は、今日の完了済みの家事のうち、担当者に自分以外が含まれるものの数（すでにありがとうを送った分も含む）。残り（`remainingCount`）は、そのうちまだありがとうを送っていないものの数。どちらもその時点の家事のデータだけで決まり、サーバー（#524）と同じ定義にする
  - サーバーが判定するのは21:00の時点だけなので、21:00より後に伝え終えた人にも表示が残る。アプリが前面に来たときに数え直し、0件なら一周したリングにする（PR2）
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

- 本人だけが読み書きできるよう、`Private`配下に置く（FCMトークンと同じ）。ルールは#524で足す
- 設定OFF・OSで不許可・タイムゾーンが外れた・ログアウトしたら、`Private/liveActivity`のドキュメントごと消す
  - ログアウトでは、**`signOut()`の前に**消す。ルールで本人しか消せないため、サインアウトした後では拒否される（#524の追記）。今の`AccountAuthStore.logOut()`は同期で`signOut()`を呼ぶだけなので、非同期にして「表示中のLive Activityを終了→`Private/liveActivity`を消す→`signOut()`」の順にする。消すのに失敗しても（オフラインなど）ログアウトは止めない。残っても配信には影響しない
  - 匿名のアカウントから既存のアカウントへの切り替えと退会では、サーバー（`deleteanonymousaccount`・`deleteuserdata`）が消すので、iOSは何もしない
- 送る相手は、サーバーが`Cohabitant/{id}/Houseworks`から決める。当初は「家事の完了があった最後の日」（`Cohabitant/{id}.lastCompletedDay`）をiOSが書く案だったが、伝えられる家事が無い人にも届くため、サーバーの判定に寄せた（homete_backend の ADR-0074）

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
| `HometeInfrastructure` | InfraPackage | `LiveActivityTokenClient.liveValue`（`Private/liveActivity`） |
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

### 7. プログレスリングの件数

`ThanksReminderAttributes.ContentState`に`progress: ThanksReminderProgress?`（`totalCount`・`remainingCount`）を持たせる。0:00の終了でサーバーが送る`content-state: {}`もデコードできるよう、Optionalにする。

件数は、サーバーもアプリも、その時点の家事のデータだけで決める（開始時の数を覚えておかない）。

- `totalCount`: 今日の完了済みの家事のうち、担当者に自分以外が含まれるものの数（すでにありがとうを送った分も含む）
- `remainingCount`: そのうち、まだ自分がありがとうを送っていないもの（`canSendThanks`）の数

| タイミング | 誰が | どうやって |
|---|---|---|
| Live Activityが始まったとき | サーバー | 21:00のpush-to-startの`content-state`に`progress`を入れる（#524） |
| 同居人が家事の状態を変えたとき | サーバー | 家事の状態を変える操作（完了・もう一度やる・手伝った人を足す・未完了に戻す・やらない・まわす・ありがとう）をCallableに寄せ、その中でサーバーがLive Activityの更新のpushを送る（homete_backend の ADR-0075・homete_backend#39、iOSは#563） |
| アプリでありがとうを伝えたとき | アプリ（前面） | 伝えたその場で数え直して`Activity.update`する。#563のあとはサーバーからも更新が届く |
| アプリが前面に来たとき | アプリ（前面） | 数え直す。古い版のアプリから操作された分（Callableを通らず、更新が届かない）をここで取り戻す |

- 当初は同居人の完了通知に`content-available: 1`を付けてアプリを起こす案だったが、完了通知は端末ごとに1日1回しか送らないため、21:00以降の追加の完了で起こせない。サーバーから更新のpushを送る形にした（#524）
- 残りが0になったら、一周したリングに更新し、`end(_:dismissalPolicy: .after(数分後))`で終える。終えたら`updateToken`を消す

### ファイル配置

| 種別 | パス | 役割 |
|---|---|---|
| 新規モデル | `LocalPackage/Sources/HometeModel/ThanksLiveActivity/ThanksLiveActivitySetting.swift` | 設定 |
| 新規ドメイン | `LocalPackage/Sources/HometeDomain/ThanksLiveActivity/` | 判定の値型・UseCase |
| 新規Client | `LocalPackage/Sources/HometeDomain/Dependencies/ThanksLiveActivityClient.swift`・`LiveActivityTokenClient.swift` | プロトコルと`previewValue` |
| 修正ドメイン | `LocalPackage/Sources/HometeDomain/UseCase/DailyCompletionReminderUseCase.swift` | `canReceive`なら予約しない |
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
- [x] 文言は「ありがとうを伝えていない家事があります」「今日のうちに伝えませんか？」と、今日が終わるまでのカウントダウン（時:分:秒）
- [x] 伝え終えた割合をプログレスリングで出す。Dynamic Islandのコンパクト表示はほめっと＋リング。件数はアプリがバックグラウンドで数える
- [x] 見た目はFeatureUIに置いてVRTの対象にする
- [x] #524とデータの形（上の表とペイロード）を合わせる（homete_backend#38）
- [ ] Widget ExtensionのバンドルID（`taichi.satou.hometekure.dev.LiveActivity` / `taichi.satou.hometekure.LiveActivity`）をApple Developerに登録し、Xcode Cloudの署名を確認する

### Phase 2: 実装（PRを分ける）

**PR1: 見た目とWidget Extension**
- [x] `HometeLiveActivity`に`ThanksReminderAttributes`
- [x] `ThanksLiveActivityFeatureUI`に見た目とプレビュー（VRTの設定も更新）
- [x] プログレスリングの見た目と`ContentState.progress`（デバッグメニューからは固定の件数で開始）
- [x] `hometeWidgetExtension`ターゲットの追加、`NSSupportsLiveActivities`
- [x] ディープリンク（`PendingRoute.thanksTargetList`）
- [x] ADR-0073、`doc/multimodules_structure.md`

**PR2: トークン登録・設定・通知の抑止**
- [x] `ThanksLiveActivitySetting`と保存（App Group）（`ThanksLiveActivityPreferenceClient`）
- [x] `ThanksLiveActivityUseCase`（判定・トークンの登録/削除・前日分の終了）とテスト
- [x] プログレスリングの件数を数えて`Activity.update`する（ありがとうを伝えたとき・前面に来たとき。件数の定義はサーバーと同じ）とテスト。同居人の操作での更新は#563（Callableへの切り替え）でサーバーが送る
- [x] 伝えられる今日の家事が0件になったら、一周したリングにして数分後に終了する
- [x] `LiveActivityTokenClient.liveValue`（`Private/liveActivity`）
- [x] ログアウトでは`signOut()`の前に、表示中のLive Activityを終了して`Private/liveActivity`を消す（`AccountAuthStore`は変えず、設定画面のログアウトで`ThanksLiveActivityUseCase.prepareForLogOut`を待ってから`logOut()`する）とテスト
- [x] `DailyCompletionReminderUseCase`で受け取れる端末は予約しないこととテスト
- [x] 通知設定画面のLive Activityの項目・注意書き
- [x] Analytics（`thanks_live_activity`）と`doc/analytics_events.md`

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
