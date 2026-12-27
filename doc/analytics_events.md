# Analytics（GA4）イベント設計

> イベント名を行動ごとに増やさない方針を採用した背景は [ADR-0009](adr/0009-analytics-event-parameter-design.md) を参照。

Firebase Analytics（GA4）へ送信するイベントの一覧と、送信タイミング・パラメータの定義。
**イベントを追加・変更する場合は、実装と合わせて必ずこのドキュメントを更新すること。**

## 実装の場所

| 役割 | ファイル |
|---|---|
| イベントの定義（name / parameters の組み立て） | `LocalPackage/Sources/HometeDomain/AnalyticsLog/AnalyticsEvent.swift` |
| 機能単位のパラメータ設計 | `LocalPackage/Sources/HometeDomain/AnalyticsLog/<機能名>AnalyticsAction.swift` |
| 送信インターフェース | `AnalyticsClient`（`liveValue`は`HometeInfrastructure`） |
| 画面表示の送信 | `AppScreen`、`View.trackScreenView(_:)`（`HometeDomain`） |

送信は必ず `AnalyticsEvent` のstaticファクトリ経由で行う。Viewやストアが `AnalyticsEvent(name:parameters:)` を直接呼ぶと、
このドキュメントとの対応が追えなくなるため禁止。

## 命名ポリシー

1. **イベント名は「機能・文脈」の単位で作る。** ユーザーの個別の行動ごとに名前を増やさない
   （GA4はプロパティごとに定義できるイベント名の数に上限があり、使い切ると新しい計測ができなくなる）
2. **どの行動かはパラメータで区別する。** 画面を `step`、操作を `action`、結果を `result` で表す
3. **イベント名は`snake_case`**。パラメータ値も`snake_case`
4. **`result` は真偽値の文字列にしない。** GAのレポート上でそのまま意味が読める語（`granted` / `denied` など）にする
5. パラメータのキーは機能をまたいで使い回す。GA4のカスタムディメンションにも登録数の上限があるため、
   `isGranted` / `isPremium` のように行動ごとのキーを増やさない

## ユーザープロパティ

「プレミアム会員かどうか」のようにユーザーに紐づき、かつ複数のイベントを横断して分析したい軸は、
イベントパラメータではなくユーザープロパティとして送る。各イベントのパラメータに持たせると送信箇所ごとに
付け忘れが起きる上、GA4のカスタムディメンションの登録数を無駄に消費するため。

| 実装 |
|---|
| `AnalyticsUserProperty`（`HometeDomain/AnalyticsLog/`）、`AnalyticsClient.setUserProperty` |

| プロパティ名 | 値 | 説明 | 設定タイミング |
|---|---|---|---|
| `is_premium` | `true` / `false` | プレミアム会員かどうか | `SubscriptionStore`のエンタイトルメント状態が変化したとき（ログイン後の取得・購読更新・復元・ログアウト） |
| `has_cohabitant` | `true` / `false` | 同居人グループに参加済みかどうか | `LoginContext`が確定したとき（`RootView`でログイン状態が決まるたび）。ログアウト・退会時と、匿名から既存のアカウントへ切り替えたときは削除 |
| `cohabitant_member_count` | 数値の文字列 | 同居人グループのメンバー数（自分を含む） | `CohabitantStore`がグループのスナップショットを受信し、メンバー一覧を更新したとき。ログアウト・退会時と、匿名から既存のアカウントへ切り替えたときは削除 |
| `is_anonymous` | `true` / `false` | 匿名認証のまま（Appleアカウントと未連携）かどうか | `LoginContext`が確定したとき（`LaunchStateStore`でログイン状態が決まるたび。Apple連携の後も含む）。ログアウト・退会時と、匿名から既存のアカウントへ切り替えたときは削除 |

**分析での使い方:** `is_premium`でセグメントして`housework` / `housework_template`の利用頻度を比較すると、
プレミアム機能が実際にどれだけ使われているかが分かる。`has_cohabitant`が`false`のユーザーは家事管理自体が
成立していないため、他の指標から除外して見る必要がある。`is_anonymous`で分けると、匿名で始めた人と
Appleでログインした人のファネル（ニックネーム登録 → パートナー登録 → Apple連携 → グループ参加）を比べられる。

### ユーザーID

Firebase AuthのuidをAnalytics・CrashlyticsのユーザーIDとして送る（`AnalyticsClient.setId`）。BigQueryの`user_id`列に入り、
Firestoreのユーザーと行動を結びつけるのに使う。

| 設定タイミング | 実装 |
|---|---|
| サインイン・匿名サインイン・既存のアカウントへの切り替えに成功した直後（その操作の`login`イベントに付けるため） | `AccountAuthStore` |
| 認証状態が決まるたび（ログインしたまま起動し直したとき・アップデート後を含む。アカウント未登録のオンボーディング中も） | `LaunchStateStore` |

