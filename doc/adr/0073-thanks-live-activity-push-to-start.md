## タイトル: ありがとうを促すLive Activityを、サーバーからのpush-to-startで21:00〜0:00（日本時間）に表示する

* **ステータス: 提案済**
* 意思決定者: 佐藤汰一、Claude Code
* 日付: 2026-11-29
* 技術的背景: [#522](https://github.com/stotic-dev/homete_iOS/issues/522)（iOS）、[#524](https://github.com/stotic-dev/homete_iOS/issues/524)（homete_backend）。[ADR-0021](0021-daily-completion-reminder-on-device.md)の一部を覆す

## 文脈、背景や問題点の説明

ふりかえり通知（ADR-0021）は、家事の完了があった日に、設定した時刻にローカル通知を1回出すだけなので見逃されやすい。
ロック画面とDynamic Islandに「ありがとうを伝えませんか」を夜の間ずっと出して、ありがとうを伝え合う習慣を後押ししたい。
ただし、Live Activityの開始（`Activity.request`、`start:`での予約を含む）はフォアグラウンドのアプリか`LiveActivityIntent`からしか呼べず、Notification Service Extensionからは呼べない。
アプリを開かない日には、端末だけでは出せない。

## 決定事項

* Live Activityは、サーバー（homete_backend）がFCM（`apns.liveActivityToken`）でpush-to-startして開始し、0:00に`event: end`で終了する
* 表示は21:00〜0:00の日本時間固定にし、端末のタイムゾーンが`Asia/Tokyo`の端末だけを対象にする。サーバーの処理は1日2回のスケジュール実行で済む
* 対象は、21:00の時点で今日の家事にありがとうを伝えられるものがある人（完了済みで担当者に自分以外が含まれ、まだ自分が送っていない家事がある人）。判定はサーバーが`Cohabitant/{id}/Houseworks`から行い、iOSは何も書かない（homete_backend の ADR-0074）
* push-to-startのトークンと、開始されたLive Activityの更新用トークンは、本人だけが読める`Account/{uid}/Private/liveActivity`に置く（FCMトークンと同じ扱い）
* Live Activityを受け取れる端末では、ふりかえりのローカル通知を予約しない。受け取れない端末（設定OFF、OSで未許可、iOS 17.2未満、日本以外のタイムゾーン、トークン未登録）には従来どおり通知を出す。これがADR-0021を一部覆す点
* `ActivityAttributes`（`ThanksReminderAttributes`）は、Firebaseに依存しないLocalPackageの`HometeLiveActivity`に置き、アプリとWidget Extensionで共有する。サーバーは型名を`attributes-type`に指定するため、型名は変えない
* 見た目はUIPackageの`ThanksLiveActivityFeatureUI`にふつうのSwiftUI Viewとして置き、VRTで撮る。Widget Extension（`hometeWidgetExtension`）は`ActivityConfiguration`と`DynamicIsland`でそれを並べるだけにする
* 今日（日本時間）が終わるまでのカウントダウンを`Text(timerInterval:)`で出す。OSが描き直すので、サーバーから更新を送らなくてよい
* 伝え終えた割合をプログレスリングで出す（`ContentState.progress`）。件数はその時点の家事のデータだけで決め、サーバーとアプリで定義をそろえる。分母（`totalCount`）は今日の完了済みで担当者に自分以外が含まれる家事の数（伝え終えた分も含む）、残り（`remainingCount`）はそのうちまだ伝えていない数
  * 開始時: サーバーがpush-to-startの`content-state`に入れる
  * 同居人が家事の状態を変えたとき: 状態を変える操作をCallableに寄せ、その中でサーバーが更新のpushを送る（homete_backend の ADR-0075、iOSは#563）
  * ありがとうを伝えたとき・前面に来たとき: アプリがその場で数え直して`Activity.update`する。古い版から操作されて更新が届かなかった分はここで取り戻す
* 見出しは「ありがとうを伝えていない家事があります」。サーバーが判定するのは21:00の時点だけなので、その後に伝え終えた人にも出たままになる。伝えられる家事が0件になったら、一周したリングと「今日のありがとうを伝えきりました」に更新し、数分後に終了する
* Live Activityに出す画像はPNGにする。HEICは実機のWidget Extensionで読み込めず（HEVCのハードウェアデコーダを使えない）、ロック画面全体がスケルトンになる
* タップすると`widgetURL`（`<カスタムスキーム>://thanks-target-list`）で、ありがとうを伝えられる今日の家事の一覧を開く

## 考慮した選択肢

* 端末だけで開始する（アプリの起動中や、Notification Service Extensionで完了通知を受けたときに開始・予約する）
* Cloud Functionsの`onSchedule`を15分おきに動かし、ユーザーが設定した時刻に合わせてpush-to-startする
* 21:00固定で、1日1回のスケジュール実行からpush-to-startする（採用）
* APNsへ直接つないでpush-to-startする

## 決定結果

### 決定にあたり考慮したメリット

* アプリを開かない日でも、ありがとうを伝えられる家事があればロック画面に出せる
* 時刻を固定したので、サーバーの定期実行は1日2回（開始と終了）で済む。ADR-0021で見送った15分おきの実行のコストは発生しない。Cloud Schedulerの無料枠（3ジョブ）に収まる
* FCMのHTTP v1がLive Activityのトークンに対応しているので、既存のFCMの送信とAPNsキーをそのまま使える
* 見た目をFeatureUIに置くことで、Widget ExtensionをVRTの対象に加えずに見た目の崩れに気づける

### 決定にあたり考慮したデメリット

* ふりかえり通知の時刻を21:00以外にしている人も、Live Activityを受け取れる端末では21:00のLive Activityに置き換わり、設定した時刻の通知は出ない。設定画面で明示する
* 日本以外のタイムゾーンの端末には出せない
* Widget Extensionのターゲットと、バンドルID（`taichi.satou.hometekure.dev.LiveActivity` / `taichi.satou.hometekure.LiveActivity`）の登録が増える
* トークンの登録・削除と、0:00の終了が届かなかったときの後始末（アプリが前面に来たときに前日以前のものを終了する）を端末側で持つ必要がある
* 開始と終了の確認にはAPNsを使った実機での確認が要る（シミュレータでは確かめきれない）
* プログレスリングを同居人の操作に合わせて更新するには、家事の状態を変える操作をCallableに切り替える必要がある（#563）。切り替わるまでと、古い版のアプリから操作されたときは、アプリを開くまで件数が古いままになる
* 件数の定義をiOS（`ThanksReminderProgress`を作る側）とサーバーの両方に持つ
* ありがとうを伝えられるかの判定を、iOS（`HouseworkBoardItem.canSendThanks`）とサーバーの両方に持つ。家事のデータの形や判定を変えるときは、homete_backend も直す

## 参考

* [Starting and updating Live Activities with ActivityKit push notifications | Apple Developer Documentation](https://developer.apple.com/documentation/activitykit/starting-and-updating-live-activities-with-activitykit-push-notifications)
* [pushToStartTokenUpdates | Apple Developer Documentation](https://developer.apple.com/documentation/activitykit/activity/pushtostarttokenupdates)
* [Firebase Cloud Messaging: Live Activity](https://firebase.google.com/docs/cloud-messaging/ios/live-activity)