以前はサインインした瞬間にしか設定しておらず、ログインしたまま起動し直した人のイベントに`user_id`が付いていなかった
（[#588](https://github.com/stotic-dev/homete_iOS/issues/588)）。解除は下のリセットで行う。

### ログアウト・退会時のリセット

ユーザープロパティとユーザーIDはSDK側にアプリ再インストールまで残るため、明示的に消さないと、
ログアウト後に送るイベント（ログイン画面の`screen_view`など）や次にログインしたユーザーへ前ユーザーの値が
引き継がれる。`AuthSubscriptionSyncUseCase.syncOnSignedOut()`でまとめてリセットしており、
ログアウト・退会のどちらも`RootView`が認証状態の変化を検知してここを通る。

| 対象 | リセット方法 |
|---|---|
| `has_cohabitant` / `cohabitant_member_count` / `is_anonymous` | `AnalyticsUserProperty.cleared(_:)`（`nil`を送りGA4側のプロパティを削除する） |
| ユーザーID（Analytics / Crashlytics） | `AnalyticsClient.clearId` |
| `is_premium` | 削除せず`false`に更新（`SubscriptionStore.logOut()`）。匿名ユーザーにエンタイトルメントは無く「未加入」が実態のため |

## イベント一覧

### `screen_view`

画面の表示。GA4の予約イベント名・予約パラメータのため、イベント名の登録上限を消費せず、標準レポート（「画面とビュー」）にそのまま載る。

| 項目 | 内容 |
|---|---|
| 送信タイミング | 対象画面が表示された（`onAppear`）とき。前面に別画面を出して戻ってきた場合も再度送信される |
| 実装 | `AppScreen`、`HometeDomain`の`View.trackScreenView(_:)`を各画面のルートViewに付与（`HometeUI`のViewは組み立てる側で付ける） |

| パラメータ | 必須 | 値 | 説明 |
|---|---|---|---|
| `screen_name` | ○ | 下表の`screen_name` | 表示された画面 |
| `screen_class` | ○ | `screen_name`と同じ値 | 画面のクラス。BigQueryでは`firebase_screen_class`、GA4の「ページとスクリーン」の既定の軸（ページタイトルとスクリーンクラス）に入る |

Firebase Analyticsの自動収集`screen_view`は`UIViewController`単位で動作するため、SwiftUIのみで構成している本アプリでは画面遷移が記録されない。そのため自動収集に頼らず、全画面から手動で送信する。

`screen_class`は必ず明示する。省くとSDKが前面の`UIHostingController`のクラス名（SwiftUIのジェネリクスを含み数百文字）を入れ、
上限の100文字を超えて「Screen class name is invalid」となり、画面名（`firebase_screen`）ごと捨てられる。以前はこれで
`screen_view`に画面名が載っていなかった（[#588](https://github.com/stotic-dev/homete_iOS/issues/588)）。
自動の画面計測は切っていないので、アラート（`PlatformAlertController`）やカメラなどUIKitの画面は自動の`screen_view`として記録される。

| `screen_name` | 実装View |
|---|---|
| `launch` | `LaunchScreenView` |
| `force_update` | `ForceUpdateView`（最低バージョンを下回ったときの強制アップデート画面） |
| `maintenance` | `MaintenanceView`（Remote Configの`maintenance_enabled`でアプリ全体を止めているときのメンテナンス画面。強制アップデートより優先して出す） |
| `welcome` | `WelcomeScreen`（ログイン前の説明画面。未ログインで起動すると出る） |
| `login` | `LoginView`（説明画面の「すでにアカウントをお持ちの方」から開く） |
| `registration_account` | `RegistrationAccountView` |
| `account_link` | `AccountLinkScreen`（Apple連携の画面。全画面・設定・Paywallの前などで共通） |
| `onboarding_partner_registration` | `PartnerRegistrationScreen`（オンボーディングのパートナー登録の選択肢） |
| `onboarding_premium_introduction` | `PremiumIntroductionView` |
| `onboarding_notification_permission` | `OnboardingNotificationPermissionGuideView` |
| `paywall` | `PaywallScreen`（`PaywallFeature`。`AppRoot`の`PaywallGate`で付与） |
| `dashboard` | `RegisteredContent` |
| `dashboard_not_registered` | `HomeView`（グループ未参加のホーム。「家事を始める前に」のやることリスト） |
| `cohabitant_registration` | `CohabitantRegistrationView` |
| `cohabitant_join` | `CohabitantJoinView` |
| `cohabitant_completion` | `CohabitantCompletionView` |
| `incomplete_housework_list` | `IncompleteHouseworkListView` |
| `thanks_target_list` | `ThanksTargetListScreen`（ありがとうを伝えられる今日の家事の一覧。ダッシュボードの感謝の促しから開く） |
| `past_thanks_target_list` | `PastThanksTargetListScreen`（昨日から7日前までのありがとう漏れの一覧。ダッシュボードの過去の促しと、今日の一覧の末尾のリンクから開く） |
| `contribution_analytics` | `ContributionAnalyticsView` |
| `housework_board` | `HouseworkBoardScreen` |
| `housework_date_picker` | `HouseworkDatePickerView`（家事ボードの年月ラベルから開く、日付を選ぶカレンダーのハーフモーダル） |
| `housework_detail` | `HouseworkDetailView` |
| `housework_postpone_date_picker` | `HouseworkPostponeDatePickerView`（家事詳細の「別の日にまわす…」から開く、まわす日を選ぶカレンダーのハーフモーダル） |
| `housework_register` | `RegisterHouseworkView` |
| `housework_complete` | `HouseworkCompleteView`（家事を完了にするハーフモーダル） |
| `housework_add_helper` | `HouseworkAddHelperView`（完了した家事に手伝った人を追加するハーフモーダル） |
| `housework_request` | `HouseworkRequestView`（家事をお願いする人を選ぶハーフモーダル。家事詳細の「お願いする…」「ほかの人にお願いする…」、家事ボードの行のメニュー・複数選択の「お願いする…」から開く） |
| `housework_thanks` | `HouseworkThanksView`（ありがとうを伝えるハーフモーダル） |
| `housework_memo_edit` | `HouseworkMemoEditScreen`（家事メモの編集シート。開く側で付ける。家事の追加・家事詳細・テンプレートの編集・いつもの家事の編集から開く） |
| `housework_image_viewer` | `HouseworkImageViewerScreen`（家事詳細で、家事に添えた画像をタップして開く拡大表示） |
| `housework_template` | `HouseworkTemplateView` |
| `housework_template_detail` | `HouseworkTemplateItemDetailView` |
| `housework_template_edit` | `HouseworkTemplateItemEditModal` |
| `frequent_housework_management` | `FrequentHouseworkManagementView` |
| `frequent_housework_edit` | `FrequentHouseworkEditModal` |
| `frequent_housework_category` | `FrequentHouseworkCategoryView`（いつもの家事のカテゴリ管理） |
| `frequent_housework_import` | `FrequentHouseworkImportView`（テンプレートからの取り込み） |
| `announcement_list` | `AnnouncementListScreen`（お知らせの一覧。ダッシュボードのベルと、お知らせの通知のタップから開く） |
| `announcement_detail` | `AnnouncementDetailScreen` |
| `announcement_modal` | `AnnouncementModalScreen`（起動時に出すお知らせのシート） |
| `setting` | `SettingView` |
| `profile_setting` | `ProfileSettingScreen`（設定画面のプロフィールの行からシートで開く。ユーザー名とプロフィール画像を変える） |
| `profile_image_crop` | `ProfileImageCropScreen`（プロフィール設定で写真を選ぶと全画面で開く。プロフィール画像にする範囲を決める） |
| `inquiry_list` | `InquiryListScreen` |
| `inquiry_detail` | `InquiryDetailScreen` |
| `inquiry_creation` | `InquiryCreationScreen` |
| `subscription_management` | `SubscriptionManagementView` |
| `setting_notification_permission` | `SettingNotificationPermissionGuideView`（通知設定。通知が許可されていない場合） |
| `setting_notification` | `DailyCompletionReminderSettingView`（通知設定。通知が許可されている場合） |
| `license_list` | `LicenseListView` |
| `license_detail` | `LicenseDetailView` |

`#if DEBUG`でのみ存在するデバッグ画面（`DebugMenuView` / `DebugOnboardingScreen`）は対象外。
`CohabitantRegistrationView`の内部状態（スキャン中 / 端末一覧 / 処理中）は画面として分けず、`cohabitant_invitation`など機能ごとのイベントの`action`で区別する。

**分析での使い方:** 画面ごとの表示回数と、画面間の遷移で離脱率が分かる。とくに`dashboard_not_registered`は
同居人グループ未登録のまま離脱しているユーザーの規模を示すため、`cohabitant_registration`への到達率と合わせて見る。

### `login`

| 項目 | 内容 |
|---|---|
| 送信タイミング | Sign in with Apple、または説明画面の「はじめる」での匿名サインインが完了したとき（成功・失敗とも）。ログイン画面でAppleのシートをキャンセルした・シートが失敗したとき |
| 実装 | `AccountAuthStore`、`LoginMethod`、`SignInWithAppleFailure` |

| パラメータ | 必須 | 値 | 説明 |
|---|---|---|---|
| `result` | ○ | `success` / `failure` / `cancel` | 認証に成功したかどうか。`cancel`はログイン画面でAppleのシートを閉じたとき |
| `method` | ○ | `apple` / `anonymous` | サインインの方法。匿名で始めた人とAppleでログインした人を分けて見る（[ADR-0054](adr/0054-start-with-anonymous-auth-and-link-apple-later.md)） |
| `kind` | — | 下表 | Appleのシートでの失敗の種類。Firebaseへのサインインに進む前に失敗した`failure`のみ付与。`encouragement_comment`・`housework`の`kind`と同じキーを使い回し、カスタムディメンションを増やさない |

送信されるパターンと、その送信タイミング:

| `result` | `kind` | 送信タイミング |
|---|---|---|
| `success` | — | Firebaseへのサインインに成功した |
| `failure` | — | Firebaseへのサインインに失敗した（Appleのシートは通った、または匿名サインイン） |
| `failure` | あり | ログイン画面で、Appleのシートがキャンセル以外のエラーで失敗した、または受け取った資格情報からトークンを取り出せなかった |
| `cancel` | — | ログイン画面で、Appleのシートを閉じた（エラーのアラートは出さない） |

| `kind` | 意味 |
|---|---|
| `unknown` | `ASAuthorizationError.unknown`（Appleアカウントにサインインしていない端末などで返る） |
| `invalid_response` / `not_handled` / `failed` / `not_interactive` | 同名の`ASAuthorizationError`のコード |
| `code_<数値>` | 上のどれでもない`ASAuthorizationError`のコード（新しいOSで増えたものなど） |
| `other_error` | `ASAuthorizationError`ではないエラー |
| `invalid_credential` | 認証は通ったが、受け取った資格情報からトークンを取り出せなかった |

Apple連携の画面（`AccountLinkScreen`）でのシートの失敗は`login`ではなく`account_link`の`failure`で見る（シートのキャンセルはこれまでどおり送らない）。

**分析での使い方:** ログイン画面の`screen_view`に対して`login`の`result`の内訳を見ると、ログイン画面で離脱した人が
Appleのシートを開いたのか、開いて閉じたのか、失敗し続けたのかが分かる。`failure`を`kind`で分けると、アプリの不具合か
ユーザーの端末の状態（`unknown`の多さなど）かを切り分けられる（[#588](https://github.com/stotic-dev/homete_iOS/issues/588)）。

### `account_link`

匿名のアカウントをAppleアカウントと連携する行動（[ADR-0054](adr/0054-start-with-anonymous-auth-and-link-apple-later.md)）。

| 項目 | 内容 |
|---|---|
| 実装 | `AccountLinkAnalyticsAction`、`AccountLinkScreen` |

| パラメータ | 必須 | 値 | 説明 |
|---|---|---|---|
| `entry` | ○ | `onboarding` / `required` / `todo` / `setting` / `paywall` | 連携を求めた場所 |
| `result` | ○ | `success` / `cancel` / `conflict_switched` / `failure` | 連携の結果 |

| `entry` | 起点 |
|---|---|
| `onboarding` | オンボーディングのApple連携のステップ（匿名でパートナー登録を終えた直後） |
| `required` | 匿名のままグループに参加していて、全画面で連携を求めた（`RootView`の`.accountLinkRequired`） |
| `todo` | 未参加ホームのやることリストの「サインイン」、または匿名のまま未参加ホームから招待リンクを共有した直後 |
| `setting` | 設定画面の「Appleでサインイン」、または設定から招待リンクを共有した直後 |
| `paywall` | 匿名のままPaywallの起点を踏んだとき（`PaywallGate`） |

| `result` | 送信タイミング |
|---|---|
| `success` | 連携に成功した |
| `cancel` | 連携せずに画面を閉じた、または既存のアカウントへの切り替えの確認で「キャンセル」を選んだ |
| `conflict_switched` | Appleアカウントがすでに使われていて、匿名のアカウントを削除してそのアカウントへ切り替えた |
| `failure` | 連携、または既存のアカウントへの切り替えに失敗した |

Sign in with Appleのシートをキャンセルしたときは何も送らない（OSのシートのキャンセルは画面側で区別できないため）。

**分析での使い方:** `entry`ごとに`success`の比率を見ると、どこで連携を求めると離脱しにくいかが分かる。
`required`の`success`が低いなら、グループに参加した後で止まっている人が多い。

### `logout`

| 項目 | 内容 |
|---|---|
| 送信タイミング | ユーザーがログアウトを実行したとき |
| 実装 | `AccountAuthStore` |
| パラメータ | なし |

### `delete_account`

| 項目 | 内容 |
|---|---|
| 送信タイミング | ユーザーがアカウント削除を実行したとき |
| 実装 | `AccountAuthStore` |
| パラメータ | なし |

### `onboarding`

アカウント登録直後のオンボーディングのパートナー登録・特典説明における行動。

| 項目 | 内容 |
|---|---|
| 実装 | `OnboardingAnalyticsAction`、`PartnerRegistrationScreen` / `PremiumIntroductionView` |

| パラメータ | 必須 | 値 | 説明 |
|---|---|---|---|
| `step` | ○ | `partner_registration` / `premium_introduction` | どの画面での行動か |
| `action` | ○ | `invite` / `nearby` / `invited` / `later` / `shown` / `skipped` | 何が起きたか |

送信されるパターンと、その送信タイミング:

| `step` | `action` | 送信タイミング |
|---|---|---|
| `partner_registration` | `invite` | パートナー登録で「招待リンクを送る」をタップした |
| `partner_registration` | `nearby` | パートナー登録で「パートナーが隣にいる」をタップした（P2Pでの登録画面を開く） |
| `partner_registration` | `invited` | パートナー登録で「招待リンクを受け取った」をタップした（クリップボードの招待リンクを読み取る） |
| `partner_registration` | `later` | パートナー登録で「あとで登録する」をタップした |
| `premium_introduction` | `shown` | 特典説明画面が表示された |
| `premium_introduction` | `skipped` | 「あとで決める」でPaywallを開かずに次へ進んだ |

招待リンクから来た人には選択肢を出さずに参加確認を出すため、`partner_registration`は送らない（参加は`cohabitant_invitation`の`join`で見る）。
選んだ後に登録を終えたかは、`invite`なら`cohabitant_invitation`の`issue(step: onboarding)`、`nearby`・`invited`なら`cohabitant_registration`の`completed`で見る。

**分析での使い方:** `partner_registration`の`action`の比率を見ると、オンボーディングでどの登録方法が選ばれているか、
`later`でパートナー登録を飛ばしている人がどれくらいいるかが分かる。`premium_introduction / shown` を分母に `skipped` の比率を見ると、特典説明自体で
離脱しているユーザーの規模が分かる。Paywallの表示・クローズ（オンボーディング経由も含む）は`paywall`イベントを見る。

> 通知権限の案内（オンボーディング・設定画面の両方）は`notification_permission`イベントに分離した。
> 以前はこのイベントの`step: notification_permission`として計測していた。
> Paywallの表示・クローズ（`paywall_shown` / `paywall_closed`）も`paywall`イベントに分離した。

### `housework`

家事の登録・完了・もう一度やった・手伝った人の追加・ありがとう・未完了に戻す・削除・メモの編集・別の日にまわすにおける行動。`HouseworkListStore`に送信箇所を集約する。
完了・ありがとうは、App Intentと共有する`HouseworkCommandUseCase`から送る。

| 項目 | 内容 |
|---|---|
| 実装 | `HouseworkAnalyticsAction`、`HouseworkListStore`、`HouseworkCommandUseCase`、`HouseworkImageUseCase` |

| パラメータ | 必須 | 値 | 説明 |
|---|---|---|---|
| `action` | ○ | `register` / `complete` / `redo` / `add_helper` / `send_thanks` / `edit_thanks` / `return_incomplete` / `delete` / `edit_memo` / `add_image` / `remove_image` / `postpone` | 何が起きたか |
| `step` | — | `dashboard` / `board` / `detail` / `thanks` / `comment_prompt` / `app_intent` | 起点画面。`comment_prompt`はダッシュボードの感謝の促しから開いた、ありがとうを伝えられる家事の一覧（そこから開いたありがとうを伝える画面を含む）。`app_intent`はアプリを開かずに実行したApp Intent（Siri・Spotlight・ショートカットApp） |
| `executor_type` | — | `self` / `others` / `shared` | 完了にしたときの担当者の組み合わせ（`complete`のみ）。`self`は操作した本人だけ、`others`は本人以外だけ（代わりに記録した）、`shared`は本人を含む複数人（手分けした） |
| `effort` | — | `normal` / `hard` / `very_hard` | 完了にしたときの頑張り度（`complete`のみ）。`normal`はふつう、`hard`はがんばった、`very_hard`はすごくがんばった |
| `role` | — | `requestee` / `other` | お願いされていた家事を完了にしたとき、完了にした人がお願いされた人か（`requestee`）、それ以外か（`other`）。`complete`で、お願い中の家事のときだけ付与する（[ADR-0087](adr/0087-housework-request-as-optional-field.md)）。`housework_request`の`role`と同じキーを使い回す |
| `source` | — | `frequent` / `manual` | いつもの家事から選んだか、新しく入力したか。`register`のみ付与 |
| `kind` | — | `moved` / `merged` | 別の日へまわしたときに、単発の家事として移したか（`moved`）、まわす先の同じテンプレートの家事にまとめたか（`merged`）。`postpone`のみ付与。`encouragement_comment`の`kind`と同じキーを使い回し、カスタムディメンションを増やさない |
| `result` | — | `success` / `failure` | 行動の結果 |
| `item_count` | — | 数値 | 複数選択の一括操作でまとめて書き込んだ家事の件数。一括操作（`complete` / `delete` / `send_thanks` / `return_incomplete`）のときだけ付与し、1件ずつの操作には付けない。GA4のレポートで集計するため、stg / prodの両方でカスタム指標（イベントスコープ）として登録する |

複数選択の一括操作は、操作1回につき1イベントだけ送り、件数は`item_count`で表す（家事1件ごとには送らない）。
送信済みのありがとうや未完了に戻された家事など、書き込む直前の判定で対象から外れた家事は件数に含めず、
対象が0件になった場合はイベントを送らない。どの家事に操作したか（家事IDや家事名）はパラメータに含めない。
値の種類が多すぎて集計できず、家事名はユーザーが入力した内容のため。

送信されるパターンと、その送信タイミング:

| `action` | `step` | 送信タイミング |
|---|---|---|
| `register` | `dashboard` / `board` | 「家事を追加」から新規の家事を登録した（起点はダッシュボード・家事ボードのどちらもありうる）。まとめて登録した場合も家事1件につき1イベント送り、`source`で入力元を区別する |
| `complete` | `dashboard` / `board` / `detail` / `app_intent` | 家事を完了にした（ダッシュボード・家事ボードのクイックアクション、または家事詳細の「完了にする」から開く完了のハーフモーダル。複数選択の一括完了は常に`executor_type=self`・`effort=normal`で、`item_count`を付けて1回だけ送る。`app_intent`はアプリを開かずに完了にしたときで、常に`executor_type=self`・`effort=normal`） |
| `redo` | `dashboard` / `board` / `detail` | 完了した家事を「もう一度やった」として、同じ日・同じ内容の完了済みの家事を新しく登録した（ダッシュボード・家事ボードのクイックアクション、または家事詳細の「もう一度やった」） |
| `add_helper` | `board` / `detail` | 完了した家事に手伝った人を追加した（家事ボードのクイックアクション、または家事詳細の「手伝った人を追加」から開くハーフモーダル）。家事の合計ポイントは変えず、追加後の担当者で配分し直す。1件ずつ配分を決める操作なので複数選択の一括操作にはない |
| `send_thanks` | `board` / `detail` / `thanks` / `comment_prompt` / `app_intent` | 完了した家事に「ありがとう」を伝えた（`app_intent`はアプリを開かずに伝えたとき。家事ボードのクイックアクション・一括操作はコメントなしで、一括操作は`item_count`を付けて1回だけ送る。`thanks`はありがとうを伝える画面からメッセージを添えて送信、`comment_prompt`はダッシュボードの感謝の促しから開いた一覧（今日・昨日までの家事）で、ハートのタップ・メッセージを添えて送信・複数選択の一括送信。一括送信は`item_count`を付けて1回だけ送る）。1人が1つの家事に送れるのは1回まで |
| `edit_thanks` | `thanks` / `comment_prompt` | 送ったありがとうのメッセージを編集した（家事詳細の「送ったメッセージを編集」から開いた画面、またはありがとうを伝えられる家事の一覧から開いた画面で更新）。コメントなしで送ったありがとうに、後から「メッセージを添える」で書き足した場合もこれになる（このときだけプッシュ通知も送る） |
| `return_incomplete` | `dashboard` / `board` / `detail` | 家事を未完了に戻した（家事ボードの一括操作は`item_count`を付けて1回だけ送る） |
| `delete` | `dashboard` / `board` / `detail` | 家事を「やらない」にした（家事ボードの一括操作は`item_count`を付けて1回だけ送る） |
| `postpone` | `dashboard` / `board` / `detail` | 未完了の家事を別の日へまわした（ダッシュボード・未完了の家事・家事ボードのクイックアクションの「明日にまわす」「今日にまわす」、または家事詳細の「別の日にまわす…」から日付を選んだ）。まとめるとき・まわす先に同じ名前の家事があるときは、確認のアラートで了承したときに送る。1件ずつ確かめる操作なので複数選択の一括操作にはない |
| `edit_memo` | `detail` | 家事詳細でメモのテキスト・チェックリストの項目を編集して保存した。チェックの切り替えだけでは送らない（頻度が高く、メモの利用状況を見るには編集だけで足りるため）。家事を追加する画面で入力したメモは`register`に含まれ、これは送らない |
| `add_image` | `dashboard` / `board` / `detail` | 家事に画像を添えた（プレミアムプラン限定）。`detail`は家事詳細の「画像を追加」から選んだ・撮ったとき。`dashboard` / `board`は家事を追加する画面で画像を付けて登録したときで、`register`とは別に送る。一度に何枚添えても、操作1回につき1イベント送る。画像の実体を上げるのに失敗した場合も`failure`になる |
| `remove_image` | `detail` | 家事詳細の画像の拡大表示から、家事に添えた画像を消した。家事を追加する画面で、登録前の画像を外したときは送らない |

いずれも`result`に`success` / `failure`が付与される。`send_thanks` / `edit_thanks`は、家事ドキュメントへのありがとうの記録の結果を表す。プッシュ通知（コメントが初めて付いたときだけ送る）の送信結果は含めない。

**分析での使い方:** `register`の起点画面比率でダッシュボードと家事ボードのどちらが主な追加導線かが分かる。
`source`の比率は、いつもの家事が実際の登録をどれだけ肩代わりしているかの指標になる。
`item_count`の付いたイベントの数と`item_count`の平均で、複数選択の一括操作がどれだけ・何件ずつ使われているかが分かる。
`complete`・`send_thanks`などを家事の件数で比べるときは、一括操作の分を`item_count`の合計で数える（イベント数では1回にまとまっているため）。
`complete`に対する`send_thanks`の比率は、相手の家事に感謝を伝える体験がどれだけ使われているかの指標になる。
`complete` → `return_incomplete`の比率が高い場合は、完了の取り消しが頻発している（誤タップや認識のずれ）と読める。
`complete`のうち`executor_type`が`others` / `shared`の割合で、代わりに記録する・手分けする使い方がどれだけあるかが分かる。
`complete`のうち`effort`が`hard` / `very_hard`の割合で、頑張り度がどれだけ使われているかが分かる（一括完了は頑張り度を選べず常に`normal`になるため、実際の利用率より低く出る点に注意）。
`complete`に対する`redo`の比率で、1日に同じ家事を繰り返す運用がどれだけあるかが分かる。
`postpone`の件数と`step`の比率で、やり残した家事を別の日へまわす使い方がどれだけあり、クイックアクションと家事詳細のどちらから使われているかが分かる。`delete`に対する`postpone`の比率は、やり残した家事を取り下げずに持ち越している割合の目安になる。
`complete`に対する`add_helper`の比率で、完了時に担当者を選びきれず後から足す運用がどれだけあるかが分かる（比率が高い場合は、完了時の担当者選択が使いにくいか、手分けが後から判明しやすいと読める）。
`role`の付いた`complete`のうち`requestee`の割合で、お願いした家事がお願いされた人によって済まされているか（ほかの人が代わりに済ませていないか）が分かる。

### `housework_request`

家事を同居人にお願いする・お願いし直す・取り下げる行動（[ADR-0087](adr/0087-housework-request-as-optional-field.md)）。`HouseworkListStore`から送る。
お願いの書き込みと通知はサーバーの関数が行い、`result`は関数の呼び出しの結果を表す。

| 項目 | 内容 |
|---|---|
| 実装 | `HouseworkRequestAnalyticsAction`、`HouseworkListStore` |

| パラメータ | 必須 | 値 | 説明 |
|---|---|---|---|
| `action` | ○ | `request` / `reassign` / `withdraw` | 何が起きたか |
| `step` | ○ | `register` / `dashboard` / `board` / `detail` | 起点画面。`register`は家事を追加する画面で、登録と一緒にお願いしたとき |
| `role` | ○ | `requester` / `requestee` / `other` | 操作した人と、操作する前のお願いとの関係。新しくお願いしたときは`requester`。お願いし直す・取り下げるときは、お願いした人なら`requester`、お願いされた人なら`requestee`、それ以外なら`other` |
| `has_message` | — | `false` | お願いにメッセージを添えたか。`request` / `reassign`のときだけ付与する。メッセージはリリース2で入れるため、今は常に`false` |
| `result` | ○ | `success` / `failure` | 関数の呼び出しの結果 |
| `item_count` | — | 数値 | 複数選択でまとめてお願いしたときの件数。2件以上のときだけ付与する。`housework`の`item_count`と同じカスタム指標を使い回す |

送信されるパターンと、その送信タイミング:

| `action` | `step` | 送信タイミング |
|---|---|---|
| `request` | `register` / `board` / `detail` | お願いしていない家事をお願いした（家事を追加する画面で「お願いする人」を選んで登録した、家事ボードの行のメニュー・複数選択の「お願いする…」、または家事詳細の「お願いする…」から開くハーフモーダルでお願いした）。家事を追加する画面・家事ボードの複数選択では、まとめて1回だけ送る |
| `reassign` | `board` / `detail` | お願い中の家事を、ほかの人にお願いし直した（家事詳細の「ほかの人にお願いする…」、家事ボードでお願い中の家事を選んで「お願いする…」）。まとめてお願いしたときは、選んだ家事がすべてお願い中のときだけ`reassign`になる |
| `withdraw` | `detail` | お願いを取り下げた（家事詳細の「お願いを取り下げる」）。同居人が先に取り下げていた家事は送らない |

**分析での使い方:** `request`の件数と`step`の比率で、お願いがどの画面から使われているかが分かる。
`reassign`のうち`role=requestee`の割合で、お願いされた人がほかの人へ回している（引き受けられない）割合が分かる。
`request`に対する`withdraw`の比率が高い場合は、お願いが行き違っている、またはお願いの取り消しが多いと読める。

### `encouragement_comment`

ダッシュボードのコメントカード（上の段のあなたへのお願い・自分へのねぎらい・同居人への感謝の促し・過去の促しのどれか、下の段の届いたありがとう）に関する行動。設計は[ADR-0042](adr/0042-encouragement-comment-with-foundation-models.md)。

| 項目 | 内容 |
|---|---|
| 実装 | `EncouragementCommentAnalyticsAction`、`EncouragementCommentViewModel` |

| パラメータ | 必須 | 値 | 説明 |
|---|---|---|---|
| `action` | ○ | `shown` / `tapped` / `dismissed` / `rated` | 何が起きたか |
| `kind` | ○ | `self_praise` / `neutral` / `thanks_prompt` / `past_thanks_prompt` / `received_thanks` / `received_request` | コメントの種類。`self_praise`は自分の実績へのねぎらい、`neutral`は自分の実績がまだない日の中立・励まし、`thanks_prompt`は今日の家事についての同居人への感謝の促し、`past_thanks_prompt`は昨日から7日前までの家事についての感謝の促し（過去の促し）、`received_thanks`は自分の家事に届いたありがとう、`received_request`は今日の家事で自分がお願いされている未完了の家事（あなたへのお願い。[ADR-0087](adr/0087-housework-request-as-optional-field.md)） |
| `result` | `rated`のみ | `good` / `bad` | AIが作成したコメントへの評価。他のイベントと同じ`result`キーを使い、カスタムディメンションを増やさない |
| `step` | ○ | `dashboard` | コメントを出した場所（現状はダッシュボードのみ） |

送信されるパターンと、その送信タイミング:

| `action` | `kind` | 送信タイミング |
|---|---|---|
| `shown` | `self_praise` / `neutral` / `thanks_prompt` / `past_thanks_prompt` / `received_thanks` / `received_request` | ダッシュボードを表示したとき、および出すコメントの種類が変わったとき。カードに出したものをそれぞれ1イベント送る。上の段はあなたへのお願い → 感謝の促し → 過去の促し → ねぎらいの順で出せるものの1つだけを出し、出さなかったものは送らない。過去の促しは1日2回までのため、出さなかった回は送らない。届いたありがとうは1日3回まで・×で閉じたらその日は出さないため、出さなかった回は送らない。ねぎらいを出すときは、生成を待っている間は届いたありがとうも含めて送らない（生成後にもう一度送って二重に数えないため） |
| `tapped` | `thanks_prompt` | 感謝の促しの「ありがとうを伝える」をタップした（ありがとうを伝えられる今日の家事の一覧へ遷移する） |
| `tapped` | `past_thanks_prompt` | 過去の促しの「ありがとうを伝える」をタップした（過去のありがとう漏れの一覧へ遷移する） |
| `dismissed` | `received_thanks` | 届いたありがとうの×をタップした（その日は出さなくなる。その日のうちに新しいありがとうが届いたら、また出す） |
| `rated` | `self_praise` | AIが作成したコメントの「AI」バッジから開いたポップアップで、「よかった」（`good`）か「いまいち」（`bad`）をタップした（`result`に入る）。同じコメントへの評価は1回だけ送る（コメントが作り直されたら再び評価できる） |

ねぎらいをFoundation Modelsで生成したか、固定文言にしたかは`shown`のパラメータにしない（カスタムディメンションを増やさないため。必要になったら追加する）。`rated`はAIが作成したコメントでしか送られないので、生成した文の評価として扱える。生成した文そのものは送らない（家事のタイトルなど、家庭の記録が含まれるため）。

**分析での使い方:** `housework`イベントの`send_thanks`のうち`step=comment_prompt`の割合が、感謝の促しを経由したありがとうの割合（主指標）になる。
`shown`（`thanks_prompt`）に対する`tapped`の比率で、感謝の促しのタップ率が分かる。`past_thanks_prompt`も同じく過去の促しのタップ率が分かる。
`shown`（`received_thanks`）に対する`dismissed`の比率で、届いたありがとうを自分で閉じる割合が分かる（高ければ、表示回数の上限を下げる判断材料にする）。
`shown`の`self_praise` / `neutral`の比率で、自分の実績がある日にダッシュボードを見ている割合が分かる。
`rated`の`result`（`good` / `bad`）の比率で、AIが作成したコメントの受け止められ方が分かる（プロンプトや禁止表現の見直しの判断材料にする）。

### `housework_template`

家事テンプレート（プレミアム機能）の作成・編集・削除における行動。

| 項目 | 内容 |
|---|---|
| 実装 | `HouseworkTemplateAnalyticsAction`、`HouseworkTemplateListStore` |

| パラメータ | 必須 | 値 | 説明 |
|---|---|---|---|
| `action` | ○ | `apply` / `create` / `edit` / `delete` | 何が起きたか |
| `result` | ○ | `success` / `failure` | 行動の結果 |
| `step` | `create`のみ | `template` / `register` | どの画面から家事を追加したか（テンプレート画面 / 家事登録画面で繰り返しを設定） |
| `recurrence` | `create` / `edit`のみ | `daily` / `weekly` / `monthly` | 追加・編集後の繰り返し方（毎日 / 毎週 / 毎月◯日）。全曜日を選んだ毎週は`daily`にする |

送信されるパターンと、その送信タイミング:

| `action` | 送信タイミング |
|---|---|
| `apply` | テンプレートを初めて作成した（テンプレート機能自体の利用開始）。家事登録画面で繰り返しを設定して登録したときに、テンプレートが無ければ自動で作成するので、そのときも送る |
| `create` | テンプレート画面: 「保存」時に、編集画面のドラフトと保存前の内容を比較して新規追加されたテンプレート家事があった（家事1件につき1イベント、`step: template`）。家事登録画面: 繰り返しを設定して登録した（`step: register`） |
| `edit` | 「保存」時に、内容（タイトル・ポイント・繰り返し方）が変更されたテンプレート家事があった（家事1件につき1イベント）。毎週⇔毎月の切り替えも追加・削除ではなく編集として扱う |
| `delete` | 「保存」時に、削除されたテンプレート家事があった（家事1件につき1イベント） |

`create` / `edit` / `delete`はテンプレート編集画面のローカルなドラフト操作ではなく、「保存」ボタンで実際にFirestoreへ
書き込むタイミングでまとめて送信する（ドラフト編集自体はネットワーク操作を伴わないため）。

**分析での使い方:** `apply`を分母にテンプレート機能の利用開始率、`create` / `edit` / `delete`の件数比率で
テンプレートがどの程度使い込まれているか（作りっぱなしか、継続的に編集されているか）が分かる。
`create`の`step`比率で繰り返しの主な登録導線（テンプレート画面か家事登録画面か）が、`recurrence`比率で毎月の繰り返しがどの程度使われているかが分かる。

### `frequent_housework`

いつもの家事（よくやる家事を登録しておき、単発登録・テンプレートから呼び出す機能）の追加・編集・削除・取り込みにおける行動。
すべて`FrequentHouseworkStore`に送信箇所を集約する。

| 項目 | 内容 |
|---|---|
| 実装 | `FrequentHouseworkAnalyticsAction`、`FrequentHouseworkStore` |

| パラメータ | 必須 | 値 | 説明 |
|---|---|---|---|
| `action` | ○ | `create` / `edit` / `delete` / `import` / `limit_reached` / `create_category` / `edit_category` / `delete_category` | 何が起きたか |
| `step` | — | `management` / `register` / `template` | 起点画面。起点が複数ある`create` / `limit_reached`のみ付与 |
| `result` | — | `success` / `failure` | Firestoreへの書き込み結果。`limit_reached`以外に付与 |

送信されるパターンと、その送信タイミング:

| `action` | `step` | 送信タイミング |
|---|---|---|
| `create` | `management` / `register` / `template` | いつもの家事を追加した（管理画面の追加、登録シート・テンプレートの追加モーダルの「いつもの家事に保存する」）。家事1件につき1イベント |
| `edit` | — | いつもの家事の名前・ポイント・カテゴリを変更した |
| `delete` | — | いつもの家事を削除した |
| `import` | — | テンプレートから取り込んだ。取り込み1回につき1イベント（件数によらない） |
| `limit_reached` | `management` / `register` / `template` | 無料プランの上限（10件）の案内を表示した。取り込みシートで残り件数を超えて選ぼうとした場合も、起点は`management`とする |
| `create_category` | — | カスタムカテゴリを追加した |
| `edit_category` | — | カスタムカテゴリの名前を変更した |
| `delete_category` | — | カスタムカテゴリを削除した |

並べ替えは内容を変えない操作のため送信しない。

**分析での使い方:** `create`の`step`比率で、いつもの家事がどの導線から増えているか（管理画面で意図的に作るのか、
登録のついでに保存するのか）が分かる。`limit_reached`を分母に`paywall`の`step: frequent_housework_limit`の
`closed(purchased)`を追うと、上限がどれだけ課金につながっているかが分かる。

### `cohabitant_registration`

同居人グループを新規作成するフローそのものの進捗（近接通信 / 招待リンクの両方法を横断）。
既存の`cohabitant_invitation`は招待リンクの発行・参加を担当するため、こちらはグループ作成フロー全体の
進捗（離脱ポイントの特定）を担当する。

| 項目 | 内容 |
|---|---|
| 実装 | `CohabitantRegistrationAnalyticsAction`、`CohabitantRegistrationView` / `CohabitantRegistrationScanningStateView` / `CohabitantRegistrationProcessingLeader` / `CohabitantJoinViewModel` |

| パラメータ | 必須 | 値 | 説明 |
|---|---|---|---|
| `method` | ○ | `p2p` / `link` | 近接通信 / 招待リンクのどちらの方法か |
| `action` | ○ | `started` / `peer_found` / `completed` | フローの進捗 |
| `result` | — | `success` / `failure` | `completed`のみ付与 |

送信されるパターンと、その送信タイミング:

| `method` | `action` | `result` | 送信タイミング |
|---|---|---|---|
| `p2p` | `started` | — | 同居人登録画面（`CohabitantRegistrationView`）が表示された |
| `p2p` | `peer_found` | — | 近接通信で相手を発見した |
| `p2p` | `completed` | `success` / `failure` | グループの作成が完了した／登録処理中にエラーが発生した |
| `link` | `started` | — | 招待リンクの参加画面で「参加する」をタップした |
| `link` | `completed` | `success` / `failure` | グループへの参加が完了した／失敗した |

**分析での使い方:** `p2p / started` → `peer_found` → `completed(success)`の各段階の減衰を見ると、
近接通信によるグループ作成のどこで離脱しているかが分かる。グループが作れないとアプリが使えないため、
最大の離脱ポイントを特定する目的で追加した。

### `notification_permission`

プッシュ通知の権限リクエストにおける行動。オンボーディング・設定画面の両方の導線を同じイベントで計測する。

| 項目 | 内容 |
|---|---|
| 実装 | `NotificationPermissionAnalyticsAction`、`OnboardingNotificationPermissionGuideView` / `SettingNotificationPermissionGuideView` |

| パラメータ | 必須 | 値 | 説明 |
|---|---|---|---|
| `step` | ○ | `onboarding` / `setting` | どの画面からの案内か |
| `action` | ○ | `permission_requested` / `skipped` | 何が起きたか |
| `result` | — | `granted` / `denied` | 権限の可否を伴う場合のみ付与 |

送信されるパターンと、その送信タイミング:

| `step` | `action` | `result` | 送信タイミング |
|---|---|---|---|
| `onboarding` | `permission_requested` | `granted` / `denied` | オンボーディングで「通知を受け取る」をタップして権限をリクエストした |
| `onboarding` | `skipped` | — | オンボーディングで「あとで設定する」をタップした |
| `setting` | `permission_requested` | `granted` / `denied` | 設定画面で未決定の状態から「通知を受け取る」をタップして権限をリクエストした |
| `setting` | `permission_requested` | — | 設定画面で、権限の可否がすでに決まっており設定Appへ遷移した（可否の結果を伴わない） |
| `setting` | `skipped` | — | 設定画面で「あとで設定する」をタップした |

**分析での使い方:** `step`で分けて`permission_requested(granted)`の比率を比べると、オンボーディングと設定画面の
どちらの案内がオプトイン率が高いかが分かる。

### `registration_tutorial`

同居人グループの登録直後に一度だけ出す、導線を案内するチュートリアルでの行動。表示はタブの画面に重ねるオーバーレイで、独立した画面ではないため`screen_view`は送らない。

> **注意:** チュートリアルは説明に合わせてダッシュボードと家事のタブを切り替えるため、裏にある本番の画面の`screen_view`（`dashboard`・`housework_board`）が送られる。登録直後のユーザーはこの分だけ表示回数が多く出る。

グループを抜けたときや、グループに未所属のアカウントでログインし直したときは、ユーザーの操作によらずに表示をやめるため、イベントは送らない。

| 項目 | 内容 |
|---|---|
| 実装 | `RegistrationTutorialAnalyticsAction`、`RegistrationTutorialStore` |

| パラメータ | 必須 | 値 | 説明 |
|---|---|---|---|
| `action` | ○ | `completed` / `skipped` | 最後まで見たか、途中で閉じたか |
| `step` | — | `dashboard` / `housework` / `housework_complete` / `thanks` / `bulk_action` / `housework_template` | 閉じたときに表示していたステップ。`skipped`のときのみ付与 |

送信されるパターンと、その送信タイミング:

| `action` | `step` | 送信タイミング |
|---|---|---|
| `completed` | — | 最後のステップで「はじめる」をタップした |
| `skipped` | 表示中のステップ | 途中のステップで「閉じる」をタップした |

**分析での使い方:** `completed`と`skipped`の比率で、案内が最後まで読まれているかが分かる。`skipped`を`step`で分けると、
どのステップで離脱しているかが分かり、ステップの数や順番を見直す材料になる。

### `screen_tutorial`

家事登録シート・家事テンプレート画面を初めて開いたときに一度だけ出す、その画面の使い方を説明するチュートリアルでの行動。表示は画面に重ねるオーバーレイで、独立した画面ではないため`screen_view`は送らない。

途中でアプリを終了されたときは見たことにせず、次に画面を開いたときに出し直す。このときイベントは送らない。

| 項目 | 内容 |
|---|---|
| 実装 | `ScreenTutorialAnalyticsAction`、`ScreenTutorialStore` |

| パラメータ | 必須 | 値 | 説明 |
|---|---|---|---|
| `screen` | ○ | `register_housework` / `housework_template` | チュートリアルを出した画面 |
| `action` | ○ | `completed` / `skipped` | 最後まで見たか、途中で閉じたか |
| `step` | — | 下表 | 閉じたときに表示していたステップ。`skipped`のときのみ付与 |

| `screen` | `step`の値 |
|---|---|
| `register_housework` | `input_source` / `queue` / `save_as_frequent` |
| `housework_template` | `create` / `add_item` / `auto_placement` / `save` |

送信されるパターンと、その送信タイミング:

| `action` | `step` | 送信タイミング |
|---|---|---|
| `completed` | — | 最後のステップで「はじめる」をタップした |
| `skipped` | 表示中のステップ | 途中のステップで「閉じる」をタップした |

**分析での使い方:** `screen`ごとに`completed`と`skipped`の比率を見ると、案内が最後まで読まれているかが分かる。
`skipped`を`step`で分けると、どのステップで離脱しているかが分かり、ステップの数や順番を見直す材料になる。

### `cohabitant_invitation`

招待リンク（Universal Link / カスタムURLスキーム / クリップボード）による同居人グループの招待・参加における行動。

| 項目 | 内容 |
|---|---|
| 実装 | `CohabitantInvitationAnalyticsAction`、`CohabitantRegistrationScanningStateView` / `SettingView` / `PartnerRegistrationScreen` / `RootView` / `CohabitantJoinViewModel` / `PasteboardInvitationStore` |

| パラメータ | 必須 | 値 | 説明 |
|---|---|---|---|
| `action` | ○ | `issue` / `open` / `pasteboard_check` / `join` | 招待リンクの発行 / 起動 / クリップボードの確認 / 参加のどれか |
| `step` | — | `cohabitant_registration` / `setting` / `onboarding` / `universal_link` / `custom_scheme` / `pasteboard` | 発行を開始した画面（`issue`）、または起動の経路（`open`）。画面・経路を起点とする行動のみ付与 |
| `result` | — | `success` / `already_member` / `failure` / `invalid_link` / `expired` / `already_joined` / `suggested` / `not_found` | 結果を伴う行動のみ付与 |

送信されるパターンと、その送信タイミング:

| `action` | `step` | `result` | 送信タイミング |
|---|---|---|---|
| `issue` | `cohabitant_registration` | `success` / `failure` | 同居人登録画面の「リンクで招待」をタップし、招待トークンの発行が完了した |
| `issue` | `setting` | `success` / `failure` | 設定画面の「メンバー招待」をタップし、招待トークンの発行が完了した |
| `issue` | `onboarding` | `success` / `failure` | オンボーディングのパートナー登録で「招待リンクを送る」をタップし、招待トークンの発行が完了した |
| `open` | `universal_link` | — | Universal Link（`https`）でアプリが起動した（ログイン前も含む） |
| `open` | `custom_scheme` | — | 着地ページの「アプリで開く」（カスタムURLスキーム）でアプリが起動した |
| `open` | `pasteboard` | — | クリップボードから招待リンクを読み取れた（参加待ちのトークンとして渡した） |
| `pasteboard_check` | — | `suggested` | グループ未所属のダッシュボードで、クリップボードにURLらしきものがあり「招待リンクを確認する」の案内を表示した |
| `pasteboard_check` | — | `not_found` | 案内をタップして読み取ったが、招待リンクではなかった |
| `join` | — | `success` | 招待リンクからグループへの参加が完了した |
| `join` | — | `already_member` | すでに参加済みのグループの招待リンクを開いた（参加は発生せず、`cohabitant_registration` の `completed` は送らない） |
| `join` | — | `invalid_link` / `expired` / `already_joined` / `failure` | 参加に失敗した（無効なリンク / 期限切れ / 別グループに参加済み / それ以外）。参加確認画面を開いた直後の招待情報の取得で失敗した場合も含む |

**分析での使い方:** `issue(success)` を分母に `open` → `join(success)` を追うと招待リンクの成立率になる。
`issue` の `step` で分けると、同居人登録画面・設定画面・オンボーディングのどれが招待の起点として機能しているかが分かる。
`open` の `step` で分けると、Universal Link が発火しない WebView（LINE 等）からどの程度「アプリで開く」経由で到達しているか、
未インストールからクリップボード経由で参加まで辿り着いたユーザーがどの程度いるかが分かる。
`pasteboard_check(suggested)` に対する `open(pasteboard)` の比率が低ければ、無関係な URL で案内が出過ぎている（`detectPatterns` は URL 全般に反応する）ことを示す。
`join` の失敗内訳を見ると、有効期限（24時間）が短すぎないか、別グループ参加済みのユーザーがどの程度リンクを踏んでいるかが分かる。
`join(already_member)` は自分のグループのリンクを開き直した回数で、参加の成立率には含めない。

### `advertisement`

広告に関する行動。現状は無料プランに表示している「広告を非表示にする」リンクのタップのみを計測する
（広告そのものの表示・クリックはAdMob側の計測に任せる。アプリ内の課金導線への反応はAdMobでは取得できないため
この位置で計測する）。

| 項目 | 内容 |
|---|---|
| 実装 | `AdvertisementAnalyticsStep`、`RegisteredContent` / `HouseworkTemplateScreen` / `ContributionAnalyticsScreen` |

| パラメータ | 必須 | 値 | 説明 |
|---|---|---|---|
| `action` | ○ | `remove_ads_link_tapped` | 「広告を非表示にする」リンクのタップ（現状はこの1種類のみ） |
| `step` | ○ | `dashboard` / `contribution_analytics` / `template` | 広告の掲載面 |

送信されるパターンと、その送信タイミング:

| `step` | 送信タイミング |
|---|---|
| `dashboard` | ダッシュボード上部の広告バナー下のリンクをタップした |
| `contribution_analytics` | 家事分析画面下部の広告バナー下のリンクをタップした |
| `template` | 家事テンプレート画面下部の広告バナー下のリンクをタップした |

いずれもタップ後にPaywallを開く。`ContributionAnalyticsView`には保存期間の上限に達した際の
別のアップグレード導線（`StoragePeriodLimitView`）もあるが、そちらは広告面ではないため別のコールバック
（`onUpgradeTapped`）として扱い、このイベントには含めない。

**分析での使い方:** `step`ごとのタップ数を比較すると、どの掲載面の広告が最もPaywallへの導線として機能しているかが分かる。
`paywall`イベントの`shown` / `closed(purchased)`と合わせて見ると、掲載面ごとの課金転換率が分かる。

### `subscription`

契約中プランの管理（購入の復元・OSのサブスクリプション管理画面の起動）における行動。

| 項目 | 内容 |
|---|---|
| 実装 | `SubscriptionAnalyticsAction`、`SubscriptionStore` |

| パラメータ | 必須 | 値 | 説明 |
|---|---|---|---|
| `action` | ○ | `restore` / `manage_opened` | 購入の復元 / サブスクリプション管理画面の起動のどちらか |
| `result` | ○ | `success` / `failure` | 行動の結果 |

送信されるパターンと、その送信タイミング:

| `action` | `result` | 送信タイミング |
|---|---|---|
| `restore` | `success` / `failure` | サブスクリプション管理画面の「購入を復元」をタップし、復元処理が完了した／エラーが発生した（有効なエンタイトルメントが見つからなかった場合も、API呼び出し自体は成功のため`success`） |
| `manage_opened` | `success` / `failure` | サブスクリプション管理画面の「解約する」/「サブスクリプションを管理」をタップし、OSの管理画面を起動できた／起動に失敗した |

**分析での使い方:** `restore`の失敗率が高い場合、購入の復元まわりのサポート問い合わせが増える兆候として検知できる。
`manage_opened`の起動失敗は、解約したいユーザーがOSの管理画面に辿り着けていないことを示すため、優先度高く見る。

### `paywall`

Paywall（`PaywallScreen`）の表示・クローズ。アプリ内の8箇所ある導線を横断して、どの起点が課金につながって
いるかを1つのファネルで見られるようにする。以前はオンボーディング経由のみ`onboarding`イベントの
`paywall_shown` / `paywall_closed`として計測していたが、他の7導線も含めてこのイベントに統一した
（リリース前のため既存データとの継続性は考慮していない）。

| 項目 | 内容 |
|---|---|
| 実装 | `PaywallAnalyticsAction`、`PaywallGate`（起点は`AppRoute.paywall(step:isPlanChange:)`で渡す） |

| パラメータ | 必須 | 値 | 説明 |
|---|---|---|---|
| `step` | ○ | `onboarding` / `dashboard_ad` / `board_ad` / `board_storage_limit` / `board_date_picker` / `template_ad` / `contribution_storage_limit` / `setting` / `subscription_management` / `frequent_housework_limit` / `housework_memo_limit` / `housework_image` | Paywallへの起点 |
| `action` | ○ | `shown` / `closed` | 表示 / クローズのどちらか |
| `result` | — | `purchased` / `not_purchased` | `closed`のみ付与。閉じた時点でプレミアムが有効なら`purchased` |

送信されるパターンと、その送信タイミング:

| `step` | 起点 |
|---|---|
| `onboarding` | オンボーディング特典説明画面（`PremiumIntroductionView`）の「プランを見る」 |
| `dashboard_ad` | ダッシュボードの広告バナー下「広告を非表示にする」リンク（`RegisteredContent`） |
| `board_ad` | 家事分析画面の広告バナー下「広告を非表示にする」リンク（`ContributionAnalyticsScreen`）。`advertisement`イベントの`step: contribution_analytics`と同じ導線だが、`paywall`イベントの`step`名は本Issue設計時点の命名をそのまま踏襲しており「家事ボード」ではない点に注意 |
| `board_storage_limit` | 家事ボードの保存期間上限セル（`HouseworkStorageLimitCell`） |
| `board_date_picker` | 家事ボードの日付を選ぶカレンダーにある、保存期間の上限の案内（`HouseworkDatePickerView`） |
| `template_ad` | 家事テンプレート画面の広告バナー下「広告を非表示にする」リンク（`HouseworkTemplateScreen`） |
| `contribution_storage_limit` | 家事分析画面の保存期間上限表示（`StoragePeriodLimitView`） |
| `setting` | 設定画面の「プレミアムプランに登録」項目（`SettingView`） |
| `subscription_management` | サブスク管理画面の「プランを変更」ボタン（`SubscriptionManagementView`） |
| `frequent_housework_limit` | いつもの家事の上限の案内（上限到達時のアラートの「プレミアムプランを見る」、管理画面の「上限を増やす」。`FrequentHouseworkManagementScreen` / `FrequentHouseworkImportScreen`） |
| `housework_memo_limit` | 家事メモの文字数上限の案内（無料プランで上限を超えたときにメモの編集シートに出る「プレミアムプランを見る」。`HouseworkMemoEditScreen`） |
| `housework_image` | 家事の画像の案内（無料プランで、家事詳細・家事を追加する画面の画像の欄にある「画像を追加」を押したとき） |

`action: shown`はPaywallが表示されたとき、`action: closed`（`result`付き）はPaywallが閉じたときに、`PaywallGate`が送る。
起点の画面は`step`を渡すだけで、イベントは送らない。

匿名のアカウントは、Paywallを出す前にApple連携の画面を出す（`PaywallGate`）。連携の画面を出している間は
Paywallを表示していないので、`shown` / `closed`は送らない。連携を終えてPaywallに切り替わった時点で`shown`を送る。
連携の結果は`account_link`イベントの`entry: paywall`で見る。

契約中の人がPaywallの起点を踏んだときは、プランの一覧ではなく契約プラン画面を出す（`PaywallGate`）。
このときもPaywallを表示していないので`shown` / `closed`は送らず、`screen_view`の`subscription_management`だけが送られる。
契約プラン画面の「プランを変更」から開いたとき（`AppRoute.paywall(step:isPlanChange:)`の`isPlanChange`が`true`）はプランの一覧を出し、`step: subscription_management`で送る。

`board_ad`と`contribution_storage_limit`は同一画面（`ContributionAnalyticsScreen`）に2つの起点があるため、
開いた時点の起点を保持して`step`に渡す。

**分析での使い方:** `step`ごとに`shown`を分母に`closed(purchased)`を追うと、導線別の課金転換率が分かる。
現状オンボーディングのみで計測できていたファネルが全8導線に広がるため、どの導線を強化すべきかの判断材料になる。

### `app_review`

アプリの評価（OS標準の評価ダイアログ）をリクエストした。きっかけの判定と頻度の制限は`AppReviewPolicy`が行う
（経緯は[ADR-0043](adr/0043-app-review-request-triggers.md)）。

| 項目 | 内容 |
|---|---|
| 実装 | `AppReviewTrigger`、`AppReviewRequestModifier`（`AppTabView`に付けている） |

| パラメータ | 必須 | 値 | 説明 |
|---|---|---|---|
| `trigger` | ○ | `purchase` / `thanks_count` / `thanks_after_two_weeks` | リクエストのきっかけ |

送信されるパターンと、その送信タイミング:

| `trigger` | 送信タイミング |
|---|---|
| `purchase` | プランを取得済みで無料プランだった状態から、プレミアムプランに変わった（購入・復元）。オンボーディング中の課金は含まない |
| `thanks_count` | この機能が入ったバージョン以降に受け取ったありがとうの合計が10回以上になった |
| `thanks_after_two_weeks` | 使い始めて（この機能が入ったバージョンで初めて起動して）から14日以上たった後に、ありがとうを受け取った |

同じ`trigger`は1回しか送らない。どの`trigger`でも、前回のリクエストから30日は空ける。

`requestReview`はダイアログを実際に出したかを返さないため、このイベントは「表示した」ではなく「リクエストした」を表す。
OSの制限（1年に最大3回）やユーザーの設定で、ダイアログが出ていないこともある。TestFlightでは出ない。

**分析での使い方:** `trigger`ごとの件数と、App Store Connectの評価数の推移を合わせて見ると、どのきっかけが評価につながっているかの目安になる。
ダイアログを出せたかは取れないため、厳密な転換率にはならない。

### `app_intent`

App Intent（Siri・Spotlight・ショートカットApp・アクションボタン、OSの提案）を実行した。アプリの外の入口がどれだけ使われているかを見るためのイベント。
設計は[ADR-0044](adr/0044-app-intents-headless-usecase-and-title-keyed-entity.md)。

| 項目 | 内容 |
|---|---|
| 実装 | `AppIntentAnalyticsIntent`・`AppIntentAnalyticsResult`、`HometeAppIntents`の各Intent |

| パラメータ | 必須 | 値 | 説明 |
|---|---|---|---|
| `action` | ○ | `complete_housework` / `open_housework_complete` / `send_thanks` / `show_contribution_summary` / `open_contribution_analytics` / `record_housework` / `register_housework` | 実行したIntent。キーを増やさないため、他のイベントと同じ`action`に載せる |
| `result` | ○ | `success` / `not_found` / `already_completed` / `already_registered` / `memo_limit_exceeded` / `cancelled` / `pending_sync` / `not_logged_in` / `no_cohabitant` / `update_required` / `under_maintenance` / `failure` | 実行した結果 |

送信されるパターンと、その送信タイミング:

| `action` | 送信タイミング |
|---|---|
| `complete_housework` | アプリを開かずに家事を完了にしようとした。今日の家事に同じ名前が無ければ`not_found`、もう終わっていれば`already_completed`。通信できず完了にできなかったときは`failure` |
| `open_housework_complete` | アプリを開いて家事の完了シートを出すIntentを実行した（常に`success`。シートを出せたかは含めない） |
| `send_thanks` | アプリを開かずにありがとうを伝えようとした。伝えられる家事が無い・送信済み（同居人が未完了に戻していた場合も含む）なら`not_found`、通信できず伝えられなかったときは`failure`。伝える家事をSiriが聞き返し、選ばずに閉じたときは送らない |
| `show_contribution_summary` | 今月のがんばりをSiriの結果に出した |
| `open_contribution_analytics` | アプリを開いてがんばりの分析画面を出すIntentを実行した（常に`success`） |
| `record_housework` | アプリを開かずに、やった家事を名前で記録しようとした（[siri-voice-housework.md](strategy/siri-voice-housework.md)）。今日の家事・いつもの家事・新しく作った家事のどれを完了にしても`success`。今日の同じ名前の家事がもう終わっていれば`already_completed`、確認に「いいえ」と答えて記録しなかったときは`cancelled`、通信できず記録できなかったときは`failure`。候補をSiriが聞き返し、選ばずに閉じたときは送らない |
| `register_housework` | アプリを開かずに、これからやる家事を名前で今日の家事に登録しようとした。今日の家事に同じ名前の未完了の家事があれば`already_registered`、補足のメモが書ける文字数を超えていれば`memo_limit_exceeded`、確認に「いいえ」と答えたときは`cancelled`、通信できず端末に保存して返したときは`pending_sync`。候補をSiriが聞き返し、選ばずに閉じたときは送らない |

ログインしていない・グループに所属していない・強制アップデートが必要なバージョンのときは、それぞれ`not_logged_in` / `no_cohabitant` / `update_required`になる。
メンテナンス中は、読むだけのIntentも含めてどの`action`でも`under_maintenance`になる（ほかの理由より優先する）。`open_contribution_analytics`はアプリを開いてメンテナンス画面を出すだけなので`success`のまま。`open_housework_complete`は、家事の候補を出す段階でメンテナンス中と伝えて止まるため、イベントを送らない。

家事の完了・ありがとう・登録は、書き込めたときに`housework`イベント（`step=app_intent`）も送る（`record_housework`は`complete`、`register_housework`は`register`。`register`の`source`はいつもの家事なら`frequent`、名前だけなら`manual`）。`register_housework`が`pending_sync`のときは、プロセスが動いている間に書き込みがサーバーに届いた場合だけ送られる（完了・ありがとうはサーバーの関数で書き込むため`pending_sync`にならない）。二重に数えないよう、家事の件数は`housework`、入口の使われ方は`app_intent`で見る。

**分析での使い方:** `action`ごとの件数で、どのIntentが使われているかが分かる。`housework`の`complete`・`send_thanks`のうち`step=app_intent`の割合が、アプリを開かずに記録された割合（このIntentの主指標）になる。
`not_found`が多い場合は、OSの提案やSiriで指定された家事が今日の家事に無い（名前の変更・登録していない）と読める。
`record_housework`・`register_housework`の`cancelled`が多い場合は、似ている家事の提案や音声の聞き取りが意図とずれていると読める。

### `thanks_live_activity`

ありがとうを促すLive Activity（21:00〜0:00・日本時間、[ADR-0073](adr/0073-thanks-live-activity-push-to-start.md)）に関する行動。表示した回数はサーバーの送信件数（homete_backend の`startthanksliveactivities`のログ）で見るため、アプリからは送らない。

| 項目 | 内容 |
|---|---|
| 実装 | `ThanksLiveActivityAnalyticsAction`、`ThanksLiveActivityUseCase`（`setting_change`）、`RootView`（`open`） |

| パラメータ | 必須 | 値 | 説明 |
|---|---|---|---|
| `action` | ○ | `open` / `setting_change` | 行動 |
| `is_enabled` | — | `true` / `false` | 切り替えた後の設定。`setting_change`のときのみ付与 |

送信されるパターンと、その送信タイミング:

| `action` | `is_enabled` | 送信タイミング |
|---|---|---|
| `open` | — | Live Activityをタップしてアプリが開いた（ログイン中・メンテナンス中でないとき） |
| `setting_change` | 切り替えた後の値 | 通知設定画面で「Live Activityを表示する」を切り替えた |

**分析での使い方:** サーバーの送信件数に対する`open`の割合で、Live Activityからありがとうの一覧を開いた人の多さが分かる。
`setting_change`の`false`が多ければ、表示が煩わしく感じられていないかを見直す。

## イベントを追加するときの手順

1. 既存イベントの**パラメータで表現できないか**をまず検討する。同じ文脈の行動なら既存イベントに`action`の値を足す
2. 新しい文脈であれば `AnalyticsEvent` にstaticファクトリを追加する。行動が複数あるなら
   `<機能名>AnalyticsAction` enumを作り、パラメータ生成をそちらに寄せる
3. `LocalPackage/Tests/HometeDomainTests/AnalyticsEventTest.swift` にケースを追加する
4. **このドキュメントの「イベント一覧」に追記する**

画面を追加した場合は、`AppScreen`にケースを足して対象のViewに`trackScreenView(_:)`を付け、上記`screen_view`の画面一覧にも追記する。
